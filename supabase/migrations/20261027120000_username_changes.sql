-- Changing usernames. Riders pick their @username during onboarding and can
-- change it any time from Profile. It stays unique: profiles.username is
-- unique, and nobody may take a name another rider reserved on the landing
-- site (20261027000000_reserved_usernames.sql).
--
-- A founding rider's reserved username is theirs until they move off it.
-- Once their profile changes away from it, the reservation is released and
-- the old name is free for anyone, in the app or on the site. Without this
-- a rider who renamed would hold two names: their new one and the reserved
-- one nobody else could ever take.
--
-- Needs 20261027000000_reserved_usernames.sql. Safe to re-run.

alter table public.pre_enrollments
  add column if not exists username_released_at timestamptz;

-- A released name no longer holds its place. Only paid reservations hold a
-- name (no hold while a checkout is open), matching
-- 20261027180000_reserve_on_payment.sql so either can run last.
drop index if exists public.pre_enrollments_username_held_uidx;
create unique index pre_enrollments_username_held_uidx
  on public.pre_enrollments (username)
  where username is not null
    and status = 'paid'
    and username_released_at is null;

-- Paid, unreleased reservations only (same as in
-- 20261027180000_reserve_on_payment.sql).
create or replace function public.username_held_by_other(
  p_username text,
  p_email text default null,
  p_user_id uuid default null
)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.pre_enrollments p
    where p.username = lower(p_username)
      and p.status = 'paid'
      and p.username_released_at is null
      and (p_email is null or p.email <> lower(p_email))
      and (p_user_id is null or p.user_id is distinct from p_user_id)
  );
$$;

-- The signed-in rider's reserved username, while it's still theirs.
create or replace function public.my_reserved_username()
returns text
language sql
stable
security definer
set search_path = public, auth
as $$
  select pe.username
  from public.pre_enrollments pe
  where pe.status = 'paid' and pe.username is not null
    and pe.username_released_at is null
    and (pe.user_id = auth.uid()
         or pe.email = (select lower(u.email) from auth.users u where u.id = auth.uid()))
  order by pe.paid_at desc nulls last
  limit 1;
$$;

-- A rider moving off their reserved username gives it up.
create or replace function public.release_reserved_username()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
begin
  if old.username is null or new.username is not distinct from old.username then
    return new;
  end if;
  update public.pre_enrollments pe
  set username_released_at = now()
  where pe.username = old.username
    and pe.username_released_at is null
    and (pe.user_id = new.id
         or pe.email = (select lower(u.email) from auth.users u where u.id = new.id));
  return new;
end;
$$;

drop trigger if exists profiles_release_reserved_username on public.profiles;
create trigger profiles_release_reserved_username
  after update of username on public.profiles
  for each row execute function public.release_reserved_username();

-- Supabase grants new functions to anon and authenticated by default.
revoke all on function public.release_reserved_username()
  from public, anon, authenticated;
