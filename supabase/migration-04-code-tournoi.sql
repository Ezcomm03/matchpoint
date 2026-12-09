-- =====================================================================
-- MatchPoint — mise à jour n°4 : « code tournoi » pour les joueurs
-- À coller dans Supabase → SQL Editor → Run. Ne touche qu'aux objets badz_ ; peut être relancé.
--
--   • chaque tournoi a un code de 5 caractères (ex. K7P2Q), affiché à l'organisateur ;
--   • sur la page de connexion, « Code tournoi » : n'importe quel téléphone ou tablette
--     retrouve le tournoi publié en direct, SANS être enregistré dans le club ;
--   • ces appareils peuvent seulement PROPOSER un score : l'organisateur le confirme
--     (ou le refuse) dans son appli avant qu'il ne compte.
-- =====================================================================

create index if not exists badz_live_code_idx on public.badz_live ((upper(data->>'code')));

-- anti-essais en série : codes faux récents
create table if not exists public.badz_tcode_fail (at timestamptz default now());
alter table public.badz_tcode_fail enable row level security;

-- tournoi en direct correspondant au code (club actif, publié depuis moins de 3 jours)
create or replace function public.badz_tcode_find(p_code text) returns public.badz_live
language sql stable security definer set search_path = public as $$
  select l.* from badz_live l join badz_clubs k on k.id = l.club_id
   where upper(l.data->>'code') = upper(trim(p_code)) and badz_club_status(k) is null
     and l.updated_at > now() - interval '3 days'
   order by l.updated_at desc limit 1
$$;

-- le téléphone / la tablette lit le tournoi avec son code
create or replace function public.badz_tcode_get(p_code text, p_ver bigint default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare r badz_live; c badz_clubs;
begin
  if (select count(*) from badz_tcode_fail where at > now() - interval '1 minute') > 60 then
    return jsonb_build_object('error','too_many'); end if;
  if p_code is null or length(trim(p_code)) <> 5 then return jsonb_build_object('error','unknown'); end if;
  r := badz_tcode_find(p_code);
  if r.club_id is null then
    insert into badz_tcode_fail default values;
    delete from badz_tcode_fail where at < now() - interval '10 minutes';
    return jsonb_build_object('error','unknown');
  end if;
  if p_ver is not null and p_ver = r.version then return jsonb_build_object('same', true, 'version', r.version); end if;
  select * into c from badz_clubs where id = r.club_id;
  return jsonb_build_object('tid', r.tid, 'version', r.version, 'data', r.data,
    'club', jsonb_build_object('name',c.name,'short',c.short,'c1',c.c1,'c2',c.c2,'logo',c.logo_url,'logoInvert',c.logo_invert));
end $$;

-- le téléphone / la tablette propose un score (seule action possible)
create or replace function public.badz_tcode_op(p_code text, p_op jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare r badz_live; v bigint;
begin
  if coalesce(p_op->>'t','') <> 'propose' then return jsonb_build_object('error','op'); end if;
  if length(p_op::text) > 2000 then return jsonb_build_object('error','big'); end if;
  r := badz_tcode_find(p_code);
  if r.club_id is null then return jsonb_build_object('error','unknown'); end if;
  insert into badz_live_ops (club_id, tid, op, device) values (r.club_id, r.tid, p_op, 'code:'||upper(trim(p_code))) returning id into v;
  return jsonb_build_object('id', v);
end $$;

revoke all on function public.badz_tcode_find(text) from public, anon, authenticated;
revoke all on function public.badz_tcode_get(text,bigint) from public;
revoke all on function public.badz_tcode_op(text,jsonb) from public;
grant execute on function public.badz_tcode_get(text,bigint) to anon, authenticated;
grant execute on function public.badz_tcode_op(text,jsonb) to anon, authenticated;
