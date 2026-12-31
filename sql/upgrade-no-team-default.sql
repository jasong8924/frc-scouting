-- A login with no team number belongs to no team: it sees no picklist, lists or team notes until an admin gives it one.
-- (Before, it counted as the database's own team.) Admins without a number still count as the database's own team.
-- Logins that had no number when this first runs keep what they had: they are written down as the database's own team.
-- Later runs leave them alone. Safe to re-run.
do $$
begin
  if not exists (select 1 from public.app_meta where key = 'team_must_be_set') then
    insert into public.user_teams (user_id, team_number)
    select u.id, t.team_number from auth.users u, public.team_settings t
     where t.id = 1 and t.team_number is not null
       and exists (select 1 from public.user_roles r where r.user_id = u.id)
       and not exists (select 1 from public.signups s where s.user_id = u.id)
    on conflict (user_id) do nothing;
    insert into public.app_meta values ('team_must_be_set', 'yes');
  end if;
end $$;

create or replace function public.my_team()
returns int language sql stable security definer set search_path = ''
as $$
  select coalesce((select team_number from public.user_teams where user_id = auth.uid()),
                  (select team_number from public.signups where user_id = auth.uid()),
                  (select team_number from public.team_settings where id = 1 and public.has_role('admin')));
$$;

-- Null for a login with no team: it matches no picklist and can't start one. (0 only while the database has no team set up.)
create or replace function public.pick_team()
returns int language sql stable security definer set search_path = ''
as $$
  select coalesce(public.my_team(),
                  case when (select team_number from public.team_settings where id = 1) is null then 0 end);
$$;

create or replace function public.set_user_team(p_email text, p_team int default null)
returns text language plpgsql security definer set search_path = ''
as $$
declare uid uuid; n int;
begin
  if auth.uid() is not null and not public.has_role('admin') then
    raise exception 'Only admins can set a login''s team';
  end if;
  if p_team is not null and p_team not between 1 and 99999 then raise exception 'That isn''t a team number'; end if;
  select id into uid from auth.users where lower(email) = lower(btrim(p_email));
  if uid is null then raise exception 'No user with email %', p_email; end if;
  if p_team is null then
    delete from public.user_teams where user_id = uid;
  else
    insert into public.user_teams (user_id, team_number) values (uid, p_team)
    on conflict (user_id) do update set team_number = excluded.team_number, set_at = now(), set_by = auth.uid();
  end if;
  select coalesce(p_team, (select s.team_number from public.signups s where s.user_id = uid),
                  (select t.team_number from public.team_settings t where t.id = 1
                    and exists (select 1 from public.user_roles a where a.user_id = uid and a.role = 'admin'))) into n;
  return p_email || case when n is null then ' has no team now, so it can''t see any picklist' else ' now belongs to team ' || n end;
end $$;

create or replace function public.list_users()
returns table (email text, display_name text, roles public.app_role[], created_at timestamptz, last_sign_in_at timestamptz,
               event_key text, team_number int, disabled_at timestamptz, disabled_by text)
language sql stable security definer set search_path = ''
as $$
  select u.email::text, p.display_name,
         coalesce((select array_agg(r.role order by r.role) from public.user_roles r where r.user_id = u.id), '{}'),
         u.created_at, u.last_sign_in_at, e.event_key,
         coalesce(ut.team_number, s.team_number, (select t.team_number from public.team_settings t where t.id = 1
           and exists (select 1 from public.user_roles a where a.user_id = u.id and a.role = 'admin'))),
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
