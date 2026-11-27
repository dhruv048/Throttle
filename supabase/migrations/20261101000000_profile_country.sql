-- Riders' countries: profiles.country, an ISO 3166-1 alpha-2 code ("US",
-- "DE", "NP"), shown as a flag on their profile. Picked at onboarding (or
-- once in Settings by riders who signed up before this) and then locked:
-- the app can't change it. Fix one by hand in the SQL editor, which isn't
-- locked (see supabase/set_countries.sql).
--
-- Safe to re-run.

alter table public.profiles add column if not exists country text;

do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'profiles_country_code'
  ) then
    alter table public.profiles
      add constraint profiles_country_code
      check (country is null or country ~ '^[A-Z]{2}$');
  end if;
end
$$;

create index if not exists profiles_country_idx on public.profiles (country);

-- Once set, only the SQL editor / service role (no signed-in rider) can
-- change it.
create or replace function public.lock_profile_country()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if old.country is not null
     and new.country is distinct from old.country
     and auth.uid() is not null then
    raise exception 'Your country can''t be changed'
      using errcode = 'P0001', hint = 'country_locked';
  end if;
  return new;
end;
$$;

revoke all on function public.lock_profile_country() from public, anon, authenticated;

drop trigger if exists profiles_lock_country on public.profiles;
create trigger profiles_lock_country
  before update of country on public.profiles
  for each row execute function public.lock_profile_country();
