-- Lock down the pre-registration functions that only the edge functions (or
-- the database itself) may call.
--
-- Supabase grants EXECUTE on every new function to anon and authenticated
-- by default, so "revoke ... from public" in the earlier migrations wasn't
-- enough: anyone with the site's publishable key could call these. Most
-- importantly complete_pre_enrollment(), which marks a pre-registration paid.
--
-- Still public on purpose: username_status() and pre_enrollment_count() (the
-- site), is_founding_rider() and my_reserved_username() (signed-in riders),
-- is_admin() (signed-in, for row-level security).
--
-- Safe to re-run.

do $$
declare
  f text;
begin
  foreach f in array array[
    'public.complete_pre_enrollment(uuid, text, text, text, integer, text)',
    'public.start_pre_enrollment(text, text, jsonb, text)',
    'public.username_held_by_other(text, text, uuid)',
    'public.pre_enrollment_hold()',
    'public.link_pre_enrollment_user()',
    'public.claim_pre_enrollments()',
    'public.apply_reserved_username()',
    'public.protect_reserved_username()',
    'public.release_reserved_username()'
  ] loop
    if to_regprocedure(f) is not null then
      execute format('revoke execute on function %s from public, anon, authenticated', f);
    end if;
  end loop;
end $$;

-- The edge functions use the service role.
grant execute on function public.complete_pre_enrollment(uuid, text, text, text, integer, text) to service_role;
grant execute on function public.start_pre_enrollment(text, text, jsonb, text) to service_role;

-- Only signed-in riders need these (anon gets nothing useful from them).
revoke execute on function public.my_reserved_username() from public, anon;
revoke execute on function public.is_founding_rider(uuid) from public, anon;
