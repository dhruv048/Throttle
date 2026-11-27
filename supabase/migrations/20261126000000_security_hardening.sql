-- Security hardening (review of 2026-11-26).
--
-- 1. Journal media and comments can't be moved onto someone else's ride.
--    The update policies only checked who owned the row, so a rider could
--    re-point their own photo/video row at any ride (even a private one)
--    and it would show up in that ride's journal.
-- 2. Length limits on free text and URLs (names, bios, titles, places,
--    tracks), so nobody can store megabytes in a display name. Added
--    NOT VALID: rows already there aren't checked, new writes are.
-- 3. Rate limits on follows, kudos, comments, journal media and rides.
--    Following and kudos send pushes, so without a limit one rider could
--    follow/unfollow someone in a loop and flood their phone. Limits are
--    far above normal use. A refusal uses SQLSTATE 53400 (class 53), which
--    the app treats as "try again later", so a ride waiting to sync isn't
--    dropped.
-- 4. Pre-registrations (and their reserved usernames) are linked to an app
--    account only once its email is confirmed. Before, signing up with
--    someone else's email (even without confirming it) linked their paid
--    pre-registration and reserved @username to the new account.
-- 5. Internal functions (triggers, helpers) can't be called through the
--    API by anon / signed-in riders.
--
-- Safe to re-run.

-- ---------------------------------------------------------------------------
-- 1. Rows stay on rides their rider may use
-- ---------------------------------------------------------------------------

drop policy if exists "ride_media_update_own" on public.ride_media;
create policy "ride_media_update_own"
  on public.ride_media for update
  to authenticated
  using (user_id = auth.uid())
  with check (
    user_id = auth.uid()
    and exists (
      select 1 from public.rides r
      where r.id = ride_id and r.user_id = auth.uid()
    )
  );

drop policy if exists "comments_update_own" on public.comments;
create policy "comments_update_own"
  on public.comments for update
  to authenticated
  using (user_id = auth.uid())
  with check (
    user_id = auth.uid()
    and exists (
      select 1 from public.rides r
      where r.id = ride_id and public.can_view_ride(r)
    )
  );

-- ---------------------------------------------------------------------------
-- 2. Length limits
-- ---------------------------------------------------------------------------

do $$
declare
  c record;
begin
  for c in
    select * from (values
      ('profiles', 'profiles_display_name_len', 'display_name is null or char_length(display_name) <= 100'),
      ('profiles', 'profiles_bio_len',          'bio is null or char_length(bio) <= 500'),
      ('profiles', 'profiles_city_len',         'city is null or char_length(city) <= 100'),
      ('profiles', 'profiles_avatar_url_len',   'avatar_url is null or char_length(avatar_url) <= 2000'),
      ('bikes',    'bikes_name_len',            'char_length(name) <= 80'),
      ('bikes',    'bikes_make_len',            'make is null or char_length(make) <= 80'),
      ('bikes',    'bikes_model_len',           'model is null or char_length(model) <= 80'),
      ('bikes',    'bikes_photo_url_len',       'photo_url is null or char_length(photo_url) <= 2000'),
      ('rides',    'rides_title_len',           'char_length(title) <= 200'),
      ('rides',    'rides_start_place_len',     'start_place is null or char_length(start_place) <= 200'),
      ('rides',    'rides_end_place_len',       'end_place is null or char_length(end_place) <= 200'),
      ('rides',    'rides_card_image_url_len',  'card_image_url is null or char_length(card_image_url) <= 2000'),
      ('ride_media', 'ride_media_url_len',      'char_length(url) <= 2000 and char_length(storage_path) <= 500'),
      -- A 10-hour ride at one fix a second is about 1.5 MB.
      ('ride_tracks', 'ride_tracks_points_size', 'octet_length(points::text) <= 10000000')
    ) as t (tbl, name, expr)
  loop
    if not exists (select 1 from pg_constraint where conname = c.name) then
      execute format('alter table public.%I add constraint %I check (%s) not valid',
                     c.tbl, c.name, c.expr);
    end if;
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- 3. Rate limits
-- ---------------------------------------------------------------------------

create table if not exists public.rate_events (
  user_id uuid not null references auth.users (id) on delete cascade,
  action text not null,
  created_at timestamptz not null default now()
);

create index if not exists rate_events_user_action_idx
  on public.rate_events (user_id, action, created_at);

-- Nobody reads or writes it through the API; only hit_rate_limit() does.
alter table public.rate_events enable row level security;
revoke all on public.rate_events from anon, authenticated;

-- Counts one [p_action] for the signed-in rider; refuses once they've done
-- it [p_max] times within [p_window]. The service role, the SQL editor and
-- migrations (no auth.uid()) are never limited.
create or replace function public.hit_rate_limit(p_action text, p_max int, p_window interval)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    return;
  end if;
  if (select count(*) from public.rate_events e
      where e.user_id = uid and e.action = p_action
        and e.created_at > now() - p_window) >= p_max then
    raise exception 'rate_limited'
      using errcode = '53400', hint = 'rate_limited',
            detail = format('Too many %s; try again later.', p_action);
  end if;
  insert into public.rate_events (user_id, action) values (uid, p_action);
  -- Keep the table small: this rider's events older than any window.
  delete from public.rate_events e
  where e.user_id = uid and e.created_at < now() - interval '2 days';
end;
$$;

-- Trigger form: rate_limit(action, max, window).
create or replace function public.rate_limit_trigger()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.hit_rate_limit(tg_argv[0], tg_argv[1]::int, tg_argv[2]::interval);
  return new;
end;
$$;

drop trigger if exists follows_rate_limit on public.follows;
create trigger follows_rate_limit
  before insert on public.follows
  for each row execute function public.rate_limit_trigger('follow', '100', '1 hour');

drop trigger if exists kudos_rate_limit on public.kudos;
create trigger kudos_rate_limit
  before insert on public.kudos
  for each row execute function public.rate_limit_trigger('kudos', '300', '1 hour');

drop trigger if exists comments_rate_limit on public.comments;
create trigger comments_rate_limit
  before insert on public.comments
  for each row execute function public.rate_limit_trigger('comment', '60', '1 hour');

drop trigger if exists ride_media_rate_limit on public.ride_media;
create trigger ride_media_rate_limit
  before insert on public.ride_media
  for each row execute function public.rate_limit_trigger('ride_media', '300', '1 day');

drop trigger if exists rides_rate_limit on public.rides;
create trigger rides_rate_limit
  before insert on public.rides
  for each row execute function public.rate_limit_trigger('ride', '100', '1 day');

-- ---------------------------------------------------------------------------
-- 4. Pre-registrations follow confirmed emails only
-- ---------------------------------------------------------------------------

-- Rider already has an app account (with a confirmed email) when they pay.
create or replace function public.link_pre_enrollment_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.user_id is null then
    select u.id into new.user_id
    from auth.users u
    where lower(u.email) = new.email
      and u.email_confirmed_at is not null
    limit 1;
  end if;
  return new;
end;
$$;

-- Rider signs up in the app after paying: linked once the email is confirmed
-- (Google and Apple sign-ins are confirmed from the start).
create or replace function public.claim_pre_enrollments()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.email is not null and new.email_confirmed_at is not null then
    update public.pre_enrollments
    set user_id = new.id
    where user_id is null
      and email = lower(new.email);
  end if;
  return new;
end;
$$;

drop trigger if exists on_auth_user_claim_pre_enrollments on auth.users;
create trigger on_auth_user_claim_pre_enrollments
  after insert or update of email, email_confirmed_at on auth.users
  for each row execute function public.claim_pre_enrollments();

-- Sign-up: start with the reserved username only when this (confirmed)
-- email pre-registered, and never auto-generate someone else's reserved
-- username. Otherwise as in 20261027000000_reserved_usernames.sql. An
-- account confirmed later still gets its name: claim_pre_enrollments()
-- links the pre-registration, and apply_reserved_username() renames the
-- profile while onboarding isn't finished.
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
  if new.email_confirmed_at is not null then
    select pe.username into candidate
    from public.pre_enrollments pe
    where pe.email = lower(new.email) and pe.status = 'paid' and pe.username is not null
      and pe.username_released_at is null
      and not exists (select 1 from public.profiles p where p.username = pe.username)
    order by pe.paid_at desc nulls last
    limit 1;
  end if;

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
    -- Unconfirmed: no email, so a reservation under this address isn't
    -- treated as this account's own.
    while exists (select 1 from public.profiles p where p.username = candidate)
       or public.username_held_by_other(
            candidate,
            case when new.email_confirmed_at is not null then new.email end,
            new.id) loop
      n := n + 1;
      candidate := left(base_username, 20 - char_length(n::text)) || n::text;
    end loop;
  end if;

  insert into public.profiles (id, username, display_name, avatar_url, onboarding_completed)
  values (
    new.id,
    candidate,
    left(coalesce(new.raw_user_meta_data->>'full_name', new.raw_user_meta_data->>'name', candidate), 100),
    left(new.raw_user_meta_data->>'avatar_url', 2000),
    false
  )
  on conflict (id) do nothing;

  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- 5. Internal functions aren't part of the API
-- ---------------------------------------------------------------------------

do $$
declare
  f text;
begin
  foreach f in array array[
    -- Triggers.
    'public.set_updated_at()',
    'public.ensure_single_primary_bike()',
    'public.handle_new_user()',
    'public.bump_kudos_count()',
    'public.bump_comments_count()',
    'public.protect_ride_counts()',
    'public.bump_bike_ridden_km()',
    'public.protect_bike_ridden_km()',
    'public.notify_kudos()',
    'public.notify_follow()',
    'public.set_ride_flag()',
    'public.set_ride_track_preview()',
    'public.link_pre_enrollment_user()',
    'public.claim_pre_enrollments()',
    'public.sync_profile_account()',
    'public.push_notification()',
    'public.profiles_guard_pro()',
    'public.profiles_guard_pro_insert()',
    'public.bikes_free_limit()',
    'public.feedback_rate_limit()',
    'public.lock_profile_country()',
    'public.rate_limit_trigger()',
    -- Helpers only the database calls.
    'public.hit_rate_limit(text, integer, interval)',
    'public.refresh_pro(uuid)',
    'public.apply_store_pro(uuid, text, timestamp with time zone)',
    'public.new_admin_panel_key(text)'
  ] loop
    if to_regprocedure(f) is not null then
      execute format('revoke execute on function %s from public, anon, authenticated', f);
    end if;
  end loop;
end $$;

-- Pinned search paths (Supabase's "function_search_path_mutable" lint).
do $$
declare
  f text;
begin
  foreach f in array array[
    'public.set_updated_at()',
    'public.ensure_single_primary_bike()',
    'public.protect_ride_counts()',
    'public.protect_bike_ridden_km()',
    'public.set_ride_track_preview()',
    'public.ride_flag_point(jsonb)',
    'public.ride_track_preview(jsonb, integer)',
    'public.pre_enrollment_hold()',
    'public.profiles_guard_pro()',
    'public.profiles_guard_pro_insert()',
    'public.site_source_label(jsonb)'
  ] loop
    if to_regprocedure(f) is not null then
      execute format('alter function %s set search_path = public', f);
    end if;
  end loop;
end $$;
