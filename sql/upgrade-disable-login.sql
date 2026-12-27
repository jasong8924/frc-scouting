-- ---------- Disable a login (User Admin page) ----------
-- A disabled login keeps its settings and scans but can't sign in or see or change any team data, and its
-- email can't be used to sign up again. An admin can enable it later. Two locks: has_role() below stops all
-- data access at once, even where it is already signed in, and the "accounts" Edge Function also blocks its
-- sign-in. Safe to re-run.
create table if not exists public.disabled_logins (
  user_id     uuid primary key references auth.users(id) on delete cascade,
  disabled_at timestamptz not null default now(),
  disabled_by uuid default auth.uid()
);
alter table public.disabled_logins enable row level security;
-- no policies: only the functions below read or write it
revoke all on public.disabled_logins from anon, authenticated;
drop trigger if exists audit on public.disabled_logins;
create trigger audit after insert or update or delete on public.disabled_logins
  for each row execute function public.audit();

create or replace function public.has_role(r public.app_role)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.user_roles ur
                 where ur.user_id = auth.uid() and (ur.role = r or ur.role = 'admin'))
     and not exists (select 1 from public.disabled_logins d where d.user_id = auth.uid());
$$;

create or replace function public.has_any_role()
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.user_roles ur where ur.user_id = auth.uid())
     and not exists (select 1 from public.disabled_logins d where d.user_id = auth.uid());
$$;

-- A disabled login reads as having no roles, so the app hides its tabs too
drop policy if exists "own" on public.user_roles;
create policy "own" on public.user_roles for select to authenticated
  using ((user_id = auth.uid() and public.has_any_role()) or public.has_role('admin'));

-- Disable or enable a login. Called by the Edge Function as the admin who asked; returns the login's id.
create or replace function public.set_login_disabled(p_email text, p_disabled boolean)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare uid uuid;
begin
  if auth.uid() is null or not public.has_role('admin') then
    raise exception 'Only admins can disable or enable logins';
  end if;
  select id into uid from auth.users where lower(email) = lower(btrim(p_email));
  if uid is null then raise exception 'No user with email %', p_email; end if;
  if uid = auth.uid() then raise exception 'You can''t disable your own login'; end if;
  if p_disabled is null then raise exception 'Say whether to disable or enable it'; end if;
  if p_disabled then
    insert into public.disabled_logins (user_id) values (uid) on conflict do nothing;
    update public.signups set status = 'declined', decided_at = now(), decided_by = auth.uid()
     where user_id = uid and status = 'pending';                       -- no longer waiting for an answer
  else
    delete from public.disabled_logins where user_id = uid;
    if found then
      update public.signups set status = 'pending', decided_at = null, decided_by = null
       where user_id = uid and status = 'declined';                    -- back to waiting
    end if;
  end if;
  return uid;
end $$;

-- The last admin can't be removed; disabled admins don't count
create or replace function public.revoke_role(p_email text, p_role public.app_role)
returns text language plpgsql security definer set search_path = ''
as $$
declare uid uuid;
begin
  if auth.uid() is not null and not public.has_role('admin') then
    raise exception 'Only admins can remove roles';
  end if;
  select id into uid from auth.users where lower(email) = lower(btrim(p_email));
  if p_role = 'admin'
     and exists (select 1 from public.user_roles where user_id = uid and role = 'admin')
     and not exists (select 1 from public.user_roles ur where ur.role = 'admin' and ur.user_id <> uid
                      and not exists (select 1 from public.disabled_logins d where d.user_id = ur.user_id)) then
    raise exception 'Can''t remove the last admin. Make someone else an admin first.';
  end if;
  delete from public.user_roles where user_id = uid and role = p_role;
  return p_email || ' no longer has role ' || p_role;
end $$;

drop function if exists public.list_users();
create function public.list_users()
returns table (email text, display_name text, roles public.app_role[], created_at timestamptz, last_sign_in_at timestamptz,
               event_key text, team_number int, disabled_at timestamptz, disabled_by text)
language sql stable security definer set search_path = ''
as $$
  select u.email::text, p.display_name,
         coalesce((select array_agg(r.role order by r.role) from public.user_roles r where r.user_id = u.id), '{}'),
         u.created_at, u.last_sign_in_at, e.event_key,
         coalesce(ut.team_number, s.team_number, (select t.team_number from public.team_settings t where t.id = 1)),
         d.disabled_at, (select b.email::text from auth.users b where b.id = d.disabled_by)
    from auth.users u
    left join public.profiles p on p.user_id = u.id
    left join public.user_events e on e.user_id = u.id
    left join public.user_teams ut on ut.user_id = u.id
    left join public.signups s on s.user_id = u.id
    left join public.disabled_logins d on d.user_id = u.id
   where auth.uid() is null or public.has_role('admin')
   order by u.email;
$$;

revoke all on function public.set_login_disabled(text, boolean), public.list_users(), public.revoke_role(text, public.app_role),
  public.has_role(public.app_role), public.has_any_role() from public, anon;
grant execute on function public.set_login_disabled(text, boolean), public.list_users(), public.revoke_role(text, public.app_role),
  public.has_role(public.app_role), public.has_any_role() to authenticated;
