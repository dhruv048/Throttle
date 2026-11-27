-- Throttle Pro is bought in the app: Apple In-App Purchase and Google Play
-- Billing, through RevenueCat. The revenuecat-webhook function asks
-- RevenueCat what the rider has and records it with apply_store_pro().
-- The Paddle web checkout (20261120000000_throttle_pro.sql) is gone.
-- Safe to re-run.

alter table public.pro_grants drop constraint if exists pro_grants_source_check;
alter table public.pro_grants
  add constraint pro_grants_source_check
  check (source in ('apple', 'google', 'referral', 'admin', 'paddle'));

-- The rider's Pro from a store: until p_ends_at (null or past: it's over).
-- One grant per store, kept up to date as it renews, is cancelled or ends.
create or replace function public.apply_store_pro(
  p_user uuid,
  p_source text,
  p_ends_at timestamptz)
returns timestamptz
language plpgsql
security definer
set search_path = public
as $$
begin
  if p_source not in ('apple', 'google') then
    raise exception 'unknown store %', p_source;
  end if;
  if not exists (select 1 from public.profiles where id = p_user) then
    return null;
  end if;
  insert into public.pro_grants (user_id, source, ref, ends_at)
  values (p_user, p_source, 'revenuecat', coalesce(p_ends_at, now()))
  on conflict (user_id, source, ref) do update
    set ends_at = excluded.ends_at, updated_at = now();
  return public.refresh_pro(p_user);
end;
$$;

revoke all on function public.apply_store_pro(uuid, text, timestamptz)
  from public, anon, authenticated;

-- Paddle subscriptions are no longer sold.
drop function if exists public.apply_paddle_subscription(uuid, text, text, text, timestamptz, timestamptz);
drop table if exists public.pro_subscriptions;

-- Coupons (Android, and anywhere a code is entered rather than Apple's
-- offer codes) are rows here. To make one:
--   insert into public.referral_codes (code, days, max_uses, note)
--   values ('summer24', 30, 100, 'Summer: a month of Pro, 100 riders');
-- code is lower case (riders may type it in any case); max_uses null is
-- unlimited; set active = false to stop one.
