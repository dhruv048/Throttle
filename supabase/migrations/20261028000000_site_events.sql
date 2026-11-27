-- Visitor and form events from the landing site (../throttle_landing), for
-- the admin panel (../adminPanel). They answer what pre_enrollments can't:
-- how many people visited, saw the form, started typing and left.
--
-- The page sends events through track_event() with the publishable key. No
-- personal data is stored: no email, username or bike values, only which
-- fields were filled. visitor_id / session_id are random ids the browser
-- makes up (localStorage / sessionStorage).
--
-- Events:
--   page_view         the page loaded
--   form_view         the pre-register form scrolled into view
--   form_start        the visitor typed into the form
--   field_filled      a field holds a usable value (detail.field: email | username | bike)
--   form_submit       pressed Pre-register with a valid form
--   form_error        the submit didn't reach Stripe (detail.reason)
--   checkout_open     sent to Stripe Checkout
--   checkout_cancel   came back from Stripe with "cancel"
--   checkout_success  came back from Stripe after paying
-- Whether a rider paid is read from pre_enrollments (the webhook), not here.
--
-- The admin panel runs from a local file with no sign-in, so it reads
-- through admin_panel_data(), which needs a panel key: a long random secret
-- made in the SQL editor with
--   select public.new_admin_panel_key('my laptop');
-- Only its hash is stored. The key can read the dashboard, nothing else.
-- Revoke keys with: delete from public.admin_panel_keys;
--
-- Needs 20261024000000_pre_enrollments.sql and
-- 20261027000000_reserved_usernames.sql. Safe to re-run.

create table if not exists public.site_events (
  id bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  visitor_id text not null,
  session_id text not null,
  event text not null,
  page text,
  detail jsonb not null default '{}'::jsonb,
  -- utm_source, utm_medium, utm_campaign, utm_content, ref, referrer
  source jsonb not null default '{}'::jsonb,
  device text
);

create index if not exists site_events_created_idx on public.site_events (created_at);
create index if not exists site_events_session_idx on public.site_events (session_id, event);

alter table public.site_events enable row level security;

-- No insert policy: the page writes only through track_event().
drop policy if exists "admins read site events" on public.site_events;
create policy "admins read site events"
  on public.site_events for select
  to authenticated
  using (public.is_admin());

-- ---------------------------------------------------------------------------
-- Record one event (called by the landing page, anon key)
-- ---------------------------------------------------------------------------
create or replace function public.track_event(
  p_visitor text,
  p_session text,
  p_event text,
  p_page text default null,
  p_detail jsonb default '{}'::jsonb,
  p_source jsonb default '{}'::jsonb,
  p_device text default null
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  d jsonb := '{}'::jsonb;
  s jsonb := '{}'::jsonb;
  k text;
begin
  if coalesce(p_visitor, '') !~ '^[A-Za-z0-9_-]{8,40}$'
     or coalesce(p_session, '') !~ '^[A-Za-z0-9_-]{8,40}$'
     or coalesce(p_event, '') not in ('page_view', 'form_view', 'form_start', 'field_filled', 'form_submit',
                                      'form_error', 'checkout_open', 'checkout_cancel', 'checkout_success') then
    return;
  end if;

  -- Keep only known keys, as short strings.
  if jsonb_typeof(p_detail) = 'object' then
    if p_detail->>'field' in ('email', 'username', 'bike') then
      d := jsonb_build_object('field', p_detail->>'field');
    end if;
    if jsonb_typeof(p_detail->'reason') = 'string' then
      d := d || jsonb_build_object('reason', left(p_detail->>'reason', 40));
    end if;
  end if;
  if jsonb_typeof(p_source) = 'object' then
    foreach k in array array['utm_source', 'utm_medium', 'utm_campaign', 'utm_content', 'ref', 'referrer'] loop
      if jsonb_typeof(p_source->k) = 'string' and trim(p_source->>k) <> '' then
        s := s || jsonb_build_object(k, left(trim(p_source->>k), case when k = 'referrer' then 300 else 100 end));
      end if;
    end loop;
  end if;

  -- Form steps count once per tab session (page views every time), and a
  -- session can't flood the table.
  if p_event <> 'page_view' and exists (
    select 1 from public.site_events e
    where e.session_id = p_session and e.event = p_event and e.detail = d
  ) then
    return;
  end if;
  if (select count(*) from public.site_events e where e.session_id = p_session) >= 300 then
    return;
  end if;

  insert into public.site_events (visitor_id, session_id, event, page, detail, source, device)
  values (
    p_visitor, p_session, p_event, left(p_page, 100), d, s,
    case when p_device in ('mobile', 'desktop') then p_device end
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- Where a visit came from, as one label: utm_source, else ref, else the
-- referring site (www. / m. / l. and .com stripped, so instagram.com
-- matches utm_source=instagram), else 'direct'.
-- ---------------------------------------------------------------------------
create or replace function public.site_source_label(src jsonb)
returns text
language sql
immutable
as $$
  select lower(coalesce(
    nullif(trim(src->>'utm_source'), ''),
    nullif(trim(src->>'ref'), ''),
    nullif(regexp_replace(regexp_replace(substring(src->>'referrer' from '^[A-Za-z][A-Za-z0-9+.-]*://([^/:?#]+)'),
                          '^(www|m|l|lm)\.', ''), '\.com$', ''), ''),
    'direct'
  ));
$$;

-- ---------------------------------------------------------------------------
-- Panel keys
-- ---------------------------------------------------------------------------
create table if not exists public.admin_panel_keys (
  key_hash text primary key,   -- sha256 of the key, hex
  label text,
  created_at timestamptz not null default now(),
  last_used_at timestamptz
);
alter table public.admin_panel_keys enable row level security;
-- No policies: nobody reads this table through the API.

-- Makes a new key and returns it (shown once; only the hash is kept).
-- Run it in the SQL editor; the API can't call it.
create or replace function public.new_admin_panel_key(p_label text default null)
returns text
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  k text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
begin
  insert into public.admin_panel_keys (key_hash, label)
  values (encode(sha256(convert_to(k, 'UTF8')), 'hex'), p_label);
  return k;
end;
$$;

-- ---------------------------------------------------------------------------
-- Everything the admin panel shows, for days p_from..p_to (inclusive) in the
-- viewer's time zone. Needs a valid panel key.
-- Visitor numbers count people (visitor_id), not page loads.
-- Registration numbers come from pre_enrollments, counted by email, on the
-- day the rider pressed Pre-register.
-- ---------------------------------------------------------------------------
drop function if exists public.admin_site_stats(date, date, text);

create or replace function public.admin_panel_data(p_key text, p_from date, p_to date, p_tz text default 'UTC')
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  tz text := case when exists (select 1 from pg_timezone_names where name = p_tz) then p_tz else 'UTC' end;
  t0 timestamptz;
  t1 timestamptz;
  result jsonb;
begin
  update public.admin_panel_keys k set last_used_at = now()
  where k.key_hash = encode(sha256(convert_to(coalesce(p_key, ''), 'UTF8')), 'hex');
  if not found then
    raise exception 'bad_key' using errcode = '28000';
  end if;
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 1000 then
    raise exception 'bad_range';
  end if;
  t0 := p_from::timestamp at time zone tz;
  t1 := (p_to + 1)::timestamp at time zone tz;

  with ev as (
    select e.visitor_id, e.event, e.detail, e.created_at,
           (e.created_at at time zone tz)::date as day,
           public.site_source_label(e.source) as src
    from public.site_events e
    where e.created_at >= t0 and e.created_at < t1
  ),
  -- One row per visitor: how far they got.
  v as (
    select ev.visitor_id,
           (array_agg(ev.src order by ev.created_at))[1] as src,
           bool_or(ev.event = 'form_view') as saw_form,
           bool_or(ev.event = 'form_start') as started,
           bool_or(ev.event = 'form_submit') as submitted,
           bool_or(ev.event = 'checkout_open') as to_payment,
           bool_or(ev.event = 'checkout_cancel') as cancelled,
           array_agg(distinct ev.detail->>'field') filter (where ev.event = 'field_filled') as fields
    from ev
    group by ev.visitor_id
  ),
  -- One row per email that pressed Pre-register in the range.
  reg as (
    select p.email,
           bool_or(p.status = 'paid') as paid,
           bool_or(p.status = 'refunded') as refunded,
           min((p.created_at at time zone tz)::date) as day,
           public.site_source_label((array_agg(p.source order by p.created_at))[1]) as src
    from public.pre_enrollments p
    where p.created_at >= t0 and p.created_at < t1
    group by p.email
  ),
  days as (
    select g::date as day
    from generate_series(p_from::timestamp, p_to::timestamp, interval '1 day') g
  ),
  daily as (
    select d.day,
           coalesce(e.visitors, 0) as visitors,
           coalesce(e.saw_form, 0) as saw_form,
           coalesce(e.started_form, 0) as started_form,
           coalesce(e.submitted, 0) as submitted,
           coalesce(r.registered, 0) as registered,
           coalesce(r.paid, 0) as paid
    from days d
    left join (
      select ev.day,
             count(distinct ev.visitor_id) as visitors,
             count(distinct ev.visitor_id) filter (where ev.event = 'form_view') as saw_form,
             count(distinct ev.visitor_id) filter (where ev.event = 'form_start') as started_form,
             count(distinct ev.visitor_id) filter (where ev.event = 'form_submit') as submitted
      from ev group by ev.day
    ) e on e.day = d.day
    left join (
      select reg.day, count(*) as registered, count(*) filter (where reg.paid) as paid
      from reg group by reg.day
    ) r on r.day = d.day
  ),
  by_source as (
    select coalesce(a.src, b.src) as source,
           coalesce(a.visitors, 0) as visitors,
           coalesce(a.started_form, 0) as started_form,
           coalesce(a.submitted, 0) as submitted,
           coalesce(b.registered, 0) as registered,
           coalesce(b.paid, 0) as paid
    from (
      select v.src, count(*) as visitors,
             count(*) filter (where v.started) as started_form,
             count(*) filter (where v.submitted) as submitted
      from v group by v.src
    ) a
    full join (
      select reg.src, count(*) as registered, count(*) filter (where reg.paid) as paid
      from reg group by reg.src
    ) b on a.src = b.src
  )
  select jsonb_build_object(
    'from', p_from,
    'to', p_to,
    'tz', tz,
    'tracking_since', (select min(created_at) from public.site_events),
    'first_at', least((select min(created_at) from public.site_events),
                      (select min(created_at) from public.pre_enrollments)),
    'visitors', (
      select jsonb_build_object(
        'visitors', count(*),
        'saw_form', count(*) filter (where v.saw_form),
        'started_form', count(*) filter (where v.started),
        'submitted', count(*) filter (where v.submitted),
        'left_form', count(*) filter (where v.started and not v.submitted),
        'to_payment', count(*) filter (where v.to_payment),
        'cancelled_checkout', count(*) filter (where v.cancelled),
        'page_views', (select count(*) from ev where ev.event = 'page_view')
      ) from v
    ),
    'registrations', (
      select jsonb_build_object(
        'registered', count(*),
        'paid', count(*) filter (where reg.paid),
        'unpaid', count(*) filter (where not reg.paid and not reg.refunded),
        'refunded', count(*) filter (where reg.refunded and not reg.paid)
      ) from reg
    ),
    'daily', (select coalesce(jsonb_agg(to_jsonb(daily) order by daily.day), '[]'::jsonb) from daily),
    'sources', (
      select coalesce(jsonb_agg(to_jsonb(by_source) order by by_source.visitors desc, by_source.registered desc), '[]'::jsonb)
      from by_source
    ),
    -- Visitors who started the form and left: which fields they had filled.
    'left_form', (
      select coalesce(jsonb_agg(jsonb_build_object('fields', x.fields, 'visitors', x.n) order by x.n desc), '[]'::jsonb)
      from (
        select coalesce(array_to_string(v.fields, ','), '') as fields, count(*) as n
        from v where v.started and not v.submitted
        group by 1
      ) x
    ),
    -- Pressed Pre-register but didn't reach Stripe, and why.
    'form_errors', (
      select coalesce(jsonb_agg(jsonb_build_object('reason', x.reason, 'visitors', x.n) order by x.n desc), '[]'::jsonb)
      from (
        select coalesce(ev.detail->>'reason', 'unknown') as reason, count(distinct ev.visitor_id) as n
        from ev where ev.event = 'form_error'
        group by 1
      ) x
    ),
    -- Everyone who pressed Pre-register in the range, newest first.
    'registrations_list', (
      select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc), '[]'::jsonb)
      from (
        select p.id, p.created_at, p.email, p.username, p.bike, p.status, p.source,
               p.amount_cents, p.currency, p.paid_at
        from public.pre_enrollments p
        where p.created_at >= t0 and p.created_at < t1
        order by p.created_at desc
        limit 5000
      ) x
    )
  ) into result;

  return result;
end;
$$;

revoke all on function public.track_event(text, text, text, text, jsonb, jsonb, text) from public;
revoke all on function public.new_admin_panel_key(text) from public, anon, authenticated;
revoke all on function public.admin_panel_data(text, date, date, text) from public;
grant execute on function public.track_event(text, text, text, text, jsonb, jsonb, text) to anon, authenticated;
-- The key check is inside, so the panel calls it with the publishable key.
grant execute on function public.admin_panel_data(text, date, date, text) to anon, authenticated;
grant execute on function public.site_source_label(jsonb) to anon, authenticated;
