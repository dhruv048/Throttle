-- Throttle Pro: $15.99 a year through Paddle (no commitment, cancel any
-- time), or free time from a referral code ("founderFriend": a year).
--
-- What Pro unlocks is mostly decided in the app (speed and elevation
-- charts, every ride card). Two limits are also held here, so they can't be
-- got round: free riders keep one vehicle in their garage, and only Pro
-- riders can follow others.
--
-- Where Pro comes from: rows in pro_grants (a Paddle subscription's paid
-- period, a redeemed code, a grant by hand). profiles.pro_until is the
-- latest of them, kept by refresh_pro(); it's public (other riders see the
-- PRO badge), and riders can't set it themselves.
-- Safe to re-run.

-- ---------------------------------------------------------------------------
-- 1. Pro time, and who has it.
-- ---------------------------------------------------------------------------

alter table public.profiles
  add column if not exists pro_until timestamptz;

create table if not exists public.pro_grants (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  -- 'paddle' (a subscription), 'referral' (a code), 'admin' (by hand).
  source text not null check (source in ('paddle', 'referral', 'admin', 'apple')),
  -- The Paddle subscription (sub_…), the code, or a note.
  ref text not null,
  starts_at timestamptz not null default now(),
  ends_at timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, source, ref)
);

create index if not exists pro_grants_user_idx on public.pro_grants (user_id);

alter table public.pro_grants enable row level security;

drop policy if exists "pro_grants_select_own" on public.pro_grants;
create policy "pro_grants_select_own" on public.pro_grants
  for select using (auth.uid() = user_id);

-- The rider's Paddle subscription, for "Manage subscription" and the
-- renewal date. Written only by the paddle-webhook function.
create table if not exists public.pro_subscriptions (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  paddle_subscription_id text unique,
  paddle_customer_id text,
  -- Paddle's: active, trialing, past_due, paused, canceled.
  status text not null,
  current_period_end timestamptz,
  -- Set when the rider has cancelled: Pro runs until then, then stops.
  cancel_at timestamptz,
  updated_at timestamptz not null default now()
);

alter table public.pro_subscriptions enable row level security;

drop policy if exists "pro_subscriptions_select_own" on public.pro_subscriptions;
create policy "pro_subscriptions_select_own" on public.pro_subscriptions
  for select using (auth.uid() = user_id);

create or replace function public.is_pro(p_user uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select pro_until > now() from public.profiles where id = p_user), false);
$$;

grant execute on function public.is_pro(uuid) to anon, authenticated;

-- profiles.pro_until = the latest end of the rider's grants.
create or replace function public.refresh_pro(p_user uuid)
returns timestamptz
language plpgsql
security definer
set search_path = public
as $$
declare
  until timestamptz;
begin
  select max(ends_at) into until from public.pro_grants where user_id = p_user;
  perform set_config('throttle.pro_write', 'on', true);
  update public.profiles set pro_until = until where id = p_user;
  perform set_config('throttle.pro_write', 'off', true);
  return until;
end;
$$;

revoke all on function public.refresh_pro(uuid) from public, anon, authenticated;

-- Riders update their own profile, but never pro_until: only
-- refresh_pro() (and the service role) may.
create or replace function public.profiles_guard_pro()
returns trigger
language plpgsql
as $$
begin
  if new.pro_until is distinct from old.pro_until
     and coalesce(current_setting('throttle.pro_write', true), 'off') <> 'on'
     and coalesce(current_setting('request.jwt.claim.role', true), '') <> 'service_role'
     and current_user not in ('postgres', 'supabase_admin', 'service_role') then
    new.pro_until := old.pro_until;
  end if;
  return new;
end;
$$;

drop trigger if exists profiles_guard_pro on public.profiles;
create trigger profiles_guard_pro
  before update on public.profiles
  for each row execute function public.profiles_guard_pro();

-- A new account never starts with Pro time it didn't get.
create or replace function public.profiles_guard_pro_insert()
returns trigger
language plpgsql
as $$
begin
  if coalesce(current_setting('request.jwt.claim.role', true), '') = 'authenticated' then
    new.pro_until := null;
  end if;
  return new;
end;
$$;

drop trigger if exists profiles_guard_pro_insert on public.profiles;
create trigger profiles_guard_pro_insert
  before insert on public.profiles
  for each row execute function public.profiles_guard_pro_insert();

-- Called by paddle-webhook (service role): a subscription's paid period, or
-- its end. p_ends_at null ends it now (refund, chargeback).
create or replace function public.apply_paddle_subscription(
  p_user uuid,
  p_subscription text,
  p_customer text,
  p_status text,
  p_period_end timestamptz,
  p_cancel_at timestamptz)
returns timestamptz
language plpgsql
security definer
set search_path = public
as $$
declare
  ends timestamptz := coalesce(p_cancel_at, p_period_end);
begin
  insert into public.pro_subscriptions as s
    (user_id, paddle_subscription_id, paddle_customer_id, status,
     current_period_end, cancel_at, updated_at)
  values (p_user, p_subscription, p_customer, p_status, p_period_end,
          p_cancel_at, now())
  on conflict (user_id) do update
    set paddle_subscription_id = excluded.paddle_subscription_id,
        paddle_customer_id = coalesce(excluded.paddle_customer_id, s.paddle_customer_id),
        status = excluded.status,
        current_period_end = excluded.current_period_end,
        cancel_at = excluded.cancel_at,
        updated_at = now();

  if p_status in ('active', 'trialing', 'past_due', 'canceled') and ends is not null then
    insert into public.pro_grants (user_id, source, ref, ends_at)
    values (p_user, 'paddle', p_subscription, ends)
    on conflict (user_id, source, ref) do update
      set ends_at = excluded.ends_at, updated_at = now();
  else
    -- Paused, or ended early: Pro from this subscription stops now.
    update public.pro_grants set ends_at = least(ends_at, now()), updated_at = now()
      where user_id = p_user and source = 'paddle' and ref = p_subscription;
  end if;
  return public.refresh_pro(p_user);
end;
$$;

revoke all on function public.apply_paddle_subscription(uuid, text, text, text, timestamptz, timestamptz)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 2. Referral codes. Codes match in any case ("FOUNDERFRIEND" works too);
--    each rider can use a code once. Time from a code starts when the rider's
--    current Pro ends, so it never overlaps a paid year.
-- ---------------------------------------------------------------------------

create table if not exists public.referral_codes (
  code text primary key check (code = lower(code)),
  -- Days of Pro it gives.
  days int not null check (days > 0),
  -- How many riders may use it; null for no limit.
  max_uses int check (max_uses is null or max_uses > 0),
  uses int not null default 0,
  active boolean not null default true,
  expires_at timestamptz,
  note text,
  created_at timestamptz not null default now()
);

-- Nobody reads codes directly: only redeem_referral_code() does.
alter table public.referral_codes enable row level security;

create table if not exists public.referral_redemptions (
  code text not null references public.referral_codes (code) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  redeemed_at timestamptz not null default now(),
  pro_until timestamptz not null,
  primary key (code, user_id)
);

alter table public.referral_redemptions enable row level security;

drop policy if exists "referral_redemptions_select_own" on public.referral_redemptions;
create policy "referral_redemptions_select_own" on public.referral_redemptions
  for select using (auth.uid() = user_id);

insert into public.referral_codes (code, days, note)
values ('founderfriend', 365, 'Friends of the founders: a year of Pro')
on conflict (code) do nothing;

-- Redeems p_code for the signed-in rider; returns their new pro_until.
-- Raises 'invalid_code', 'code_used' (by this rider) or 'code_used_up'.
create or replace function public.redeem_referral_code(p_code text)
returns timestamptz
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  c public.referral_codes;
  starts timestamptz;
  ends timestamptz;
begin
  if uid is null then
    raise exception 'not signed in';
  end if;
  select * into c from public.referral_codes
    where code = lower(trim(p_code))
    for update;
  if not found or not c.active or (c.expires_at is not null and c.expires_at < now()) then
    raise exception 'invalid_code' using hint = 'invalid_code';
  end if;
  if exists (select 1 from public.referral_redemptions
             where code = c.code and user_id = uid) then
    raise exception 'code_used' using hint = 'code_used';
  end if;
  if c.max_uses is not null and c.uses >= c.max_uses then
    raise exception 'code_used_up' using hint = 'code_used_up';
  end if;

  select greatest(now(), coalesce(pro_until, now())) into starts
    from public.profiles where id = uid;
  ends := starts + make_interval(days => c.days);

  insert into public.pro_grants (user_id, source, ref, starts_at, ends_at)
  values (uid, 'referral', c.code, starts, ends);
  insert into public.referral_redemptions (code, user_id, pro_until)
  values (c.code, uid, ends);
  update public.referral_codes set uses = uses + 1 where code = c.code;
  return public.refresh_pro(uid);
end;
$$;

revoke all on function public.redeem_referral_code(text) from public, anon;
grant execute on function public.redeem_referral_code(text) to authenticated;

-- ---------------------------------------------------------------------------
-- 3. Free limits, held by the database too.
-- ---------------------------------------------------------------------------

-- Following other riders is Pro. Unfollowing is always allowed.
drop policy if exists "follows_insert_own" on public.follows;
create policy "follows_insert_own"
  on public.follows for insert
  to authenticated
  with check (follower_id = auth.uid() and public.is_pro(auth.uid()));

-- One vehicle in a free garage. (Riders who had more before Pro keep them.)
create or replace function public.bikes_free_limit()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_pro(new.user_id)
     and exists (select 1 from public.bikes where user_id = new.user_id) then
    raise exception 'pro_required' using hint = 'pro_required',
      detail = 'Free riders keep one vehicle in their garage.';
  end if;
  return new;
end;
$$;

drop trigger if exists bikes_free_limit on public.bikes;
create trigger bikes_free_limit
  before insert on public.bikes
  for each row execute function public.bikes_free_limit();
