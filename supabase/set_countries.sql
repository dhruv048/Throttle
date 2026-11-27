-- Countries for riders who signed up before the app asked for one.
-- Run in the Supabase SQL Editor, after 20261101000000_profile_country.sql.
-- The SQL editor can set or change any rider's country; the app can't
-- change it once it's set. Codes are ISO 3166-1 alpha-2, in capitals:
-- NP Nepal, IN India, US United States, GB United Kingdom, DE Germany,
-- CA Canada, AU Australia… (the full list is lib/countries.dart).

-- 1. Who has no country yet.
select id, username, display_name, city, created_at
from public.profiles
where country is null
order by created_at;

-- 2. Set them, one line per rider (by username). Edit the list, then run.
update public.profiles p
set country = upper(v.country)
from (values
  ('dhruv048', 'NP'),
  ('some_rider', 'IN')
) as v (username, country)
where p.username = v.username;

-- 3. Or give everyone still without one the same country.
-- update public.profiles set country = 'NP' where country is null;

-- 4. Check.
select username, display_name, city, country
from public.profiles
order by country nulls first, username;
