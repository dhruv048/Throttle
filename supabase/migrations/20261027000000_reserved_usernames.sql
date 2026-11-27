-- Reserved usernames: riders pick their @username when they pre-register on
-- the landing site (../throttle_landing). Once reserved it is theirs:
--   * nobody else can reserve it on the site,
--   * no other app account can take it (profiles trigger below),
--   * when they sign up in the app with the same email, their profile starts
--     with it, so onboarding shows it pre-filled.
-- A started checkout holds the name for 45 minutes; a paid one keeps it.
-- Expired, failed and refunded pre-enrollments release it.
--
-- Needs 20261024000000_pre_enrollments.sql. Safe to re-run.

alter table public.pre_enrollments add column if not exists username text;

do $$ begin
  alter table public.pre_enrollments add constraint pre_enrollments_username_format check (
    username is null
    or (char_length(username) between 3 and 24 and username ~ '^[a-z0-9_]+$')
  );
exception when duplicate_object then null;
end $$;

-- One live claim per username (backstop for two checkouts at the same moment).
create unique index if not exists pre_enrollments_username_held_uidx
  on public.pre_enrollments (username)
  where username is not null and status in ('pending', 'paid');

-- How long an unpaid checkout holds its username.
create or replace function public.pre_enrollment_hold()
returns interval
language sql
immutable
as $$ select interval '45 minutes' $$;

-- Is this username claimed by a pre-registration that isn't this rider's?
-- (Matched by email or by linked account.)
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
      and (
        p.status = 'paid'
        or (p.status = 'pending' and p.created_at > now() - public.pre_enrollment_hold())
      )
      and (p_email is null or p.email <> lower(p_email))
      and (p_user_id is null or p.user_id is distinct from p_user_id)
  );
$$;

-- ---------------------------------------------------------------------------
-- Public check, used live by the site's form and by the app's onboarding.
--   'invalid'   not 3-24 lowercase letters, numbers or underscores
--   'taken'     another rider's profile already uses it
--   'reserved'  someone else pre-registered it
--   'available' free (or already this rider's own)
-- The site may pass the email being typed, so a rider re-trying their own
-- checkout isn't told their name is reserved. In the app the signed-in
-- rider's own reservation counts as available.
-- ---------------------------------------------------------------------------
create or replace function public.username_status(p_username text, p_email text default null)
returns text
language plpgsql
stable
security definer
set search_path = public, auth
as $$
declare
  name text := lower(trim(coalesce(p_username, '')));
  me uuid := auth.uid();
  my_email text := lower(nullif(trim(coalesce(p_email, '')), ''));
begin
  if char_length(name) not between 3 and 24 or name !~ '^[a-z0-9_]+$' then
    return 'invalid';
  end if;
  if me is not null then
    select lower(u.email) into my_email from auth.users u where u.id = me;
  end if;

  if exists (
    select 1 from public.profiles pr
    left join auth.users u on u.id = pr.id
    where pr.username = name
      and (me is null or pr.id <> me)
      and (my_email is null or lower(coalesce(u.email, '')) <> my_email)
  ) then
    return 'taken';
  end if;

  if public.username_held_by_other(name, my_email, me) then
    return 'reserved';
  end if;
  return 'available';
end;
$$;

-- ---------------------------------------------------------------------------
-- Used by the create-checkout edge function (service role only): checks the
-- email and username and records a pending pre-enrollment in one step.
-- Raises 'invalid_username' or 'username_taken'. Returns the row id, or the
-- existing row with already_paid = true when this email has already paid.
-- ---------------------------------------------------------------------------
create or replace function public.start_pre_enrollment(
  p_email text,
  p_username text,
  p_source jsonb default '{}'::jsonb,
  p_bike text default null
)
returns table (id uuid, username text, already_paid boolean)
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  em text := lower(trim(p_email));
  name text := nullif(lower(trim(coalesce(p_username, ''))), '');
  new_id uuid;
begin
  if name is not null and (char_length(name) not between 3 and 24 or name !~ '^[a-z0-9_]+$') then
    raise exception 'invalid_username';
  end if;

  -- Unpaid checkouts past their hold give their usernames back.
  update public.pre_enrollments pe set status = 'expired'
  where pe.status = 'pending' and pe.created_at <= now() - public.pre_enrollment_hold();

  -- Already paid with this email: nothing more to pay.
  return query
    select pe.id, pe.username, true from public.pre_enrollments pe
    where pe.email = em and pe.status = 'paid'
    order by pe.paid_at desc nulls last limit 1;
  if found then return; end if;

  -- This email's earlier unfinished checkouts make way for this one.
  update public.pre_enrollments pe set status = 'expired'
  where pe.email = em and pe.status = 'pending';

  if name is not null then
    if exists (
      select 1 from public.profiles pr
      left join auth.users u on u.id = pr.id
      where pr.username = name and lower(coalesce(u.email, '')) <> em
    ) or public.username_held_by_other(name, em, null) then
      raise exception 'username_taken';
    end if;
  end if;

  begin
    insert into public.pre_enrollments (email, username, bike, source)
    values (em, name, nullif(trim(coalesce(p_bike, '')), ''), coalesce(p_source, '{}'::jsonb))
    returning pre_enrollments.id into new_id;
  exception when unique_violation then
    raise exception 'username_taken';
  end;

  return query select new_id, name, false;
end;
$$;

-- ---------------------------------------------------------------------------
-- App side
-- ---------------------------------------------------------------------------

-- No other account may take a reserved username.
create or replace function public.protect_reserved_username()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  em text;
begin
  if new.username is null or (tg_op = 'UPDATE' and new.username is not distinct from old.username) then
    return new;
  end if;
  select lower(u.email) into em from auth.users u where u.id = new.id;
  if public.username_held_by_other(new.username, em, new.id) then
    raise exception 'That username is reserved'
      using errcode = 'unique_violation', hint = 'username_reserved';
  end if;
  return new;
end;
$$;

drop trigger if exists profiles_protect_reserved_username on public.profiles;
create trigger profiles_protect_reserved_username
  before insert or update of username on public.profiles
  for each row execute function public.protect_reserved_username();

-- Sign-up: start with the reserved username when this email pre-registered,
-- and never auto-generate someone else's reserved username.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  base_username text;
  candidate text;
  n int := 0;
begin
  select pe.username into candidate
  from public.pre_enrollments pe
  where pe.email = lower(new.email) and pe.status = 'paid' and pe.username is not null
    and not exists (select 1 from public.profiles p where p.username = pe.username)
  order by pe.paid_at desc nulls last
  limit 1;

  if candidate is null then
    base_username := regexp_replace(
      lower(coalesce(
        new.raw_user_meta_data->>'preferred_username',
        split_part(coalesce(new.email, 'rider'), '@', 1),
        'rider'
      )),
      '[^a-z0-9_]',
      '',
      'g'
    );

    if char_length(base_username) < 3 then
      base_username := 'rider';
    end if;
    base_username := left(base_username, 20);

    candidate := base_username;
    while exists (select 1 from public.profiles p where p.username = candidate)
       or public.username_held_by_other(candidate, new.email, new.id) loop
      n := n + 1;
      candidate := left(base_username, 20 - char_length(n::text)) || n::text;
    end loop;
  end if;

  insert into public.profiles (id, username, display_name, avatar_url, onboarding_completed)
  values (
    new.id,
    candidate,
    coalesce(new.raw_user_meta_data->>'full_name', new.raw_user_meta_data->>'name', candidate),
    new.raw_user_meta_data->>'avatar_url',
    false
  )
  on conflict (id) do nothing;

  return new;
end;
$$;

-- Paid while already signed up but not yet through onboarding: switch the
-- profile to the reserved username so onboarding shows it.
create or replace function public.apply_reserved_username()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.status = 'paid' and new.username is not null and new.user_id is not null
     and (tg_op = 'INSERT' or old.status is distinct from 'paid' or old.user_id is distinct from new.user_id) then
    update public.profiles pr
    set username = new.username
    where pr.id = new.user_id
      and pr.onboarding_completed = false
      and pr.username is distinct from new.username
      and not exists (select 1 from public.profiles o where o.username = new.username and o.id <> new.user_id);
  end if;
  return new;
end;
$$;

drop trigger if exists pre_enrollments_apply_username on public.pre_enrollments;
create trigger pre_enrollments_apply_username
  after insert or update of status, user_id on public.pre_enrollments
  for each row execute function public.apply_reserved_username();

-- The signed-in rider's reserved username, if any (for the app).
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
    and (pe.user_id = auth.uid()
         or pe.email = (select lower(u.email) from auth.users u where u.id = auth.uid()))
  order by pe.paid_at desc nulls last
  limit 1;
$$;

-- ---------------------------------------------------------------------------
-- Access
-- ---------------------------------------------------------------------------
revoke all on function public.username_status(text, text) from public;
revoke all on function public.start_pre_enrollment(text, text, jsonb, text) from public;
revoke all on function public.username_held_by_other(text, text, uuid) from public;
revoke all on function public.my_reserved_username() from public;
grant execute on function public.username_status(text, text) to anon, authenticated;
grant execute on function public.my_reserved_username() to authenticated;
grant execute on function public.start_pre_enrollment(text, text, jsonb, text) to service_role;
