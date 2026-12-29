-- Makes two-factor sign-in required for admins. Run once in the SQL Editor (safe to re-run), after upgrade-admin-2fa.sql.
-- New databases already have this from install.sql.
-- ---------- Admin logins must use two-factor sign-in ----------
-- Every permission in this database goes through has_role() and has_any_role(). A login with the admin role now has
-- no access at all, not even through its other roles, until it has signed in with a 2FA code ("aal2", set by Supabase
-- in the sign-in itself, so the app can't fake it). Other logins are unchanged, and so is the SQL Editor.
-- Before running this on a database in use: have every admin tap Set Up 2FA on the start page. One who hasn't is
-- sent to set it up at their next sign-in. Safe to re-run. To undo it: sql/undo-require-admin-2fa.sql
create or replace function public.needs_two_factor()
returns boolean language sql stable security definer set search_path = ''
as $$
  select coalesce(auth.jwt() ->> 'aal', '') <> 'aal2'
     and exists (select 1 from public.user_roles ur where ur.user_id = auth.uid() and ur.role = 'admin')
     and not exists (select 1 from public.disabled_logins d where d.user_id = auth.uid());
$$;

create or replace function public.has_role(r public.app_role)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.user_roles ur
                 where ur.user_id = auth.uid() and (ur.role = r or ur.role = 'admin'))
     and not exists (select 1 from public.disabled_logins d where d.user_id = auth.uid())
     and not public.needs_two_factor();
$$;

create or replace function public.has_any_role()
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.user_roles ur where ur.user_id = auth.uid())
     and not exists (select 1 from public.disabled_logins d where d.user_id = auth.uid())
     and not public.needs_two_factor();
$$;

revoke all on function public.needs_two_factor(), public.has_role(public.app_role), public.has_any_role() from public, anon;
grant execute on function public.needs_two_factor(), public.has_role(public.app_role), public.has_any_role() to authenticated;
