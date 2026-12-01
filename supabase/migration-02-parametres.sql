-- =====================================================================
-- MatchPoint — mise à jour n°2 : page « Paramètres » des clubs
-- À coller dans Supabase → SQL Editor → Run (une seule fois, peut être relancé sans risque).
-- Ne touche qu'aux objets badz_ (rien d'autre dans le projet).
--   • un club peut modifier lui-même son nom, sigle, ville, couleurs, logo et fond d'écran
--     depuis un appareil enregistré (sauf si EZ COMM a bloqué cette option dans l'admin) ;
--   • les appareils ne retéléchargent l'identité du club que lorsqu'elle a changé.
-- =====================================================================

alter table public.badz_clubs add column if not exists updated_at timestamptz default now();
alter table public.badz_clubs add column if not exists club_edit  boolean     default true;

create or replace function public.badz_touch() returns trigger
language plpgsql as $$ begin new.updated_at = now(); return new; end $$;
drop trigger if exists badz_clubs_touch on public.badz_clubs;
create trigger badz_clubs_touch before update on public.badz_clubs
  for each row execute function public.badz_touch();

-- identité renvoyée aux appareils (+ version et droit de modification)
create or replace function public.badz_club_json(c public.badz_clubs) returns jsonb
language sql stable as $$
  select jsonb_build_object('id',c.id,'name',c.name,'short',c.short,'ville',c.ville,'c1',c.c1,'c2',c.c2,
    'logo',c.logo_url,'fond',c.fond_url,'logoInvert',c.logo_invert,'expires',c.expires_on,
    'ver', coalesce(extract(epoch from c.updated_at)::text,''), 'canEdit', coalesce(c.club_edit,true))
$$;

-- vérification à l'ouverture : si la version n'a pas changé, on ne renvoie pas tout
drop function if exists public.badz_check_device(uuid,text);
create or replace function public.badz_check_device(p_club uuid, p_device text, p_ver text default null)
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
  if p_ver is not null and p_ver = coalesce(extract(epoch from c.updated_at)::text,'') then
    return jsonb_build_object('same', true);
  end if;
  return jsonb_build_object('club', badz_club_json(c));
end $$;

-- modification de l'identité du club par un de ses appareils
create or replace function public.badz_update_club(p_club uuid, p_device text, p_data jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare c public.badz_clubs; d public.badz_devices; st text;
  v_name text; v_short text; v_ville text; v_c1 text; v_c2 text; v_logo text; v_fond text; v_inv boolean;
begin
  select * into c from badz_clubs where id = p_club;
  if not found then return jsonb_build_object('error','unknown'); end if;
  st := badz_club_status(c);
  if st is not null then return jsonb_build_object('error', st); end if;
  select * into d from badz_devices where club_id = c.id and device_id = p_device;
  if not found then return jsonb_build_object('error','removed'); end if;
  if d.blocked then return jsonb_build_object('error','blocked'); end if;
  if not coalesce(c.club_edit,true) then return jsonb_build_object('error','locked'); end if;

  v_name  := left(btrim(coalesce(p_data->>'name', c.name)), 80);
  v_short := left(regexp_replace(upper(coalesce(p_data->>'short', c.short)), '[^A-Z0-9]', '', 'g'), 6);
  v_ville := left(btrim(coalesce(p_data->>'ville', c.ville, '')), 60);
  v_c1    := coalesce(p_data->>'c1', c.c1);
  v_c2    := coalesce(p_data->>'c2', c.c2);
  v_inv   := coalesce((p_data->>'logoInvert')::boolean, c.logo_invert);
  if v_name = '' or length(v_short) < 2 then return jsonb_build_object('error','invalid'); end if;
  if v_c1 !~ '^#[0-9A-Fa-f]{6}$' or v_c2 !~ '^#[0-9A-Fa-f]{6}$' then return jsonb_build_object('error','invalid'); end if;

  -- images : absentes = inchangées ; '' = retirée (fond seulement) ; sinon image encodée (data:image/…)
  v_logo := c.logo_url; v_fond := c.fond_url;
  if p_data ? 'logo' then
    if p_data->>'logo' !~ '^data:image/(png|webp|jpeg);base64,' or length(p_data->>'logo') > 400000 then
      return jsonb_build_object('error','image'); end if;
    v_logo := p_data->>'logo';
  end if;
  if p_data ? 'fond' then
    if coalesce(p_data->>'fond','') = '' then v_fond := null;
    elsif p_data->>'fond' !~ '^data:image/(png|webp|jpeg);base64,' or length(p_data->>'fond') > 1200000 then
      return jsonb_build_object('error','image');
    else v_fond := p_data->>'fond'; end if;
  end if;

  update badz_clubs set name = v_name, short = v_short, ville = v_ville, c1 = v_c1, c2 = v_c2,
    logo_url = v_logo, fond_url = v_fond, logo_invert = v_inv
  where id = c.id returning * into c;
  return jsonb_build_object('club', badz_club_json(c));
end $$;

revoke all on function public.badz_check_device(uuid,text,text) from public;
revoke all on function public.badz_update_club(uuid,text,jsonb) from public;
grant execute on function public.badz_check_device(uuid,text,text) to anon, authenticated;
grant execute on function public.badz_update_club(uuid,text,jsonb) to anon, authenticated;
