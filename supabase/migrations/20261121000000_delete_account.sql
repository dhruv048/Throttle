-- Deleting an account from the app (Settings → Account → Delete account).
--
-- delete_my_account() removes the signed-in rider's auth user. Everything
-- of theirs goes with it: every table points at auth.users or profiles with
-- ON DELETE CASCADE (profiles, bikes, rides and their tracks, kudos,
-- comments, follows, notifications, ride media rows, push tokens, Pro
-- grants...). Site events keep their rows with the user set to null.
--
-- Storage files (photos, ride cards, journal media) can't be removed from
-- SQL: the app deletes the rider's own folders through the Storage API
-- first, then calls this.
--
-- A Paddle subscription is not cancelled here: the app asks Pro riders to
-- cancel it first.
-- Safe to re-run.

create or replace function public.delete_my_account()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'Not signed in' using errcode = '28000';
  end if;
  delete from auth.users where id = uid;
end;
$$;

-- Only a signed-in rider, for their own account.
revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
