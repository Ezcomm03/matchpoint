-- =====================================================================
-- MatchPoint — mise à jour n°3 : tournoi en direct sur plusieurs appareils
-- (tablette joueurs, écran public sur la TV de la salle).
-- À coller dans Supabase → SQL Editor → Run. Ne touche qu'aux objets badz_ ; peut être relancé.
--
--   • l'appareil de l'organisateur publie le tournoi ouvert (badz_live) ;
--   • la tablette et la TV le lisent ;
--   • la tablette envoie les scores et forfaits (badz_live_ops), que l'appli de
--     l'organisateur enregistre aussitôt.
-- Tout passe par des fonctions qui vérifient que l'appareil est bien enregistré
-- (et non bloqué) dans un club actif : les tables ne sont pas lisibles directement.
-- =====================================================================

create table if not exists public.badz_live (
  club_id    uuid   not null references public.badz_clubs on delete cascade,
  tid        text   not null,
  data       jsonb  not null,
  version    bigint not null default 1,
  updated_at timestamptz default now(),
  primary key (club_id, tid)
);
create table if not exists public.badz_live_ops (
  id         bigserial primary key,
  club_id    uuid not null references public.badz_clubs on delete cascade,
  tid        text not null,
  op         jsonb not null,
  device     text,
  created_at timestamptz default now()
);
create index if not exists badz_live_ops_idx on public.badz_live_ops (club_id, tid, id);
alter table public.badz_live     enable row level security;
alter table public.badz_live_ops enable row level security;

-- l'appareil appartient-il à un club actif, sans être bloqué ?
create or replace function public.badz_device_ok(p_club uuid, p_device text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from badz_clubs c join badz_devices d on d.club_id = c.id
                 where c.id = p_club and d.device_id = p_device and not d.blocked and badz_club_status(c) is null)
$$;

-- l'organisateur publie le tournoi ouvert
create or replace function public.badz_live_push(p_club uuid, p_device text, p_tid text, p_data jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v bigint;
begin
  if not badz_device_ok(p_club, p_device) then return jsonb_build_object('error','device'); end if;
  if length(p_data::text) > 4000000 then return jsonb_build_object('error','big'); end if;
  insert into badz_live (club_id, tid, data) values (p_club, left(p_tid,40), p_data)
    on conflict (club_id, tid) do update set data = excluded.data, version = badz_live.version + 1, updated_at = now()
    returning version into v;
  delete from badz_live where club_id = p_club and updated_at < now() - interval '14 days';
  return jsonb_build_object('version', v);
end $$;

-- la tablette / la TV lisent le tournoi (le dernier publié si p_tid est vide)
create or replace function public.badz_live_get(p_club uuid, p_device text, p_tid text default null, p_ver bigint default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare r badz_live;
begin
  if not badz_device_ok(p_club, p_device) then return jsonb_build_object('error','device'); end if;
  select * into r from badz_live where club_id = p_club and (p_tid is null or tid = p_tid)
    order by updated_at desc limit 1;
  if not found then return jsonb_build_object('none', true); end if;
  if p_ver is not null and p_ver = r.version then return jsonb_build_object('same', true, 'version', r.version); end if;
  return jsonb_build_object('tid', r.tid, 'version', r.version, 'data', r.data);
end $$;

-- la tablette envoie un score ou un forfait
create or replace function public.badz_live_op(p_club uuid, p_device text, p_tid text, p_op jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v bigint;
begin
  if not badz_device_ok(p_club, p_device) then return jsonb_build_object('error','device'); end if;
  if length(p_op::text) > 20000 then return jsonb_build_object('error','big'); end if;
  insert into badz_live_ops (club_id, tid, op, device) values (p_club, left(p_tid,40), p_op, left(p_device,60)) returning id into v;
  return jsonb_build_object('id', v);
end $$;

-- l'appli de l'organisateur récupère les scores envoyés depuis la tablette
create or replace function public.badz_live_ops_get(p_club uuid, p_device text, p_tid text, p_after bigint default 0)
returns jsonb language plpgsql security definer set search_path = public as $$
declare res jsonb;
begin
  if not badz_device_ok(p_club, p_device) then return jsonb_build_object('error','device'); end if;
  delete from badz_live_ops where club_id = p_club and created_at < now() - interval '3 days';
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'op', op) order by id), '[]'::jsonb) into res
    from (select id, op from badz_live_ops where club_id = p_club and tid = p_tid and id > coalesce(p_after,0) order by id limit 200) x;
  return jsonb_build_object('ops', res);
end $$;

revoke all on function public.badz_live_push(uuid,text,text,jsonb) from public;
revoke all on function public.badz_live_get(uuid,text,text,bigint) from public;
revoke all on function public.badz_live_op(uuid,text,text,jsonb) from public;
revoke all on function public.badz_live_ops_get(uuid,text,text,bigint) from public;
grant execute on function public.badz_live_push(uuid,text,text,jsonb) to anon, authenticated;
grant execute on function public.badz_live_get(uuid,text,text,bigint) to anon, authenticated;
grant execute on function public.badz_live_op(uuid,text,text,jsonb) to anon, authenticated;
grant execute on function public.badz_live_ops_get(uuid,text,text,bigint) to anon, authenticated;
