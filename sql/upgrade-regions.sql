-- ---------- Regions ----------
-- One database, several regions. Included at the end of install.sql. Safe to re-run.
--   Events have a region (none = the world championship). Teams have a home region (teams.district).
--   A login's region is its team's. Scans, picklists and match plans have none of their own: they go by their event or team.
--   Primary Admin = the admin role: everything, everywhere. Region Admin = a row in region_admins: one region, 2FA required.
--   Region Admins are kept OUT of the admin role on purpose: every check for 'admin' still means a Primary Admin.
-- While only one region is active, the app works as it did before and doesn't need to show regions.
create table if not exists public.regions (
  code       text primary key check (code ~ '^[A-Z0-9]{2,8}$'),
  name       text not null,
  is_active  boolean not null default false,
  created_at timestamptz not null default now()
);
insert into public.regions (code, name, is_active) values ('FMA', 'FIRST Mid-Atlantic', true) on conflict (code) do nothing;

create table if not exists public.region_admins (
  user_id    uuid primary key references auth.users(id) on delete cascade,
  region     text not null references public.regions(code) on update cascade,
  granted_at timestamptz not null default now(),
  granted_by uuid default auth.uid()
);

alter table public.events add column if not exists region text;
do $$
begin
  if not exists (select 1 from public.app_meta where key = 'regions_set') then       -- first run only: later, no region means no region
    alter table public.events disable trigger user;
    update public.events set region = 'FMA' where region is null;
    alter table public.events enable trigger user;
    insert into public.app_meta values ('regions_set', 'yes');
  end if;
  insert into public.regions (code, name) select distinct district, district from public.teams where district is not null on conflict do nothing;
  if not exists (select 1 from pg_constraint where conname = 'events_region_fk') then
    alter table public.events add constraint events_region_fk foreign key (region) references public.regions(code) on update cascade;
  end if;
  if not exists (select 1 from pg_constraint where conname = 'teams_region_fk') then
    alter table public.teams add constraint teams_region_fk foreign key (district) references public.regions(code) on update cascade;
  end if;
end $$;

-- ---------- Who is in which region ----------
create or replace function public.sole_region()               -- the active region, while there is just one
returns text language sql stable security definer set search_path = ''
as $$ select min(code) from public.regions where is_active having count(*) = 1 $$;

create or replace function public.team_region(p_team int)
returns text language sql stable security definer set search_path = ''
as $$ select district from public.teams where team_number = p_team $$;

create or replace function public.login_team(p_user uuid)     -- set on User Admin, or given at sign-up
returns int language sql stable security definer set search_path = ''
as $$ select coalesce((select team_number from public.user_teams where user_id = p_user), (select team_number from public.signups where user_id = p_user)) $$;

create or replace function public.login_region(p_user uuid)
returns text language sql stable security definer set search_path = ''
as $$ select public.team_region(public.login_team(p_user)) $$;

-- The signed-in login's region. A login whose team has none counts as the only region's, while there is only one
create or replace function public.my_region()
returns text language sql stable security definer set search_path = ''
as $$ select coalesce(public.login_region(auth.uid()), public.sole_region()) $$;

-- Region Admins need 2FA, like admins
create or replace function public.needs_two_factor()
returns boolean language sql stable security definer set search_path = ''
as $$
  select coalesce(auth.jwt() ->> 'aal', '') <> 'aal2'
     and (exists (select 1 from public.user_roles ur where ur.user_id = auth.uid() and ur.role = 'admin')
          or exists (select 1 from public.region_admins a where a.user_id = auth.uid()))
     and not exists (select 1 from public.disabled_logins d where d.user_id = auth.uid());
$$;

-- The region this login is a Region Admin for (null if it isn't one, is disabled, has no 2FA code yet, or the region is off)
create or replace function public.my_admin_region()
returns text language sql stable security definer set search_path = ''
as $$
  select a.region from public.region_admins a join public.regions r on r.code = a.region and r.is_active
   where a.user_id = auth.uid() and not public.needs_two_factor()
     and not exists (select 1 from public.disabled_logins d where d.user_id = auth.uid());
$$;

-- A Region Admin also counts as viewer, scanner, strategy and scout lead, with the same limits as those. Never as admin
create or replace function public.has_role(r public.app_role)
returns boolean language sql stable security definer set search_path = ''
as $$
  select (exists (select 1 from public.user_roles ur
                 where ur.user_id = auth.uid() and (ur.role = r or ur.role = 'admin'))
          or (r <> 'admin' and public.my_admin_region() is not null))
     and not exists (select 1 from public.disabled_logins d where d.user_id = auth.uid())
     and not public.needs_two_factor();
$$;

create or replace function public.has_any_role()
returns boolean language sql stable security definer set search_path = ''
as $$
  select (exists (select 1 from public.user_roles ur where ur.user_id = auth.uid()) or public.my_admin_region() is not null)
     and not exists (select 1 from public.disabled_logins d where d.user_id = auth.uid())
     and not public.needs_two_factor();
$$;

-- Logins a Region Admin may change: its own region's, but never its own, a Primary Admin's or another Region Admin's
create or replace function public.can_manage_login(p_user uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select coalesce(p_user <> auth.uid() and public.login_region(p_user) = public.my_admin_region(), false)
     and not exists (select 1 from public.user_roles where user_id = p_user and role = 'admin')
     and not exists (select 1 from public.region_admins where user_id = p_user);
$$;

-- ---------- Existing functions, with the region rules added ----------
CREATE OR REPLACE FUNCTION public.my_event()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select event_key from public.user_events
   where user_id = auth.uid() and not public.has_role('admin') and public.my_admin_region() is null;
$function$;

CREATE OR REPLACE FUNCTION public.scan_event_lock()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare ev text := public.my_event(); reg text; e text; r text;
begin
  if ev is not null
     and ((tg_op <> 'DELETE' and new.event_key is distinct from ev)
       or (tg_op <> 'INSERT' and old.event_key is distinct from ev)) then
    raise exception 'This login can only add or change scans at %', ev using errcode = '42501';
  end if;
  -- Not tied to one event: only events in the login's own region. Ties are checked above, so a tied login can scan elsewhere
  if ev is null and auth.uid() is not null and not public.has_role('admin') then
    reg := coalesce(public.my_admin_region(), public.my_region());
    foreach e in array array[case when tg_op <> 'DELETE' then new.event_key end, case when tg_op <> 'INSERT' then old.event_key end] loop
      select region into r from public.events where event_key = e;
      if found and (r is null or r is distinct from reg) then       -- a new event isn't found: ensure_event() adds it in this region
        raise exception 'This login can''t add or change scans at %: it is outside its region', e using errcode = '42501';
      end if;
    end loop;
  end if;
  -- Moving a scan changes the stats at two events, so only an admin may (auth.uid() is null in the SQL Editor)
  if tg_op = 'UPDATE' and new.event_key is distinct from old.event_key
     and auth.uid() is not null and not public.has_role('admin') then
    raise exception 'Only an admin can move a scan to another event' using errcode = '42501';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end $function$;

CREATE OR REPLACE FUNCTION public.archive_event(p_event text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare n_match int; n_pit int; n_new int; n_old int;
begin
  if auth.uid() is not null and not public.has_role('scout_lead') then
    raise exception 'Only scout leads can archive an event';
  end if;
  if public.my_event() is not null and p_event is distinct from public.my_event() then
    raise exception 'This login can only archive %', public.my_event() using errcode = '42501';
  end if;
  if auth.uid() is not null and not public.has_role('admin') and public.my_event() is null
     and (select region from public.events where event_key = p_event) is distinct from coalesce(public.my_admin_region(), public.my_region()) then
    raise exception 'This login can only archive events in its own region' using errcode = '42501';
  end if;
  if coalesce(btrim(p_event), '') = '' then
    raise exception 'Pick an event to archive';
  end if;
  -- Safety: never swap an existing archive for nothing (e.g. after the event's scans were wiped)
  select count(*) into n_new from public.scans_raw
   where event_key = p_event and replaced_by is null and suspect is null and parsed is not null;
  select count(*) into n_old from public.scan_history where event_key = p_event;
  if n_new = 0 and n_old > 0 then
    raise exception 'No approved scans left for % in scans_raw, so its archive of % scans was kept as is', p_event, n_old;
  end if;
  if n_new = 0 then
    return 'No approved scans for ' || p_event || ' yet: nothing archived';
  end if;
  delete from public.scan_history where event_key = p_event;
  insert into public.scan_history (source_id, event_key, kind, format, team_number, match_number,
                                   scout, data, raw, station, client_ts, scanned_at)
  select id, event_key, kind, format,
         (parsed ->> 'team_number')::bigint, (parsed ->> 'match_number')::bigint,
         nullif(btrim(coalesce(parsed ->> 'scout_name', parsed ->> 'scouter', parsed ->> 'scout')), ''),
         parsed, raw, station, client_ts, scanned_at
  from public.scans_raw
  where event_key = p_event and replaced_by is null and suspect is null and parsed is not null;
  select count(*) filter (where kind = 'match'), count(*) filter (where kind = 'pit')
    into n_match, n_pit from public.scan_history where event_key = p_event;
  update public.events set archived_at = now(), archived_count = n_match + n_pit
   where event_key = p_event;
  return format('Archived %s scans for %s (%s match, %s pit)', n_match + n_pit, p_event, n_match, n_pit);
end $function$;

CREATE OR REPLACE FUNCTION public.set_event_teams(p_event text, p_teams integer[])
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare n int; bad int;
begin
  if auth.uid() is not null and not public.has_role('admin')
     and (public.my_admin_region() is null or (select region from public.events where event_key = p_event) is distinct from public.my_admin_region()) then
    raise exception 'Only admins can change an event''s team list, and Region Admins only in their region';
  end if;
  if not exists (select 1 from public.events where event_key = p_event) then
    raise exception 'No event %', p_event;
  end if;
  delete from public.event_teams where event_key = p_event and team_number <> all (coalesce(p_teams, '{}'));
  insert into public.event_teams (event_key, team_number)
  select distinct p_event, t from unnest(coalesce(p_teams, '{}')) t where t is not null
  on conflict do nothing;
  select count(*) into n from public.event_teams where event_key = p_event;
  -- only scans whose answer changes (accepted and already replaced scans are left alone)
  update public.scans_raw s set raw = s.raw
   where s.event_key = p_event and not s.accepted and s.replaced_by is null
     and public.scan_suspect(s.raw, coalesce(s.format, 'default')) is null
     and s.suspect is distinct from public.scan_team_problem(p_event, s.parsed);
  select count(*) into bad from public.scans_raw s
   where s.event_key = p_event and s.replaced_by is null and s.suspect like 'is for team %';
  return n || ' teams on the ' || p_event || ' list' ||
         case when bad > 0 then '. ' || bad || ' scan(s) are for teams not on it: see Fix a Scan' else '' end;
end $function$;

-- A Region Admin gives only these four roles
CREATE OR REPLACE FUNCTION public.grant_role(p_email text, p_role app_role)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid;
begin
  if auth.uid() is not null and not public.has_role('admin') and (public.my_admin_region() is null or p_role not in ('viewer', 'scanner', 'strategy', 'scout_lead')) then
    raise exception 'Only admins can grant roles' using errcode = '42501';
  end if;
  select id into uid from auth.users where lower(email) = lower(btrim(p_email));
  if uid is null then
    raise exception 'No user with email %. Create them first under Authentication > Users.', p_email;
  end if;
  if auth.uid() is not null and not public.has_role('admin') and not public.can_manage_login(uid) then
    raise exception 'Only admins can grant roles' using errcode = '42501';
  end if;
  insert into public.user_roles (user_id, role) values (uid, p_role) on conflict do nothing;
  return p_email || ' now has role ' || p_role;
end $function$;

CREATE OR REPLACE FUNCTION public.set_user_event(p_email text, p_event text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid; ev text := nullif(btrim(p_event), '');
begin
  if auth.uid() is not null and not public.has_role('admin') and public.my_admin_region() is null then
    raise exception 'Only admins can set a login''s event' using errcode = '42501';
  end if;
  select id into uid from auth.users where lower(email) = lower(btrim(p_email));
  if uid is null then raise exception 'No user with email %', p_email; end if;
  if auth.uid() is not null and not public.has_role('admin') and not public.can_manage_login(uid) then
    raise exception 'Only admins can set a login''s event' using errcode = '42501';
  end if;
  if auth.uid() is not null and not public.has_role('admin') and exists (select 1 from public.user_events u join public.events e on e.event_key = u.event_key where u.user_id = uid and e.region is distinct from public.my_admin_region()) then
    raise exception 'Only a Primary Admin can change a login tied to an event in another region' using errcode = '42501';
  end if;
  if auth.uid() is not null and not public.has_role('admin') and ev is not null and (select region from public.events where event_key = ev) is distinct from public.my_admin_region() then
    raise exception 'Only a Primary Admin can tie a login to an event outside its region' using errcode = '42501';
  end if;
  if ev is null then
    delete from public.user_events where user_id = uid;
    return p_email || ' now picks its event on the Scan Station';
  end if;
  if not exists (select 1 from public.events where event_key = ev) then
    raise exception 'No event %', ev;
  end if;
  insert into public.user_events (user_id, event_key) values (uid, ev)
  on conflict (user_id) do update set event_key = excluded.event_key, set_at = now(), set_by = auth.uid();
  return p_email || ' now scans only at ' || ev;
end $function$;

CREATE OR REPLACE FUNCTION public.set_user_team(p_email text, p_team integer DEFAULT NULL::integer)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid; n int;
begin
  if auth.uid() is not null and not public.has_role('admin') and public.my_admin_region() is null then
    raise exception 'Only admins can set a login''s team' using errcode = '42501';
  end if;
  if p_team is not null and p_team not between 1 and 99999 then raise exception 'That isn''t a team number'; end if;
  select id into uid from auth.users where lower(email) = lower(btrim(p_email));
  if uid is null then raise exception 'No user with email %', p_email; end if;
  if auth.uid() is not null and not public.has_role('admin') and not public.can_manage_login(uid) then
    raise exception 'Only admins can set a login''s team' using errcode = '42501';
  end if;
  if auth.uid() is not null and not public.has_role('admin') and public.team_region(p_team) is distinct from public.my_admin_region() then
    raise exception 'That team isn''t in your region' using errcode = '42501';
  end if;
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
end $function$;

CREATE OR REPLACE FUNCTION public.revoke_role(p_email text, p_role app_role)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid;
begin
  if auth.uid() is not null and not public.has_role('admin') and public.my_admin_region() is null then
    raise exception 'Only admins can remove roles' using errcode = '42501';
  end if;
  select id into uid from auth.users where lower(email) = lower(btrim(p_email));
  if auth.uid() is not null and not public.has_role('admin') and not public.can_manage_login(uid) then
    raise exception 'Only admins can remove roles' using errcode = '42501';
  end if;
  if p_role = 'admin'
     and exists (select 1 from public.user_roles where user_id = uid and role = 'admin')
     and not exists (select 1 from public.user_roles ur where ur.role = 'admin' and ur.user_id <> uid
                      and not exists (select 1 from public.disabled_logins d where d.user_id = ur.user_id)) then
    raise exception 'Can''t remove the last admin. Make someone else an admin first.';
  end if;
  delete from public.user_roles where user_id = uid and role = p_role;
  return p_email || ' no longer has role ' || p_role;
end $function$;

CREATE OR REPLACE FUNCTION public.set_login_disabled(p_email text, p_disabled boolean)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid;
begin
  if auth.uid() is null or not (public.has_role('admin') or public.my_admin_region() is not null) then
    raise exception 'Only admins can disable or enable logins';
  end if;
  select id into uid from auth.users where lower(email) = lower(btrim(p_email));
  if uid is null then raise exception 'No user with email %', p_email; end if;
  if uid = auth.uid() then raise exception 'You can''t disable your own login'; end if;
  if auth.uid() is not null and not public.has_role('admin') and not public.can_manage_login(uid) then
    raise exception 'Only admins can disable or enable logins' using errcode = '42501';
  end if;
  if p_disabled is false and not public.has_role('admin')     -- what a Primary Admin disabled stays disabled
     and exists (select 1 from public.disabled_logins d where d.user_id = uid and not exists (select 1 from public.region_admins a where a.user_id = d.disabled_by and a.region = public.my_admin_region())) then
    raise exception 'A Primary Admin disabled this login, so only a Primary Admin can enable it' using errcode = '42501';
  end if;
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
end $function$;

CREATE OR REPLACE FUNCTION public.decline_signup(p_user uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if auth.uid() is null or not (public.has_role('admin') or public.can_manage_login(p_user)) then
    raise exception 'Only admins can decline sign-ups';
  end if;
  if exists (select 1 from public.user_roles where user_id = p_user) then
    raise exception 'That login already has a role, so it was not removed';
  end if;
  update public.signups set status = 'declined', decided_at = now(), decided_by = auth.uid()
   where user_id = p_user and status in ('pending', 'declined');
  if not found then raise exception 'That sign-up is no longer waiting'; end if;
end $function$;

-- A Region Admin can set a new password for its own region's logins (not its own, another Region Admin's or a Primary Admin's)
create or replace function public.password_reset_user(p_email text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare uid uuid;
begin
  if auth.uid() is null or not (public.has_role('admin') or public.my_admin_region() is not null) then
    raise exception 'Only admins can set passwords' using errcode = '42501';
  end if;
  select id into uid from auth.users where lower(email) = lower(btrim(p_email));
  if uid is null then raise exception 'No user with email %', p_email; end if;
  if not public.has_role('admin') and not public.can_manage_login(uid) then
    raise exception 'Only admins can set this login''s password' using errcode = '42501';
  end if;
  insert into public.audit_log (user_id, user_email, table_name, action, new_data)
  values (auth.uid(), auth.jwt() ->> 'email', 'logins', 'SET PASSWORD', jsonb_build_object('email', p_email));
  return uid;
end $$;

-- p_team is new: it sets the login's team in the same step. Calls without it work as before
drop function if exists public.approve_login(uuid, public.app_role, text, text);
CREATE OR REPLACE FUNCTION public.approve_login(p_user uuid, p_role app_role, p_event text DEFAULT NULL::text, p_name text DEFAULT NULL::text, p_team integer DEFAULT NULL::integer)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare em text; st text; nm text := nullif(left(btrim(p_name), 80), '');
begin
  if auth.uid() is null or not (public.has_role('admin') or public.my_admin_region() is not null) then
    raise exception 'Only admins can approve logins';
  end if;
  select email into em from auth.users where id = p_user;
  if em is null then raise exception 'That login no longer exists'; end if;
  select status into st from public.signups where user_id = p_user for update;
  if st = 'declined' then raise exception 'That sign-up was already declined'; end if;
  if not public.has_role('admin') then
    if public.login_team(p_user) is null then               -- a login made a moment ago: nothing in it that could belong to someone else
      if p_team is null or public.team_region(p_team) is distinct from public.my_admin_region() then
        raise exception 'Choose a team in your region for this login' using errcode = '42501';
      end if;
      if exists (select 1 from public.user_roles where user_id = p_user) or exists (select 1 from public.region_admins where user_id = p_user)
         or exists (select 1 from public.disabled_logins where user_id = p_user) or exists (select 1 from public.user_events where user_id = p_user) then
        raise exception 'Only a Primary Admin can change this login' using errcode = '42501';
      end if;
    elsif not public.can_manage_login(p_user) or p_team is not null and public.team_region(p_team) is distinct from public.my_admin_region() then
      raise exception 'This login''s team isn''t in your region' using errcode = '42501';
    end if;
  end if;
  if p_team is not null then
    if p_team not between 1 and 99999 then raise exception 'That isn''t a team number'; end if;
    insert into public.user_teams (user_id, team_number) values (p_user, p_team)
    on conflict (user_id) do update set team_number = excluded.team_number, set_at = now(), set_by = auth.uid();
  end if;
  perform public.grant_role(em, p_role);
  if nullif(btrim(p_event), '') is not null then perform public.set_user_event(em, p_event); end if;
  if nm is not null then
    insert into public.profiles (user_id, display_name) values (p_user, nm)
    on conflict (user_id) do update set display_name = excluded.display_name;
  end if;
  update public.signups set status = 'approved', decided_at = now(), decided_by = auth.uid()
   where user_id = p_user and status = 'pending';
  return em || ' can now sign in as ' || p_role;
end $function$;

-- Two more columns: the login's region, and the region it is a Region Admin for. A Region Admin sees only its own region's logins
drop function if exists public.list_users();
CREATE OR REPLACE FUNCTION public.list_users()
 RETURNS TABLE(email text, display_name text, roles app_role[], created_at timestamp with time zone, last_sign_in_at timestamp with time zone, event_key text, team_number integer, disabled_at timestamp with time zone, disabled_by text, region text, admin_region text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select u.email::text, p.display_name,
         coalesce((select array_agg(r.role order by r.role) from public.user_roles r where r.user_id = u.id), '{}'),
         u.created_at, u.last_sign_in_at, e.event_key,
         coalesce(ut.team_number, s.team_number, (select t.team_number from public.team_settings t where t.id = 1
           and exists (select 1 from public.user_roles a where a.user_id = u.id and a.role = 'admin'))),
         d.disabled_at, (select b.email::text from auth.users b where b.id = d.disabled_by),
         public.login_region(u.id), (select a.region from public.region_admins a where a.user_id = u.id)
    from auth.users u
    left join public.profiles p on p.user_id = u.id
    left join public.user_events e on e.user_id = u.id
    left join public.user_teams ut on ut.user_id = u.id
    left join public.signups s on s.user_id = u.id
    left join public.disabled_logins d on d.user_id = u.id
   where auth.uid() is null or public.has_role('admin')
      or (public.my_admin_region() is not null and public.login_region(u.id) = public.my_admin_region())
   order by u.email;
$function$;

-- Teams page tools. General team notes belong to the database's own team, so a Region Admin neither sees nor changes them
CREATE OR REPLACE FUNCTION public.admin_teams()
 RETURNS TABLE(team_number integer, nickname text, school text, city text, state text, note text, scans bigint, events text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if auth.uid() is not null and not public.has_role('admin') and public.my_admin_region() is null then
    raise exception 'Only admins can edit teams';
  end if;
  return query
  with s as (
    select x.team_number::int as n, x.event_key as ev, count(*) as c from public.scans x
     where x.replaced_by is null and x.team_number between 1 and 99999 group by 1, 2
  ), used as (
    select n, ev, c from s
    union all select e.team_number, e.event_key, 0 from public.event_teams e
  ), seen as (
    select u.n, sum(u.c)::bigint as c, string_agg(distinct u.ev, ', ' order by u.ev) as evs from used u group by u.n
  )
  select coalesce(t.team_number, seen.n), t.nickname, t.school, t.city, t.state, case when auth.uid() is null or public.has_role('admin') then tn.note end, coalesce(seen.c, 0), seen.evs
    from public.teams t
    full join seen on seen.n = t.team_number
    left join public.team_notes tn on tn.team_number = coalesce(t.team_number, seen.n) and tn.event_key is null
   where auth.uid() is null or public.has_role('admin') or t.district = public.my_admin_region()
   order by 1;
end $function$;

CREATE OR REPLACE FUNCTION public.save_team(p_team integer, p_name text, p_school text, p_city text, p_state text, p_note text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare nt text := nullif(btrim(p_note), '');
begin
  if auth.uid() is not null and not public.has_role('admin')
     and (public.my_admin_region() is null or exists (select 1 from public.teams t where t.team_number = p_team and t.district is distinct from public.my_admin_region())) then
    raise exception 'Only admins can edit teams, and Region Admins only in their region';
  end if;
  if p_team is null or p_team not between 1 and 99999 then raise exception 'That isn''t a team number'; end if;
  if coalesce(btrim(p_name), '') = '' then raise exception 'Enter a team name'; end if;
  if length(p_name) > 120 or length(p_school) > 300 or length(p_note) > 5000 then raise exception 'That text is too long'; end if;
  if auth.uid() is not null and not public.has_role('admin') and not exists (select 1 from public.teams where team_number = p_team)
     and (exists (select 1 from public.user_teams where team_number = p_team) or exists (select 1 from public.signups where team_number = p_team)) then
    raise exception 'A login already uses that new team number, so a Primary Admin has to add the team' using errcode = '42501';   -- or adding it would hand over that login
  end if;
  insert into public.teams as t (team_number, nickname, school, city, state)
  values (p_team, btrim(p_name), nullif(btrim(p_school), ''), nullif(btrim(p_city), ''), nullif(btrim(p_state), ''))
  on conflict (team_number) do update
     set nickname = excluded.nickname, school = excluded.school, city = excluded.city, state = excluded.state,
         updated_at = now(), updated_by = auth.uid()
   where (t.nickname, t.school, t.city, t.state) is distinct from (excluded.nickname, excluded.school, excluded.city, excluded.state);
  if auth.uid() is not null and not public.has_role('admin') then return; end if;
  if nt is null then
    delete from public.team_notes where team_number = p_team and event_key is null;
  else
    insert into public.team_notes as n (event_key, team_number, note) values (null, p_team, nt)
    on conflict (team_number) where event_key is null do update set note = excluded.note
     where n.note is distinct from excluded.note;
  end if;
end $function$;

-- ---------- New events and teams get a region ----------
create or replace function public.region_default()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare reg text := case when auth.uid() is null or public.has_role('admin') then public.sole_region()
                         else coalesce(public.my_admin_region(), public.my_region()) end;
begin
  if tg_table_name = 'events' then new.region := coalesce(new.region, reg);
  else new.district := coalesce(new.district, reg); end if;
  return new;
end $$;
drop trigger if exists region_default on public.events;
create trigger region_default before insert on public.events for each row execute function public.region_default();
drop trigger if exists region_default on public.teams;
create trigger region_default before insert on public.teams for each row execute function public.region_default();

-- A Region Admin adds and edits its own region's events, but can't move, rename, delete or activate one
create or replace function public.event_region_guard()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is null or public.has_role('admin') then return new; end if;
  if tg_op = 'INSERT' and new.is_active
     or tg_op = 'UPDATE' and (new.event_key, new.region, new.is_active) is distinct from (old.event_key, old.region, old.is_active) then
    raise exception 'Only a Primary Admin can change an event''s key or region, or make it the current event' using errcode = '42501';
  end if;
  return new;
end $$;
drop trigger if exists event_region_guard on public.events;
create trigger event_region_guard before insert or update on public.events for each row execute function public.event_region_guard();
drop policy if exists "region add" on public.events;
create policy "region add" on public.events for insert to authenticated with check (region = (select public.my_admin_region()));
drop policy if exists "region edit" on public.events;
create policy "region edit" on public.events for update to authenticated
  using (region = (select public.my_admin_region())) with check (region = (select public.my_admin_region()));

-- Region Admins see the sign-ups from their region's teams. One from a team with no region is for the Primary Admins
drop policy if exists "region" on public.signups;
create policy "region" on public.signups for select to authenticated
  using ((select public.my_admin_region()) is not null and public.team_region(team_number) = (select public.my_admin_region()));

-- ---------- Primary Admin tools ----------
create or replace function public.save_region(p_code text, p_name text, p_active boolean)
returns text language plpgsql security definer set search_path = ''
as $$
declare c text := upper(btrim(p_code)); n int;
begin
  if auth.uid() is not null and not public.has_role('admin') then raise exception 'Only Primary Admins can change regions' using errcode = '42501'; end if;
  insert into public.regions (code, name, is_active) values (c, btrim(p_name), coalesce(p_active, false))
  on conflict (code) do update set name = excluded.name, is_active = excluded.is_active;
  if not exists (select 1 from public.regions where is_active) then raise exception 'At least one region has to stay on'; end if;
  select count(distinct r.user_id) into n from public.user_roles r
   where r.role in ('scanner', 'scout_lead') and public.login_region(r.user_id) is null
     and not exists (select 1 from public.user_roles a where a.user_id = r.user_id and a.role = 'admin')
     and not exists (select 1 from public.user_events e where e.user_id = r.user_id);
  return c || ' saved' || case when public.sole_region() is null and n > 0 then '. ' || n || ' scanning login(s) have no region, so they can''t scan until their team has one' else '' end;
end $$;

-- No region = the world championship: only logins tied to it, and Primary Admins, can scan there
create or replace function public.set_event_region(p_event text, p_region text)
returns text language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is not null and not public.has_role('admin') then raise exception 'Only Primary Admins can change an event''s region' using errcode = '42501'; end if;
  update public.events set region = nullif(btrim(p_region), '') where event_key = p_event;
  if not found then raise exception 'No event %', p_event; end if;
  return p_event || ' is now ' || coalesce('in ' || nullif(btrim(p_region), ''), 'in no region');
end $$;

create or replace function public.set_team_region(p_team int, p_region text)
returns text language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is not null and not public.has_role('admin') then raise exception 'Only Primary Admins can change a team''s region' using errcode = '42501'; end if;
  update public.teams set district = nullif(btrim(p_region), ''), updated_at = now(), updated_by = auth.uid() where team_number = p_team;
  if not found then raise exception 'No team %', p_team; end if;
  return 'Team ' || p_team || ' is now ' || coalesce('in ' || nullif(btrim(p_region), ''), 'in no region');
end $$;

-- No region = no longer a Region Admin
create or replace function public.set_region_admin(p_email text, p_region text)
returns text language plpgsql security definer set search_path = ''
as $$
declare uid uuid; reg text := nullif(btrim(p_region), '');
begin
  if auth.uid() is not null and not public.has_role('admin') then raise exception 'Only Primary Admins can choose Region Admins' using errcode = '42501'; end if;
  select id into uid from auth.users where lower(email) = lower(btrim(p_email));
  if uid is null then raise exception 'No user with email %', p_email; end if;
  if reg is null then
    delete from public.region_admins where user_id = uid;
    return p_email || ' is not a Region Admin';
  end if;
  insert into public.region_admins (user_id, region) values (uid, reg)
  on conflict (user_id) do update set region = excluded.region, granted_at = now(), granted_by = auth.uid();
  return p_email || ' is now the Region Admin for ' || reg;
end $$;

-- ---------- Rights and the audit log ----------
alter table public.regions enable row level security;
alter table public.region_admins enable row level security;
drop policy if exists "read" on public.regions;
create policy "read" on public.regions for select to authenticated using (public.has_any_role());
drop policy if exists "own" on public.region_admins;
create policy "own" on public.region_admins for select to authenticated using (user_id = auth.uid() or public.has_role('admin'));
-- no insert/update/delete policies: only the functions above write here
revoke all on public.regions, public.region_admins from anon, authenticated;
grant select on public.regions, public.region_admins to authenticated;
do $$
declare t text;
begin
  foreach t in array array['regions', 'region_admins'] loop
    execute format('drop trigger if exists audit on public.%I', t);
    execute format('create trigger audit after insert or update or delete on public.%I for each row execute function public.audit()', t);
  end loop;
end $$;
-- Used only inside other functions
revoke all on function public.sole_region(), public.login_team(uuid), public.login_region(uuid), public.can_manage_login(uuid),
  public.region_default(), public.event_region_guard() from public, anon, authenticated;
revoke all on function public.team_region(int), public.my_region(), public.my_admin_region(), public.save_region(text, text, boolean),
  public.set_event_region(text, text), public.set_team_region(int, text), public.set_region_admin(text, text),
  public.approve_login(uuid, public.app_role, text, text, int), public.list_users() from public, anon;
grant execute on function public.team_region(int), public.my_region(), public.my_admin_region(), public.save_region(text, text, boolean),
  public.set_event_region(text, text), public.set_team_region(int, text), public.set_region_admin(text, text),
  public.approve_login(uuid, public.app_role, text, text, int), public.list_users() to authenticated;
