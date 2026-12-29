-- Two-factor sign-in for admins. Run once in the SQL Editor (safe to re-run).
-- New databases already have this from install.sql.
-- ---------- Two-factor sign-in for admins (User Admin page) ----------
-- Admins can add an authenticator app to their login on the 2FA page; Supabase keeps it and checks the codes.
-- These let User Admin show who has it, and let one admin reset another's after a lost phone.
-- This step does not make 2FA required. Safe to re-run.
create or replace function public.list_two_factor()
returns table (email text, since timestamptz, phones int)
language sql stable security definer set search_path = ''
as $$
  select u.email::text, min(f.created_at), count(*)::int
    from auth.mfa_factors f join auth.users u on u.id = f.user_id
   where f.status = 'verified' and public.has_role('admin')
   group by u.id, u.email;
$$;

-- Used by the "accounts" Edge Function, as the admin who asked. That admin must have entered a 2FA code
-- ("aal2"), so a stolen password alone can't switch off someone else's 2FA.
create or replace function public.two_factor_reset_user(p_email text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare uid uuid;
begin
  if auth.uid() is null or not public.has_role('admin') then
    raise exception 'Only admins can reset 2FA';
  end if;
  if coalesce(auth.jwt() ->> 'aal', '') <> 'aal2' then
    raise exception 'Set up 2FA on your own login first, then you can reset someone else''s';
  end if;
  select id into uid from auth.users where lower(email) = lower(btrim(p_email));
  if uid is null then raise exception 'No user with email %', p_email; end if;
  if uid = auth.uid() then raise exception 'Change your own 2FA on the 2FA page'; end if;
  insert into public.audit_log (user_id, user_email, table_name, action, new_data)
  values (auth.uid(), auth.jwt() ->> 'email', 'logins', 'RESET 2FA', jsonb_build_object('email', lower(btrim(p_email))));
  return uid;
end $$;

revoke all on function public.list_two_factor(), public.two_factor_reset_user(text) from public, anon;
grant execute on function public.list_two_factor(), public.two_factor_reset_user(text) to authenticated;
