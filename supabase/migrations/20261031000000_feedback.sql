-- Feedback riders send from the app (Profile → Feedback): ideas, bugs,
-- anything else. Riders can only add their own; admins read them (the
-- admin panel, or the SQL editor):
--   select f.created_at, p.username, f.kind, f.message
--   from public.feedback f left join public.profiles p on p.id = f.user_id
--   order by f.created_at desc;
--
-- Needs 20261024000000_pre_enrollments.sql (is_admin()). Safe to re-run.

create table if not exists public.feedback (
  id bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  kind text not null default 'idea' check (kind in ('idea', 'bug', 'other')),
  message text not null check (char_length(btrim(message)) between 1 and 2000),
  -- 'ios' / 'android', so a bug can be looked for on the right phone.
  platform text check (platform is null or char_length(platform) <= 20)
);

create index if not exists feedback_created_idx on public.feedback (created_at desc);
create index if not exists feedback_user_idx on public.feedback (user_id, created_at desc);

alter table public.feedback enable row level security;

drop policy if exists "riders send feedback" on public.feedback;
create policy "riders send feedback"
  on public.feedback for insert
  to authenticated
  with check (user_id = auth.uid());

drop policy if exists "admins read feedback" on public.feedback;
create policy "admins read feedback"
  on public.feedback for select
  to authenticated
  using (public.is_admin());

-- No rider can flood it: 20 a day each.
create or replace function public.feedback_rate_limit()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if (select count(*) from public.feedback f
      where f.user_id = new.user_id
        and f.created_at > now() - interval '1 day') >= 20 then
    raise exception 'too_much_feedback' using errcode = 'P0001';
  end if;
  return new;
end;
$$;

revoke all on function public.feedback_rate_limit() from public, anon, authenticated;

drop trigger if exists feedback_rate_limit on public.feedback;
create trigger feedback_rate_limit
  before insert on public.feedback
  for each row execute function public.feedback_rate_limit();
