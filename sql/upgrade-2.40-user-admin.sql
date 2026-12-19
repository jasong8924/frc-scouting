-- Upgrade for an existing database (rev 2.40): User Admin page.
-- Adds list_users() (every login and its roles, admins only) and stops revoke_role from
-- removing the last admin. Safe to re-run.
-- Every login with its roles, for the User Admin page (admins only)
create or replace function public.list_users()
returns table (email text, display_name text, roles public.app_role[], created_at timestamptz, last_sign_in_at timestamptz)
language sql stable security definer set search_path = ''
as $$
  select u.email::text, p.display_name,
         coalesce(array_agg(r.role order by r.role) filter (where r.role is not null), '{}'),
         u.created_at, u.last_sign_in_at
    from auth.users u
    left join public.user_roles r on r.user_id = u.id
    left join public.profiles p on p.user_id = u.id
   where auth.uid() is null or public.has_role('admin')
   group by u.id, u.email, p.display_name, u.created_at, u.last_sign_in_at
   order by u.email;
$$;

-- Removing a role; refuses to remove the last admin so nobody gets locked out
create or replace function public.revoke_role(p_email text, p_role public.app_role)
returns text language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is not null and not public.has_role('admin') then
    raise exception 'Only admins can remove roles';
  end if;
  if p_role = 'admin'
     and exists (select 1 from public.user_roles ur join auth.users u on u.id = ur.user_id
                  where lower(u.email) = lower(btrim(p_email)) and ur.role = 'admin')
     and (select count(*) from public.user_roles where role = 'admin') <= 1 then
    raise exception 'Can''t remove the last admin. Make someone else an admin first.';
  end if;
  delete from public.user_roles ur using auth.users u
  where ur.user_id = u.id and lower(u.email) = lower(btrim(p_email)) and ur.role = p_role;
  return p_email || ' no longer has role ' || p_role;
end $$;

revoke all on function public.list_users() from public, anon;
grant execute on function public.list_users() to authenticated;
