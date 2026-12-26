-- =====================================================================
-- Preset: WatchDawg 2026 (Dawgma FRC 1712's Android scouting app)
-- https://github.com/Dawgma-1712/Watchdawg-2026
--
-- Run AFTER install.sql, in Supabase > SQL Editor. Safe to re-run.
-- Sets up both QR codes the app makes (match and pit), switches new
-- scans to them, and adds summary views that replace the Excel stats.
-- =====================================================================

-- ---------- Match QR: 16 fields (from save.java) ----------
-- Notes (field 15) is free text and can contain commas, so it is greedy.
insert into public.scan_fields (format, position, name, data_type, label, greedy) values
  ('watchdawg-2026',  1, 'team_number',    'int',  'Team',           false),
  ('watchdawg-2026',  2, 'match_number',   'int',  'Match',          false),
  ('watchdawg-2026',  3, 'auto_climb',     'bool', 'Auto climb',     false),  -- app labels this checkbox "Leave"
  ('watchdawg-2026',  4, 'auto_fuel',      'int',  'Auto fuel',      false),
  ('watchdawg-2026',  5, 'played_defense', 'bool', 'Played defense', false),
  ('watchdawg-2026',  6, 'was_defended',   'bool', 'Was defended',   false),
  ('watchdawg-2026',  7, 'passed_fuel',    'bool', 'Passed fuel',    false),
  ('watchdawg-2026',  8, 'teleop_fuel',    'int',  'Teleop fuel',    false),
  ('watchdawg-2026',  9, 'climb_l1',       'bool', 'Climb L1',       false),
  ('watchdawg-2026', 10, 'climb_l2',       'bool', 'Climb L2',       false),
  ('watchdawg-2026', 11, 'climb_l3',       'bool', 'Climb L3',       false),
  ('watchdawg-2026', 12, 'penalized',      'bool', 'Penalized',      false),
  ('watchdawg-2026', 13, 'dead_bot',       'bool', 'Dead bot',       false),
  ('watchdawg-2026', 14, 'alliance_blue',  'bool', 'Blue alliance',  false),  -- 0 = red, 1 = blue
  ('watchdawg-2026', 15, 'notes',          'text', 'Notes',          true),
  ('watchdawg-2026', 16, 'scout_name',     'text', 'Scout',          false)
on conflict (format, position) do update set
  name = excluded.name, data_type = excluded.data_type,
  label = excluded.label, greedy = excluded.greedy;

-- ---------- Pit QR: 14 fields (from PitScouting.java) ----------
-- Number fields are typed as free text on the tablet; bad input becomes empty.
insert into public.scan_fields (format, position, name, data_type, label, greedy) values
  ('watchdawg-2026-pit',  1, 'team_number',     'int',    'Team',             false),
  ('watchdawg-2026-pit',  2, 'weight_lbs',      'number', 'Weight (lb)',      false),
  ('watchdawg-2026-pit',  3, 'capacity',        'int',    'Capacity',         false),
  ('watchdawg-2026-pit',  4, 'motor_type',      'text',   'Motor type',       false),
  ('watchdawg-2026-pit',  5, 'drive_type',      'text',   'Drive type',       false),
  ('watchdawg-2026-pit',  6, 'frame_length_in', 'number', 'Frame length (in)',false),
  ('watchdawg-2026-pit',  7, 'frame_width_in',  'number', 'Frame width (in)', false),
  ('watchdawg-2026-pit',  8, 'climb_locations', 'text',   'Climb',            false),  -- e.g. "L1-L2-Auto CLimb"
  ('watchdawg-2026-pit',  9, 'movement',        'text',   'Trench/bump',      false),  -- trench | bump | both
  ('watchdawg-2026-pit', 10, 'intake_method',   'text',   'Intake',           false),  -- ground | human player | both
  ('watchdawg-2026-pit', 11, 'aim_location',    'text',   'Aim location',     false),
  ('watchdawg-2026-pit', 12, 'auto_start',      'text',   'Auto start',       false),  -- e.g. "Left-Mid-"
  ('watchdawg-2026-pit', 13, 'extra_notes',     'text',   'Extra notes',      true),
  ('watchdawg-2026-pit', 14, 'robot_name',      'text',   'Robot name',       false)
on conflict (format, position) do update set
  name = excluded.name, data_type = excluded.data_type,
  label = excluded.label, greedy = excluded.greedy;

-- New scans use these formats from now on
update public.team_settings
   set active_format = 'watchdawg-2026', pit_format = 'watchdawg-2026-pit',
       stats_view = 'watchdawg_team_summary',
       matches_view = 'watchdawg_matches', pit_view = 'watchdawg_pit'
 where id = 1;

-- ---------- Match data as real columns ----------
create or replace view public.watchdawg_matches
with (security_invoker = true) as
select s.id, s.event_key,
       (d->>'team_number')::int            as team_number,
       (d->>'match_number')::int           as match_number,
       (d->>'auto_climb')::boolean         as auto_climb,
       (d->>'auto_fuel')::int              as auto_fuel,
       (d->>'played_defense')::boolean     as played_defense,
       (d->>'was_defended')::boolean       as was_defended,
       (d->>'passed_fuel')::boolean        as passed_fuel,
       (d->>'teleop_fuel')::int            as teleop_fuel,
       case when (d->>'climb_l3')::boolean then 3
            when (d->>'climb_l2')::boolean then 2
            when (d->>'climb_l1')::boolean then 1 else 0 end as climb_level,
       (d->>'penalized')::boolean          as penalized,
       (d->>'dead_bot')::boolean           as dead_bot,
       case when (d->>'alliance_blue')::boolean then 'blue' else 'red' end as alliance,
       d->>'notes'                         as notes,
       d->>'scout_name'                    as scout_name,
       s.scanned_at, s.station
from public.scans_raw s, lateral (select s.parsed as d) x
where s.kind = 'match' and s.format = 'watchdawg-2026' and s.replaced_by is null and s.suspect is null;

-- ---------- Team summary (replaces the "Summary Statistics" sheet) ----------
-- If two scouts watched the same robot in the same match ("Keep both"), their numbers
-- are averaged first, so that match counts once.
drop view if exists public.watchdawg_team_summary;   -- column types changed in v2
create view public.watchdawg_team_summary
with (security_invoker = true) as
with per_match as (
  select event_key, team_number, match_number,
         avg(auto_fuel)                 as auto_fuel,
         avg(teleop_fuel)               as teleop_fuel,
         avg(auto_climb::int)           as auto_climb,
         avg((climb_level = 1)::int)    as l1,
         avg((climb_level = 2)::int)    as l2,
         avg((climb_level = 3)::int)    as l3,
         avg(played_defense::int)       as defense,
         avg(passed_fuel::int)          as passed,
         avg(dead_bot::int)             as dead_bot,
         avg(penalized::int)            as penalized
  from public.watchdawg_matches
  where team_number is not null
  group by event_key, team_number, match_number
)
select event_key, team_number,
       count(*)                                                   as matches,
       percentile_cont(0.5) within group (order by teleop_fuel)   as median_teleop_fuel,
       round(stddev_samp(teleop_fuel)::numeric, 2)                as stdev_teleop_fuel,
       max(teleop_fuel)                                           as max_teleop_fuel,
       percentile_cont(0.5) within group (order by auto_fuel)     as median_auto_fuel,
       max(auto_fuel)                                             as max_auto_fuel,
       round(avg(auto_climb), 2)                                  as auto_climb_freq,
       round(avg(l1), 2)                                          as l1_freq,
       round(avg(l2), 2)                                          as l2_freq,
       round(avg(l3), 2)                                          as l3_freq,
       round(avg(defense), 2)                                     as defense_freq,
       round(avg(passed), 2)                                      as passed_freq,
       round(avg(dead_bot), 2)                                    as dead_bot_freq,
       round(avg(penalized), 2)                                   as penalty_freq
from per_match
group by event_key, team_number;

-- ---------- All competitions: one row per team over every event (test events left out) ----------
create or replace view public.watchdawg_team_summary_all
with (security_invoker = true) as
with per_match as (
  select event_key, team_number, match_number,
         max(scanned_at)                as scanned_at,
         avg(auto_fuel)                 as auto_fuel,
         avg(teleop_fuel)               as teleop_fuel,
         avg(auto_climb::int)           as auto_climb,
         avg((climb_level = 1)::int)    as l1,
         avg((climb_level = 2)::int)    as l2,
         avg((climb_level = 3)::int)    as l3,
         avg(played_defense::int)       as defense,
         avg(passed_fuel::int)          as passed,
         avg(dead_bot::int)             as dead_bot,
         avg(penalized::int)            as penalized
  from public.watchdawg_matches
  where team_number is not null and event_key !~* 'TEST'
  group by event_key, team_number, match_number
)
select team_number,
       count(distinct event_key)                                  as events,
       count(*)                                                   as matches,
       percentile_cont(0.5) within group (order by teleop_fuel)   as median_teleop_fuel,
       round(stddev_samp(teleop_fuel)::numeric, 2)                as stdev_teleop_fuel,
       max(teleop_fuel)                                           as max_teleop_fuel,
       percentile_cont(0.5) within group (order by auto_fuel)     as median_auto_fuel,
       max(auto_fuel)                                             as max_auto_fuel,
       round(avg(auto_climb), 2)                                  as auto_climb_freq,
       round(avg(l1), 2)                                          as l1_freq,
       round(avg(l2), 2)                                          as l2_freq,
       round(avg(l3), 2)                                          as l3_freq,
       round(avg(defense), 2)                                     as defense_freq,
       round(avg(passed), 2)                                      as passed_freq,
       round(avg(dead_bot), 2)                                    as dead_bot_freq,
       round(avg(penalized), 2)                                   as penalty_freq,
       (array_agg(event_key order by scanned_at desc))[1]         as last_event
from per_match
group by team_number;

-- ---------- Pit data: latest scan per team per event ----------
create or replace view public.watchdawg_pit
with (security_invoker = true) as
select distinct on (s.event_key, (s.parsed->>'team_number')::int)
       s.event_key,
       (s.parsed->>'team_number')::int        as team_number,
       s.parsed->>'robot_name'                as robot_name,
       (s.parsed->>'weight_lbs')::numeric     as weight_lbs,
       (s.parsed->>'capacity')::int           as capacity,
       s.parsed->>'motor_type'                as motor_type,
       s.parsed->>'drive_type'                as drive_type,
       (s.parsed->>'frame_length_in')::numeric as frame_length_in,
       (s.parsed->>'frame_width_in')::numeric  as frame_width_in,
       s.parsed->>'climb_locations'           as climb_locations,
       s.parsed->>'movement'                  as movement,
       s.parsed->>'intake_method'             as intake_method,
       s.parsed->>'aim_location'              as aim_location,
       s.parsed->>'auto_start'                as auto_start,
       s.parsed->>'extra_notes'               as extra_notes,
       s.scanned_at
from public.scans_raw s
where s.kind = 'pit' and s.format = 'watchdawg-2026-pit' and s.replaced_by is null and s.suspect is null
order by s.event_key, (s.parsed->>'team_number')::int, s.scanned_at desc, s.id desc;

grant select on public.watchdawg_matches, public.watchdawg_team_summary,
                public.watchdawg_team_summary_all,
                public.watchdawg_pit to authenticated;

select 'WatchDawg 2026 preset installed' as status;
