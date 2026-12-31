-- DRAFT preset: WatchDawg 2027 (Scout a Match page). Run after install.sql. game_1 to game_8 get real names after kickoff.
-- The field order must match app/scout.html: change both together. The views below hold the parts that don't depend on the game.
delete from public.scan_fields where format in ('watchdawg-2027', 'watchdawg-2027-pit');
insert into public.scan_fields (format, position, name, data_type, label, greedy, pattern) values
  ('watchdawg-2027',  1, 'code_type', 'text', 'Code type', false, '^M27$'),
  ('watchdawg-2027',  2, 'team_number', 'int', 'Team', false, null),
  ('watchdawg-2027',  3, 'match_number', 'int', 'Match', false, null),
  ('watchdawg-2027',  4, 'alliance', 'text', 'Alliance', false, '^(Red|Blue)$'),
  ('watchdawg-2027',  5, 'robot_position', 'int', 'Position', false, '^[123]$'),
  ('watchdawg-2027',  6, 'played_defense', 'bool', 'Played defense', false, null),
  ('watchdawg-2027',  7, 'was_defended', 'bool', 'Was defended', false, null),
  ('watchdawg-2027',  8, 'penalized', 'bool', 'Penalized', false, null),
  ('watchdawg-2027',  9, 'dead_bot', 'bool', 'Dead bot', false, null),
  ('watchdawg-2027', 10, 'dead_seconds', 'int', 'Dead time (sec)', false, null),
  ('watchdawg-2027', 11, 'game_1', 'int', 'Game field 1', false, null),
  ('watchdawg-2027', 12, 'game_2', 'int', 'Game field 2', false, null),
  ('watchdawg-2027', 13, 'game_3', 'int', 'Game field 3', false, null),
  ('watchdawg-2027', 14, 'game_4', 'int', 'Game field 4', false, null),
  ('watchdawg-2027', 15, 'game_5', 'int', 'Game field 5', false, null),
  ('watchdawg-2027', 16, 'game_6', 'int', 'Game field 6', false, null),
  ('watchdawg-2027', 17, 'game_7', 'int', 'Game field 7', false, null),
  ('watchdawg-2027', 18, 'game_8', 'int', 'Game field 8', false, null),
  ('watchdawg-2027', 19, 'notes', 'text', 'Notes', true, null),
  ('watchdawg-2027', 20, 'scout_name', 'text', 'Scout', false, null)
on conflict (format, position) do update set name = excluded.name, data_type = excluded.data_type,
  label = excluded.label, greedy = excluded.greedy, pattern = excluded.pattern;

insert into public.scan_fields (format, position, name, data_type, label, greedy, pattern) values
  ('watchdawg-2027-pit',  1, 'code_type', 'text', 'Code type', false, '^P27$'),
  ('watchdawg-2027-pit',  2, 'team_number', 'int', 'Team', false, null),
  ('watchdawg-2027-pit',  3, 'weight_lbs', 'number', 'Weight (lb)', false, null),
  ('watchdawg-2027-pit',  4, 'capacity', 'int', 'Capacity', false, null),
  ('watchdawg-2027-pit',  5, 'motor_type', 'text', 'Motor type', false, null),
  ('watchdawg-2027-pit',  6, 'drive_type', 'text', 'Drive type', false, null),
  ('watchdawg-2027-pit',  7, 'frame_length_in', 'number', 'Frame length (in)', false, null),
  ('watchdawg-2027-pit',  8, 'frame_width_in', 'number', 'Frame width (in)', false, null),
  ('watchdawg-2027-pit',  9, 'climb_locations', 'text', 'Climb', false, null),
  ('watchdawg-2027-pit', 10, 'movement', 'text', 'Trench/bump', false, null),
  ('watchdawg-2027-pit', 11, 'intake_method', 'text', 'Intake', false, null),
  ('watchdawg-2027-pit', 12, 'aim_location', 'text', 'Aim location', false, null),
  ('watchdawg-2027-pit', 13, 'auto_start', 'text', 'Auto start', false, null),
  ('watchdawg-2027-pit', 14, 'extra_notes', 'text', 'Extra notes', true, null),
  ('watchdawg-2027-pit', 15, 'robot_name', 'text', 'Robot name', false, null)
on conflict (format, position) do update set name = excluded.name, data_type = excluded.data_type,
  label = excluded.label, greedy = excluded.greedy, pattern = excluded.pattern;

-- How long a match is, for the dead time percentage. Change it here and every percentage follows:
--   update team_settings set match_seconds = 160;
alter table public.team_settings add column if not exists match_seconds int not null default 160 check (match_seconds > 0);

update public.team_settings
   set active_format = 'watchdawg-2027', pit_format = 'watchdawg-2027-pit',
       stats_view = 'watchdawg27_team_summary', matches_view = 'watchdawg27_matches'
 where id = 1;

-- One row per scan. dead_pct: Dead bot with no time = dead the whole match = 100. Timed: seconds / match length, never over 100.
drop view if exists public.watchdawg27_team_summary, public.watchdawg27_team_summary_all, public.watchdawg27_matches;
create view public.watchdawg27_matches with (security_invoker = true) as
select s.id, s.event_key,
       (d->>'team_number')::int as team_number, (d->>'match_number')::int as match_number,
       lower(d->>'alliance') as alliance, (d->>'robot_position')::int as robot_position,
       (d->>'played_defense')::boolean as played_defense, (d->>'was_defended')::boolean as was_defended,
       (d->>'penalized')::boolean as penalized,
       (coalesce((d->>'dead_bot')::boolean, false) or coalesce((d->>'dead_seconds')::int, 0) > 0) as dead_bot,
       (d->>'dead_seconds')::int as dead_seconds,
       case when coalesce((d->>'dead_seconds')::int, 0) > 0 then round(least(100, 100.0 * (d->>'dead_seconds')::int / t.match_seconds), 1)
            when (d->>'dead_bot')::boolean then 100 else 0 end as dead_pct,
       (d->>'game_1')::int as game_1, (d->>'game_2')::int as game_2, (d->>'game_3')::int as game_3, (d->>'game_4')::int as game_4,
       (d->>'game_5')::int as game_5, (d->>'game_6')::int as game_6, (d->>'game_7')::int as game_7, (d->>'game_8')::int as game_8,
       d->>'notes' as notes, d->>'scout_name' as scout_name, s.scanned_at, s.station
  from public.scans_raw s cross join public.team_settings t, lateral (select s.parsed as d) x
 where t.id = 1 and s.kind = 'match' and s.format = 'watchdawg-2027' and s.replaced_by is null and s.suspect is null;

-- One row per team at an event. Two scouts on one robot are averaged first, so the match counts once.
create view public.watchdawg27_team_summary with (security_invoker = true) as
with m as (
  select event_key, team_number, match_number, avg(dead_pct) as dead_pct, bool_or(dead_bot) as died,
         avg(played_defense::int) as defense, avg(was_defended::int) as defended, avg(penalized::int) as penalized
    from public.watchdawg27_matches where team_number is not null group by 1, 2, 3)
select event_key, team_number, count(*) as matches, round(avg(dead_pct), 1) as dead_pct, count(*) filter (where died) as matches_died,
       round(avg(defense), 2) as defense_freq, round(avg(defended), 2) as defended_freq, round(avg(penalized), 2) as penalty_freq
  from m group by 1, 2;

-- The same over every event (test events left out)
create view public.watchdawg27_team_summary_all with (security_invoker = true) as
with m as (
  select event_key, team_number, match_number, max(scanned_at) as scanned_at, avg(dead_pct) as dead_pct, bool_or(dead_bot) as died,
         avg(played_defense::int) as defense, avg(was_defended::int) as defended, avg(penalized::int) as penalized
    from public.watchdawg27_matches where team_number is not null and event_key !~* 'TEST' group by 1, 2, 3)
select team_number, count(distinct event_key) as events, count(*) as matches, round(avg(dead_pct), 1) as dead_pct,
       count(*) filter (where died) as matches_died, round(avg(defense), 2) as defense_freq, round(avg(defended), 2) as defended_freq,
       round(avg(penalized), 2) as penalty_freq, (array_agg(event_key order by scanned_at desc))[1] as last_event
  from m group by 1;

revoke all on public.watchdawg27_matches, public.watchdawg27_team_summary, public.watchdawg27_team_summary_all from anon, authenticated;
grant select on public.watchdawg27_matches, public.watchdawg27_team_summary, public.watchdawg27_team_summary_all to authenticated;
