-- Makes two-factor sign-in optional for admins again (undoes upgrade-require-admin-2fa.sql).
-- For emergencies, such as every admin being locked out. Run it in the SQL Editor. install.sql turns the requirement back on.
create or replace function public.needs_two_factor()
returns boolean language sql stable security definer set search_path = ''
as $$ select false $$;
