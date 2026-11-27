-- Pre-enrollment from the landing site (../throttle_landing): riders pay a
-- one-time $1.99 through Stripe to pre-register for Pro before launch.
--
-- Rows are written only by the landing site's edge functions (service role):
--   create-checkout  inserts a 'pending' row and opens a Stripe Checkout
--   stripe-webhook   marks it 'paid' / 'expired' / 'failed' / 'refunded'
-- Riders can read their own row once they sign in to the app with the same
-- email (user_id is linked automatically). Admins (public.admins) can read and
-- edit every row, ready for the admin panel.
--
-- Safe to re-run.

-- ---------------------------------------------------------------------------
-- Admins (for the admin panel)
-- ---------------------------------------------------------------------------

create table if not exists public.admins (
  user_id uuid primary key references auth.users (id) on delete cascade,
  -- 'viewer' can read admin data; 'admin' can also change it.
  role text not null default 'admin' check (role in ('admin', 'viewer')),
  created_at timestamptz not null default now()
);

alter table public.admins enable row level security;

-- Add admins from the SQL editor, e.g.:
--   insert into public.admins (user_id)
--   select id from auth.users where email = 'you@example.com';

create or replace function public.is_admin(min_role text default 'viewer')
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.admins a
    where a.user_id = auth.uid()
      and (min_role = 'viewer' or a.role = 'admin')
  );
$$;

drop policy if exists "admins read admins" on public.admins;
create policy "admins read admins"
  on public.admins for select
  to authenticated
  using (user_id = auth.uid() or public.is_admin());

-- ---------------------------------------------------------------------------
-- Pre-enrollments
-- ---------------------------------------------------------------------------

do $$ begin
  create type public.pre_enrollment_status as enum
    ('pending', 'paid', 'failed', 'expired', 'refunded');
exception when duplicate_object then null;
end $$;

create table if not exists public.pre_enrollments (
  id uuid primary key default gen_random_uuid(),
  email text not null,
  bike text,
  plan text not null default 'pre_register',
  status public.pre_enrollment_status not null default 'pending',
  amount_cents int,
  currency text,
  stripe_checkout_session_id text unique,
  stripe_payment_intent_id text,
  stripe_customer_id text,
  -- The app account this belongs to, linked by email (see triggers below).
  user_id uuid references auth.users (id) on delete set null,
  -- Where the rider came from: utm_source, utm_medium, utm_campaign, ref, referrer.
  source jsonb not null default '{}'::jsonb,
  -- Free-form notes for the admin panel.
  admin_note text,
  paid_at timestamptz,
  refunded_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint pre_enrollments_email_format check (
    email = lower(email) and char_length(email) between 3 and 254 and email like '%_@_%'
  ),
  constraint pre_enrollments_bike_len check (bike is null or char_length(bike) <= 80)
);

create index if not exists pre_enrollments_email_idx on public.pre_enrollments (email);
create index if not exists pre_enrollments_status_created_idx
  on public.pre_enrollments (status, created_at desc);
create index if not exists pre_enrollments_user_id_idx
  on public.pre_enrollments (user_id) where user_id is not null;
create index if not exists pre_enrollments_payment_intent_idx
  on public.pre_enrollments (stripe_payment_intent_id) where stripe_payment_intent_id is not null;

drop trigger if exists pre_enrollments_set_updated_at on public.pre_enrollments;
create trigger pre_enrollments_set_updated_at
  before update on public.pre_enrollments
  for each row execute function public.set_updated_at();

alter table public.pre_enrollments enable row level security;

-- No insert/delete policies: only the edge functions (service role) write rows.
drop policy if exists "riders read own pre-enrollment" on public.pre_enrollments;
create policy "riders read own pre-enrollment"
  on public.pre_enrollments for select
  to authenticated
  using (user_id = auth.uid() or public.is_admin());

drop policy if exists "admins update pre-enrollments" on public.pre_enrollments;
create policy "admins update pre-enrollments"
  on public.pre_enrollments for update
  to authenticated
  using (public.is_admin('admin'))
  with check (public.is_admin('admin'));

-- ---------------------------------------------------------------------------
-- Link pre-enrollments to app accounts by email
-- ---------------------------------------------------------------------------

-- Rider already has an app account when they pay.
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
    limit 1;
  end if;
  return new;
end;
$$;

drop trigger if exists pre_enrollments_link_user on public.pre_enrollments;
create trigger pre_enrollments_link_user
  before insert or update of email on public.pre_enrollments
  for each row execute function public.link_pre_enrollment_user();

-- Rider signs up in the app after paying.
create or replace function public.claim_pre_enrollments()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.email is not null then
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
  after insert or update of email on auth.users
  for each row execute function public.claim_pre_enrollments();

-- Link anyone who already exists.
update public.pre_enrollments p
set user_id = u.id
from auth.users u
where p.user_id is null
  and lower(u.email) = p.email;

-- ---------------------------------------------------------------------------
-- Public helpers
-- ---------------------------------------------------------------------------

-- How many founding riders have paid (the landing page shows this).
create or replace function public.pre_enrollment_count()
returns int
language sql
stable
security definer
set search_path = public
as $$
  select count(distinct email)::int
  from public.pre_enrollments
  where status = 'paid';
$$;

-- Whether a rider has paid to pre-register (for the app).
create or replace function public.is_founding_rider(uid uuid default auth.uid())
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.pre_enrollments p
    where p.user_id = uid
      and p.status = 'paid'
  );
$$;

revoke all on function public.pre_enrollment_count() from public;
revoke all on function public.is_founding_rider(uuid) from public;
revoke all on function public.is_admin(text) from public;
grant execute on function public.pre_enrollment_count() to anon, authenticated;
grant execute on function public.is_founding_rider(uuid) to authenticated;
grant execute on function public.is_admin(text) to authenticated;
