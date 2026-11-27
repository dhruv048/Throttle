-- Discover's "Popular rides": public rides ranked by kudos and comments,
-- with newer rides ahead of older ones of the same standing (a ride's score
-- halves roughly every week or two), one page at a time.
--
-- popular_ride_ids() returns only ids, in order; the app then loads those
-- rides the usual way (rider, bike, track preview). Runs as the caller, so
-- RLS still applies; the caller's own rides are left out. A page is at most
-- 50 rides. Until this is applied the app ranks by kudos alone.
--
-- Safe to re-run.

create or replace function public.popular_ride_ids(p_offset int default 0, p_limit int default 10)
returns table (id uuid)
language sql
stable
security invoker
set search_path = public
as $$
  select r.id
  from public.rides r
  where r.visibility = 'public'
    and r.user_id is distinct from auth.uid()
  order by
    (r.kudos_count + 0.5 * r.comments_count + 1)
      / power(extract(epoch from now() - coalesce(r.started_at, r.created_at)) / 86400.0 + 2, 1.2) desc,
    r.created_at desc,
    r.id
  offset greatest(coalesce(p_offset, 0), 0)
  limit least(greatest(coalesce(p_limit, 10), 1), 50);
$$;

revoke all on function public.popular_ride_ids(int, int) from public, anon;
grant execute on function public.popular_ride_ids(int, int) to authenticated;
