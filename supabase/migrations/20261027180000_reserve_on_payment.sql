-- Usernames are reserved only when the payment succeeds.
--
-- Before: starting a checkout held the username for 45 minutes.
-- Now: starting a checkout holds nothing. The site and checkout still refuse
-- names that are already taken (another rider's profile or a paid
-- reservation), but the name becomes the rider's only when Stripe confirms
-- the payment (stripe-webhook -> complete_pre_enrollment). If two riders pay
-- for the same name, the first payment to land gets it.
--
-- If the name was taken while a rider was paying (someone else's payment
-- landed first, or an app account took it), their payment still counts: the
-- pre-enrollment is marked paid, the name they asked for is kept in
-- username_requested, and admin_note says they need to pick another one.
--
-- Runs after 20261027000000_reserved_usernames.sql and
-- 20261027120000_username_changes.sql and keeps the latter's rule that a
-- released username (username_released_at) no longer holds its place.
-- Works whether or not 20261027120000 has been applied. Safe to re-run.

alter table public.pre_enrollments add column if not exists username_released_at timestamptz;
alter table public.pre_enrollments add column if not exists username_requested text;

-- Only a paid, unreleased reservation holds a username.
drop index if exists public.pre_enrollments_username_held_uidx;
create unique index pre_enrollments_username_held_uidx
  on public.pre_enrollments (username)
  where username is not null
    and status = 'paid'
    and username_released_at is null;

-- Is this username reserved (paid, not released) by someone other than this rider?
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

-- Used by create-checkout (service role only): checks the email and the
-- username and records a pending pre-enrollment. Holds nothing.
-- Raises 'invalid_username' or 'username_taken'. Returns the row id, or the
-- email's existing paid row with already_paid = true.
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

  -- Already paid with this email: nothing more to pay.
  return query
    select pe.id, pe.username, true from public.pre_enrollments pe
    where pe.email = em and pe.status = 'paid'
    order by pe.paid_at desc nulls last limit 1;
  if found then return; end if;

  -- This email's earlier unfinished checkouts are replaced by this one.
  update public.pre_enrollments pe set status = 'expired'
  where pe.email = em and pe.status = 'pending';

  if name is not null and (
    exists (
      select 1 from public.profiles pr
      left join auth.users u on u.id = pr.id
      where pr.username = name and lower(coalesce(u.email, '')) <> em
    )
    or public.username_held_by_other(name, em, null)
  ) then
    raise exception 'username_taken';
  end if;

  insert into public.pre_enrollments (email, username, bike, source)
  values (em, name, nullif(trim(coalesce(p_bike, '')), ''), coalesce(p_source, '{}'::jsonb))
  returning pre_enrollments.id into new_id;

  return query select new_id, name, false;
end;
$$;

-- Used by stripe-webhook (service role only) when Stripe confirms a payment:
-- marks the pre-enrollment paid and reserves its username, unless the name
-- was taken while the rider was paying. Safe to call more than once (Stripe
-- retries): an already-paid row is left as it is.
-- Returns status 'paid', 'paid_username_taken', 'already_paid' or 'not_found',
-- and the username the rider ended up with.
create or replace function public.complete_pre_enrollment(
  p_id uuid,
  p_session_id text default null,
  p_payment_intent text default null,
  p_customer text default null,
  p_amount_cents int default null,
  p_currency text default null
)
returns table (status text, username text)
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  r public.pre_enrollments%rowtype;
  lost boolean := false;
  note text;
begin
  select * into r from public.pre_enrollments pe where pe.id = p_id for update;
  if not found then
    return query select 'not_found'::text, null::text;
    return;
  end if;
  if r.status = 'paid' then
    return query select 'already_paid'::text, r.username;
    return;
  end if;

  if r.username is not null and (
    exists (
      select 1 from public.profiles pr
      left join auth.users u on u.id = pr.id
      where pr.username = r.username and lower(coalesce(u.email, '')) <> r.email
    )
    or public.username_held_by_other(r.username, r.email, null)
  ) then
    lost := true;
  end if;

  begin
    update public.pre_enrollments pe set
      status = 'paid',
      paid_at = now(),
      stripe_checkout_session_id = coalesce(p_session_id, pe.stripe_checkout_session_id),
      stripe_payment_intent_id = coalesce(p_payment_intent, pe.stripe_payment_intent_id),
      stripe_customer_id = coalesce(p_customer, pe.stripe_customer_id),
      amount_cents = coalesce(p_amount_cents, pe.amount_cents),
      currency = coalesce(p_currency, pe.currency),
      username = case when lost then null else pe.username end,
      username_requested = case when lost then pe.username else pe.username_requested end
    where pe.id = p_id;
  exception when unique_violation then
    -- Another payment for the same name landed at the same moment.
    lost := true;
    update public.pre_enrollments pe set
      status = 'paid',
      paid_at = now(),
      stripe_checkout_session_id = coalesce(p_session_id, pe.stripe_checkout_session_id),
      stripe_payment_intent_id = coalesce(p_payment_intent, pe.stripe_payment_intent_id),
      stripe_customer_id = coalesce(p_customer, pe.stripe_customer_id),
      amount_cents = coalesce(p_amount_cents, pe.amount_cents),
      currency = coalesce(p_currency, pe.currency),
      username = null,
      username_requested = pe.username
    where pe.id = p_id;
  end;

  if lost then
    note := format('@%s was taken before this payment completed; the rider needs to pick another username in the app.', r.username);
    update public.pre_enrollments pe
    set admin_note = concat_ws(E'\n', nullif(pe.admin_note, ''), note)
    where pe.id = p_id;
    return query select 'paid_username_taken'::text, null::text;
  else
    return query select 'paid'::text, r.username;
  end if;
end;
$$;

revoke all on function public.complete_pre_enrollment(uuid, text, text, text, int, text) from public;
revoke all on function public.start_pre_enrollment(text, text, jsonb, text) from public;
grant execute on function public.complete_pre_enrollment(uuid, text, text, text, int, text) to service_role;
grant execute on function public.start_pre_enrollment(text, text, jsonb, text) to service_role;
