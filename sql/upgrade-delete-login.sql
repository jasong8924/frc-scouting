-- ---------- Delete a login for good (User Admin page) ----------
-- Called by the Edge Function as the admin who asked: checks them, records it, and returns the login's id.
-- The function then deletes the login; its roles, team, event, note and sign-up go with it. Scans, team
-- lists, picklists and the audit log stay. Safe to re-run.
create or replace function public.delete_login_user(p_email text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare uid uuid;
begin
  if auth.uid() is null or not public.has_role('admin') then
    raise exception 'Only admins can delete logins';
  end if;
  select id into uid from auth.users where lower(email) = lower(btrim(p_email));
  if uid is null then raise exception 'No user with email %', p_email; end if;
  if uid = auth.uid() then raise exception 'You can''t delete your own login'; end if;   -- so an admin is always left
  insert into public.audit_log (user_id, user_email, table_name, action, old_data)
  values (auth.uid(), auth.jwt() ->> 'email', 'logins', 'DELETE LOGIN', jsonb_build_object('user_id', uid, 'email', lower(btrim(p_email)),
    'roles', (select coalesce(jsonb_agg(role order by role), '[]') from public.user_roles where user_id = uid)));
  return uid;
end $$;

revoke all on function public.delete_login_user(text) from public, anon;
grant execute on function public.delete_login_user(text) to authenticated;
