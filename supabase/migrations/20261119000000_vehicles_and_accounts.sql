-- Cars as well as motorcycles, and how each rider signed in.
-- Safe to re-run.

-- ---------------------------------------------------------------------------
-- 1. A garage holds motorcycles or cars: bikes.kind is 'bike' or 'car'.
-- ---------------------------------------------------------------------------

alter table public.bikes
  add column if not exists kind text not null default 'bike';

alter table public.bikes drop constraint if exists bikes_kind_check;
alter table public.bikes
  add constraint bikes_kind_check check (kind in ('bike', 'car'));

-- ---------------------------------------------------------------------------
-- 2. The email and sign-in method (google, apple) behind each profile.
--    Profiles are readable by everyone, so these live in their own table
--    that only the rider themself can read. Kept current by a trigger on
--    auth.users, so the app never writes it.
-- ---------------------------------------------------------------------------

create table if not exists public.profile_accounts (
  id uuid primary key references public.profiles (id) on delete cascade,
  email text,
  auth_provider text,
  updated_at timestamptz not null default now()
);

alter table public.profile_accounts enable row level security;

drop policy if exists "profile_accounts_select_own" on public.profile_accounts;
create policy "profile_accounts_select_own"
  on public.profile_accounts for select
  using (auth.uid() = id);

revoke insert, update, delete on public.profile_accounts from anon, authenticated;

create or replace function public.sync_profile_account()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- The profile row is made by on_auth_user_created; this runs after it.
  if not exists (select 1 from public.profiles where id = new.id) then
    return new;
  end if;
  insert into public.profile_accounts (id, email, auth_provider, updated_at)
  values (
    new.id,
    new.email,
    coalesce(new.raw_app_meta_data->>'provider', 'email'),
    now()
  )
  on conflict (id) do update
    set email = excluded.email,
        auth_provider = excluded.auth_provider,
        updated_at = now()
  where profile_accounts.email is distinct from excluded.email
     or profile_accounts.auth_provider is distinct from excluded.auth_provider;
  return new;
end;
$$;

-- Named to sort after on_auth_user_created (triggers fire alphabetically).
drop trigger if exists on_auth_user_sync_account on auth.users;
create trigger on_auth_user_sync_account
  after insert or update of email, raw_app_meta_data on auth.users
  for each row execute function public.sync_profile_account();

-- Riders who signed up before this.
insert into public.profile_accounts (id, email, auth_provider)
select u.id, u.email, coalesce(u.raw_app_meta_data->>'provider', 'email')
from auth.users u
join public.profiles p on p.id = u.id
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- 3. The leaderboard says what each rider rides (their primary vehicle) and
--    where they're from.
-- ---------------------------------------------------------------------------

drop function if exists public.rider_leaderboard(int);

create function public.rider_leaderboard(max_riders int default 100)
returns table (
  id uuid,
  username text,
  display_name text,
  avatar_url text,
  city text,
  country text,
  vehicle text,
  rides bigint,
  total_km numeric,
  longest_km numeric,
  climb_m numeric,
  biggest_climb_m numeric,
  places bigint,
  longest_secs int
)
language sql
stable
security invoker
set search_path = public
as $$
  select p.id,
         p.username,
         p.display_name,
         p.avatar_url,
         p.city,
         p.country,
         (select b.kind from public.bikes b
           where b.user_id = p.id
           order by b.is_primary desc, b.created_at
           limit 1),
         count(r.id),
         coalesce(sum(r.distance_km), 0),
         coalesce(max(r.distance_km), 0),
         coalesce(sum(r.elevation_m), 0),
         coalesce(max(r.elevation_m), 0),
         count(distinct r.end_place),
         coalesce(max(r.moving_time_secs), 0)
  from public.rides r
  join public.profiles p on p.id = r.user_id
  group by p.id
  order by sum(r.distance_km) desc
  limit greatest(least(max_riders, 500), 1);
$$;

grant execute on function public.rider_leaderboard(int) to anon, authenticated;
