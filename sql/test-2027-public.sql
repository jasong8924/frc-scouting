-- Public 2027 stats: what anyone can see WITHOUT a login. Run after test-2027-stats.sql, and again after any change to it. Safe to re-run. Optional: without it, every page needs a login.
-- These views are the whole public surface. They run as their owner on purpose, so they can show a few chosen columns while the
-- tables stay closed to the public (Supabase's advisor lists them as "security definer views": that is expected here).
-- NEVER add: scout names, notes or comments, stations, raw scans, picklists, match plans, team notes, or anything about logins.
-- To turn it off:  revoke select on public.public27_matches, public.public27_team_summary, public.public27_team_summary_all, public.public27_pit,
--   public.public27_scans, public.public27_team_events, public.public_events, public.public_event_teams, public.public_teams from anon;
--   and set publicStats to false in app/config.js.

-- They are built from the definitions of the login-only views, so both always count the same way. (A view that reads those views
-- would still check the public's own rights on the tables, so it has to carry the definition itself.)
do $$
declare d text;
begin
  drop view if exists public.public27_team_summary, public.public27_team_summary_all, public.public27_matches, public.public27_pit;
  -- One row per counted scan, numbers and yes/no only
  d := rtrim(pg_get_viewdef('public.watchdawg27_matches'::regclass), '; ');
  execute 'create view public.public27_matches with (security_barrier = true) as
    select event_key, team_number, match_number, case when alliance in (''red'', ''blue'') then alliance end as alliance, robot_position,
           game_1, game_2, game_3, game_4, game_5, game_6, game_7, game_8,
           played_defense, was_defended, penalized, dead_bot, dead_seconds, time_dead_pct, scanned_at
      from (' || d || ') m';
  -- Pit facts about the robot, without the extra notes. Typed answers are cut short, so they can''t hold a comment
  d := rtrim(pg_get_viewdef('public.watchdawg27_pit'::regclass), '; ');
  execute 'create view public.public27_pit with (security_barrier = true) as
    select event_key, team_number, left(robot_name, 30) as robot_name, weight_lbs, capacity, left(motor_type, 30) as motor_type, left(drive_type, 30) as drive_type,
           frame_length_in, frame_width_in, left(climb_locations, 30) as climb_locations, left(movement, 30) as movement, left(intake_method, 30) as intake_method,
           left(aim_location, 30) as aim_location, left(auto_start, 30) as auto_start, scanned_at
      from (' || d || ') p';
  -- Team stats, worked out from the public matches
  foreach d in array array['team_summary', 'team_summary_all'] loop
    execute 'create view public.public27_' || d || ' with (security_barrier = true) as ' ||
      regexp_replace(pg_get_viewdef(('public.watchdawg27_' || d)::regclass), '(public\.)?watchdawg27_matches', 'public.public27_matches', 'g');
  end loop;
end $$;
-- Which teams have scans (Team Overview's list). Only whether a scan was replaced or flagged, never why: the reason can quote the scan
create or replace view public.public27_scans with (security_barrier = true) as
select event_key, kind, case when parsed ->> 'team_number' ~ '^\d{1,5}$' then (parsed ->> 'team_number')::int end as team_number,
       case when replaced_by is not null then 1 end as replaced_by, case when suspect is not null then 'yes' end as suspect
  from public.scans27_raw;
-- Teams page: each team's events and the matches scouted there. Only numbers on an event's team list or with a name on file
create or replace view public.public27_team_events with (security_barrier = true) as
with scans as (
  select event_key as ev, kind, parsed ->> 'team_number' as t, parsed ->> 'match_number' as m
    from public.scans27_raw where replaced_by is null and suspect is null and event_key is not null
), rows as (
  select t::int as n, ev, false as listed, case when kind = 'match' and m ~ '^\d{1,4}$' then m::int end as m, kind = 'pit' as pit
    from scans where t ~ '^\d{1,5}$'
  union all
  select team_number, event_key, true, null, false from public.event_teams
)
select n as team_number, ev as event_key, bool_or(listed) as listed,
       coalesce(array_agg(distinct m order by m) filter (where m is not null), '{}') as matches, bool_or(pit) as pit
  from rows where n > 0 and (exists (select 1 from public.teams t where t.team_number = n) or exists (select 1 from public.event_teams e where e.team_number = n))
 group by n, ev;
create or replace view public.public_events      with (security_barrier = true) as select event_key, name, start_date, end_date, location, archived_at from public.events;
create or replace view public.public_event_teams with (security_barrier = true) as select event_key, team_number from public.event_teams;
create or replace view public.public_teams       with (security_barrier = true) as select team_number, nickname, school, city, state from public.teams;

revoke all on public.public27_matches, public.public27_team_summary, public.public27_team_summary_all, public.public27_pit, public.public27_scans,
  public.public27_team_events, public.public_events, public.public_event_teams, public.public_teams from anon, authenticated;
grant select on public.public27_matches, public.public27_team_summary, public.public27_team_summary_all, public.public27_pit, public.public27_scans,
  public.public27_team_events, public.public_events, public.public_event_teams, public.public_teams to anon, authenticated;
grant execute on function public.match_seconds27() to anon;          -- a constant (160) the views use
