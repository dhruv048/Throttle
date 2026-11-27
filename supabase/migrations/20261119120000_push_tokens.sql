-- Push notifications: each phone's push token, and a trigger that hands
-- every new notification to the send-push Edge Function
-- (supabase/functions/send-push), which sends it to the rider's phones.
-- Safe to re-run.

create table if not exists public.push_tokens (
  token text primary key,
  user_id uuid not null references public.profiles (id) on delete cascade,
  -- 'ios' (APNs) or 'android' (FCM).
  platform text not null check (platform in ('ios', 'android')),
  -- APNs has a sandbox for development builds.
  environment text not null default 'production'
    check (environment in ('development', 'production')),
  updated_at timestamptz not null default now()
);

create index if not exists push_tokens_user_idx on public.push_tokens (user_id);

alter table public.push_tokens enable row level security;

-- A rider sees and removes their own phones' tokens; tokens are written
-- only through register_push_token() below.
drop policy if exists "push_tokens_select_own" on public.push_tokens;
create policy "push_tokens_select_own" on public.push_tokens
  for select using (auth.uid() = user_id);

drop policy if exists "push_tokens_delete_own" on public.push_tokens;
create policy "push_tokens_delete_own" on public.push_tokens
  for delete using (auth.uid() = user_id);

-- This phone's token for the signed-in rider. A phone signed in to another
-- account before (a shared phone) moves over to this one, so pushes for
-- the last rider stop.
create or replace function public.register_push_token(
  p_token text, p_platform text, p_environment text default 'production')
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'not signed in';
  end if;
  insert into public.push_tokens (token, user_id, platform, environment, updated_at)
  values (p_token, auth.uid(), p_platform, p_environment, now())
  on conflict (token) do update
    set user_id = excluded.user_id,
        platform = excluded.platform,
        environment = excluded.environment,
        updated_at = now();
end;
$$;

revoke all on function public.register_push_token(text, text, text) from public;
grant execute on function public.register_push_token(text, text, text) to authenticated;

-- ---------------------------------------------------------------------------
-- New notification -> send-push. The function's URL and a key to call it
-- with come from Vault (Dashboard > Project Settings > Vault):
--   project_url       https://<project-ref>.supabase.co
--   service_role_key  the project's service_role key
-- Without them the trigger does nothing, and notifications still show
-- in the app as before.
-- ---------------------------------------------------------------------------

create extension if not exists pg_net with schema extensions;

create or replace function public.push_notification()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  base text;
  key text;
begin
  select decrypted_secret into base from vault.decrypted_secrets
    where name = 'project_url' limit 1;
  select decrypted_secret into key from vault.decrypted_secrets
    where name = 'service_role_key' limit 1;
  if base is null or key is null then
    return new;
  end if;
  -- Only the notification's id goes: the function reads the rest.
  perform net.http_post(
    url := rtrim(base, '/') || '/functions/v1/send-push',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || key),
    body := jsonb_build_object('notification_id', new.id)
  );
  return new;
exception when others then
  -- A push that can't go never stops the notification itself.
  return new;
end;
$$;

drop trigger if exists notifications_push_ai on public.notifications;
create trigger notifications_push_ai
  after insert on public.notifications
  for each row execute function public.push_notification();
