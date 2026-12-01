-- =====================================================================
-- BADZ : base de données des clubs (à coller dans Supabase → SQL Editor → Run)
-- Toutes les tables commencent par badz_ : le script peut être lancé dans un projet Supabase
-- qui sert déjà à autre chose, sans rien y toucher.
-- À lancer APRÈS avoir créé votre utilisateur admin, et en mettant son e-mail à la dernière ligne.
-- Le script peut être relancé sans risque.
-- =====================================================================

create extension if not exists pgcrypto;

-- ---------- Tables ----------
create table if not exists public.badz_admins (
  user_id uuid primary key references auth.users on delete cascade
);

create table if not exists public.badz_clubs (
  id          uuid primary key default gen_random_uuid(),
  name        text not null,
  short       text not null,
  ville       text default '',
  c1          text default '#F28C00',
  c2          text default '#E0197D',
  logo_url    text,
  fond_url    text,
  logo_invert boolean default true,
  code        text not null,                 -- ex. « ABC-123 » (jamais lisible par les appareils)
  expires_on  date,                          -- échéance de l'abonnement (vide = sans limite)
  active      boolean default true,          -- false = club suspendu
  note        text default '',
  created_at  timestamptz default now()
);

create or replace function public.badz_norm_code(c text) returns text
language sql immutable as $$ select regexp_replace(upper(coalesce(c,'')), '[^A-Z0-9]', '', 'g') $$;
create unique index if not exists badz_clubs_code_unique on public.badz_clubs (public.badz_norm_code(code));

create table if not exists public.badz_devices (
  id           uuid primary key default gen_random_uuid(),
  club_id      uuid not null references public.badz_clubs on delete cascade,
  device_id    text not null,                -- identifiant tiré au hasard sur l'appareil
  label        text default '',              -- ex. « iPhone · Safari »
  activated_at timestamptz default now(),
  last_seen    timestamptz default now(),
  blocked      boolean default false,
  unique (club_id, device_id)
);

-- essais de codes ratés (protection contre les essais en série)
create table if not exists public.badz_activation_fails (
  ip text,
  at timestamptz default now()
);

-- ---------- Droits : seuls les admins lisent et modifient ----------
alter table public.badz_admins            enable row level security;
alter table public.badz_clubs             enable row level security;
alter table public.badz_devices           enable row level security;
alter table public.badz_activation_fails  enable row level security;

create or replace function public.badz_is_admin() returns boolean
language sql stable security definer set search_path = public
as $$ select exists (select 1 from public.badz_admins where user_id = auth.uid()) $$;

drop policy if exists "badz admin lit son statut" on public.badz_admins;
create policy "badz admin lit son statut" on public.badz_admins for select to authenticated using (user_id = auth.uid());
drop policy if exists "badz admin gère les clubs" on public.badz_clubs;
create policy "badz admin gère les clubs" on public.badz_clubs for all to authenticated using (public.badz_is_admin()) with check (public.badz_is_admin());
drop policy if exists "badz admin gère les appareils" on public.badz_devices;
create policy "badz admin gère les appareils" on public.badz_devices for all to authenticated using (public.badz_is_admin()) with check (public.badz_is_admin());

-- ---------- Ce que l'appli peut demander (sans connexion) ----------
create or replace function public.badz_club_json(c public.badz_clubs) returns jsonb
language sql stable as $$
  select jsonb_build_object('id',c.id,'name',c.name,'short',c.short,'ville',c.ville,'c1',c.c1,'c2',c.c2,
    'logo',c.logo_url,'fond',c.fond_url,'logoInvert',c.logo_invert,'expires',c.expires_on)
$$;

create or replace function public.badz_club_status(c public.badz_clubs) returns text
language sql stable as $$
  select case when not c.active then 'inactive'
              when c.expires_on is not null and c.expires_on < current_date then 'expired'
              else null end
$$;

-- Activation d'un appareil avec le code du club
create or replace function public.badz_activate(p_code text, p_device text, p_label text default '')
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  c public.badz_clubs; d public.badz_devices; st text;
  v_ip text := coalesce(nullif(split_part((current_setting('request.headers', true)::json)->>'x-forwarded-for', ',', 1), ''), 'inconnu');
begin
  if (select count(*) from badz_activation_fails f where f.ip = v_ip and f.at > now() - interval '15 minutes') >= 10 then
    return jsonb_build_object('error','too_many');
  end if;
  select * into c from badz_clubs where badz_norm_code(code) = badz_norm_code(p_code);
  if not found then
    insert into badz_activation_fails(ip) values (v_ip);
    delete from badz_activation_fails where at < now() - interval '1 day';
    return jsonb_build_object('error','unknown');
  end if;
  st := badz_club_status(c);
  if st is not null then return jsonb_build_object('error', st); end if;
  if length(coalesce(p_device,'')) < 8 then return jsonb_build_object('error','device'); end if;
  select * into d from badz_devices where club_id = c.id and device_id = p_device;
  if found and d.blocked then return jsonb_build_object('error','blocked'); end if;
  insert into badz_devices (club_id, device_id, label) values (c.id, p_device, left(coalesce(p_label,''),120))
    on conflict (club_id, device_id) do update set last_seen = now(), label = excluded.label;
  return jsonb_build_object('club', badz_club_json(c));
end $$;

-- Vérification à chaque ouverture : club toujours actif ? appareil toujours autorisé ?
create or replace function public.badz_check_device(p_club uuid, p_device text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare c public.badz_clubs; d public.badz_devices; st text;
begin
  select * into c from badz_clubs where id = p_club;
  if not found then return jsonb_build_object('error','unknown'); end if;
  st := badz_club_status(c);
  if st is not null then return jsonb_build_object('error', st); end if;
  select * into d from badz_devices where club_id = c.id and device_id = p_device;
  if not found then return jsonb_build_object('error','removed'); end if;
  if d.blocked then return jsonb_build_object('error','blocked'); end if;
  update badz_devices set last_seen = now() where id = d.id;
  return jsonb_build_object('club', badz_club_json(c));
end $$;

revoke all on function public.badz_activate(text,text,text) from public;
revoke all on function public.badz_check_device(uuid,text) from public;
grant execute on function public.badz_activate(text,text,text) to anon, authenticated;
grant execute on function public.badz_check_device(uuid,text) to anon, authenticated;

-- ---------- Logos et fonds d'écran ----------
insert into storage.buckets (id, name, public) values ('badz-logos','badz-logos', true) on conflict (id) do nothing;
drop policy if exists "badz admin ajoute des images" on storage.objects;
create policy "badz admin ajoute des images" on storage.objects for insert to authenticated with check (bucket_id = 'badz-logos' and public.badz_is_admin());
drop policy if exists "badz admin modifie des images" on storage.objects;
create policy "badz admin modifie des images" on storage.objects for update to authenticated using (bucket_id = 'badz-logos' and public.badz_is_admin());
drop policy if exists "badz admin supprime des images" on storage.objects;
create policy "badz admin supprime des images" on storage.objects for delete to authenticated using (bucket_id = 'badz-logos' and public.badz_is_admin());

-- ---------- Clubs ----------
-- Les clubs (et leurs codes d'accès) se créent dans l'espace admin, jamais dans ce fichier public.

-- ---------- Votre compte admin ----------
-- Remplacez VOTRE-EMAIL par l'e-mail de votre compte admin (créé dans Authentication → Users) avant de lancer.
-- Seul ce compte pourra ouvrir l'espace admin BADZ (les autres utilisateurs du projet n'y ont pas accès).
insert into public.badz_admins (user_id) select id from auth.users where lower(email) = lower('VOTRE-EMAIL') on conflict do nothing;
