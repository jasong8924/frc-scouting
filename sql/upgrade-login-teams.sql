-- ---------- Which team each login belongs to ("us" on the pages follows the login) ----------
-- The team is, in order: the one an admin set on the User Admin page, the one given at sign-up, or
-- the database's own team. It decides what is marked "us" and whose picklist the login sees (upgrade-team-picks.sql). Safe to re-run.
create table if not exists public.user_teams (
  user_id     uuid primary key references auth.users(id) on delete cascade,
  team_number int  not null check (team_number between 1 and 99999),
  set_at      timestamptz not null default now(),
  set_by      uuid default auth.uid()
);
alter table public.user_teams enable row level security;
drop policy if exists "own" on public.user_teams;
create policy "own" on public.user_teams for select to authenticated
  using (user_id = auth.uid() or public.has_role('admin'));
-- no insert/update/delete policies: only set_user_team() writes here
revoke all on public.user_teams from anon, authenticated;
grant select on public.user_teams to authenticated;
drop trigger if exists audit on public.user_teams;
create trigger audit after insert or update or delete on public.user_teams
  for each row execute function public.audit();

create or replace function public.my_team()
returns int language sql stable security definer set search_path = ''
as $$
  select coalesce((select team_number from public.user_teams where user_id = auth.uid()),
                  (select team_number from public.signups where user_id = auth.uid()),
                  (select team_number from public.team_settings where id = 1 and public.has_any_role()));
$$;

-- No number = back to the sign-up's team, or the database's own team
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
                  (select t.team_number from public.team_settings t where t.id = 1)) into n;
  return p_email || ' now belongs to team ' || coalesce(n::text, '(none)');
end $$;

-- User Admin page: the list of logins now includes each one's team
drop function if exists public.list_users();
create function public.list_users()
returns table (email text, display_name text, roles public.app_role[], created_at timestamptz,
               last_sign_in_at timestamptz, event_key text, team_number int)
language sql stable security definer set search_path = ''
as $$
  select u.email::text, p.display_name,
         coalesce((select array_agg(r.role order by r.role) from public.user_roles r where r.user_id = u.id), '{}'),
         u.created_at, u.last_sign_in_at, e.event_key,
         coalesce(ut.team_number, s.team_number, (select t.team_number from public.team_settings t where t.id = 1))
    from auth.users u
    left join public.profiles p on p.user_id = u.id
    left join public.user_events e on e.user_id = u.id
    left join public.user_teams ut on ut.user_id = u.id
    left join public.signups s on s.user_id = u.id
   where auth.uid() is null or public.has_role('admin')
   order by u.email;
$$;

revoke all on function public.my_team(), public.set_user_team(text, int), public.list_users() from public, anon;
grant execute on function public.my_team(), public.set_user_team(text, int), public.list_users() to authenticated;
