-- 2027 test stats: what Team Stats, Match Results, Strategy and Teams read on the 2027 side. Run after test-2027.sql. Safe to re-run.
-- Same shape as the watchdawg_* views in sql/presets/watchdawg-2026.sql, so the same pages show them (app/season.js picks the year).
-- game_1 to game_8 get their real names after kickoff.

-- How long a match is, for the share of it a robot was dead (the same number as MATCH_SECONDS in app/fields27.js)
create or replace function public.match_seconds27() returns int language sql immutable set search_path = '' as $$ select 160 $$;

drop view if exists public.watchdawg27_team_summary, public.watchdawg27_team_summary_all, public.watchdawg27_matches, public.watchdawg27_pit;

-- One row per counted scan. time_dead_pct: Dead bot with no time = dead the whole match = 100. Timed: seconds / match length, never over 100
create view public.watchdawg27_matches with (security_invoker = true) as
select s.id, s.event_key, (d->>'team_number')::int as team_number, (d->>'match_number')::int as match_number,
       lower(d->>'alliance') as alliance, (d->>'robot_position')::int as robot_position,
       (d->>'game_1')::int as game_1,
       (d->>'game_2')::int as game_2,
       (d->>'game_3')::int as game_3,
       (d->>'game_4')::int as game_4,
       (d->>'game_5')::int as game_5,
       (d->>'game_6')::int as game_6,
       (d->>'game_7')::int as game_7,
       (d->>'game_8')::int as game_8,
       (d->>'played_defense')::boolean as played_defense, (d->>'was_defended')::boolean as was_defended, (d->>'penalized')::boolean as penalized,
       (coalesce((d->>'dead_bot')::boolean, false) or coalesce((d->>'dead_seconds')::int, 0) > 0) as dead_bot,
       (d->>'dead_seconds')::int as dead_seconds,
       case when coalesce((d->>'dead_seconds')::int, 0) > 0 then round(least(100, 100.0 * (d->>'dead_seconds')::int / public.match_seconds27()), 1)
            when (d->>'dead_bot')::boolean then 100 else 0 end as time_dead_pct,
       d->>'notes' as notes, d->>'scout_name' as scout_name, s.scanned_at, s.station
  from public.scans27_raw s, lateral (select s.parsed as d) x
 where s.kind = 'match' and s.replaced_by is null and s.suspect is null;

-- One row per team at an event. Two scouts on one robot (Keep Both) are averaged first, so the match counts once
create view public.watchdawg27_team_summary with (security_invoker = true) as
with m as (
  select event_key, team_number, match_number, max(scanned_at) as scanned_at,
         avg(game_1) as game_1,
         avg(game_2) as game_2,
         avg(game_3) as game_3,
         avg(game_4) as game_4,
         avg(game_5) as game_5,
         avg(game_6) as game_6,
         avg(game_7) as game_7,
         avg(game_8) as game_8,
         avg(played_defense::int) as defense, avg(was_defended::int) as defended, avg(penalized::int) as penalized,
         avg(dead_bot::int) as dead_bot, avg(time_dead_pct) as dead_pct
    from public.watchdawg27_matches
   where team_number is not null and match_number is not null
   group by event_key, team_number, match_number)
select event_key, team_number, count(*) as matches,
       round((percentile_cont(0.5) within group (order by game_1))::numeric, 1) as median_game_1,
       round((percentile_cont(0.5) within group (order by game_2))::numeric, 1) as median_game_2,
       round((percentile_cont(0.5) within group (order by game_3))::numeric, 1) as median_game_3,
       round((percentile_cont(0.5) within group (order by game_4))::numeric, 1) as median_game_4,
       round((percentile_cont(0.5) within group (order by game_5))::numeric, 1) as median_game_5,
       round((percentile_cont(0.5) within group (order by game_6))::numeric, 1) as median_game_6,
       round((percentile_cont(0.5) within group (order by game_7))::numeric, 1) as median_game_7,
       round((percentile_cont(0.5) within group (order by game_8))::numeric, 1) as median_game_8,
       round(avg(defense), 2) as defense_freq, round(avg(defended), 2) as defended_freq, round(avg(penalized), 2) as penalty_freq,
       round(avg(dead_bot), 2) as dead_bot_freq, round(avg(dead_pct), 1) as time_dead_pct
  from m group by event_key, team_number;

-- The same over every event (test events left out)
create view public.watchdawg27_team_summary_all with (security_invoker = true) as
with m as (
  select event_key, team_number, match_number, max(scanned_at) as scanned_at,
         avg(game_1) as game_1,
         avg(game_2) as game_2,
         avg(game_3) as game_3,
         avg(game_4) as game_4,
         avg(game_5) as game_5,
         avg(game_6) as game_6,
         avg(game_7) as game_7,
         avg(game_8) as game_8,
         avg(played_defense::int) as defense, avg(was_defended::int) as defended, avg(penalized::int) as penalized,
         avg(dead_bot::int) as dead_bot, avg(time_dead_pct) as dead_pct
    from public.watchdawg27_matches
   where team_number is not null and match_number is not null and event_key !~* 'TEST'
   group by event_key, team_number, match_number)
select team_number, count(distinct event_key) as events, count(*) as matches,
       round((percentile_cont(0.5) within group (order by game_1))::numeric, 1) as median_game_1,
       round((percentile_cont(0.5) within group (order by game_2))::numeric, 1) as median_game_2,
       round((percentile_cont(0.5) within group (order by game_3))::numeric, 1) as median_game_3,
       round((percentile_cont(0.5) within group (order by game_4))::numeric, 1) as median_game_4,
       round((percentile_cont(0.5) within group (order by game_5))::numeric, 1) as median_game_5,
       round((percentile_cont(0.5) within group (order by game_6))::numeric, 1) as median_game_6,
       round((percentile_cont(0.5) within group (order by game_7))::numeric, 1) as median_game_7,
       round((percentile_cont(0.5) within group (order by game_8))::numeric, 1) as median_game_8,
       round(avg(defense), 2) as defense_freq, round(avg(defended), 2) as defended_freq, round(avg(penalized), 2) as penalty_freq,
       round(avg(dead_bot), 2) as dead_bot_freq, round(avg(dead_pct), 1) as time_dead_pct,
       (array_agg(event_key order by scanned_at desc))[1] as last_event
  from m group by team_number;

-- Pit data: the latest scan per team per event
create view public.watchdawg27_pit with (security_invoker = true) as
select distinct on (s.event_key, (s.parsed->>'team_number')::int) s.event_key, (s.parsed->>'team_number')::int as team_number,
       s.parsed->>'robot_name' as robot_name,
       (s.parsed->>'weight_lbs')::numeric as weight_lbs,
       (s.parsed->>'capacity')::int as capacity,
       s.parsed->>'motor_type' as motor_type,
       s.parsed->>'drive_type' as drive_type,
       (s.parsed->>'frame_length_in')::numeric as frame_length_in,
       (s.parsed->>'frame_width_in')::numeric as frame_width_in,
       s.parsed->>'climb_locations' as climb_locations,
       s.parsed->>'movement' as movement,
       s.parsed->>'intake_method' as intake_method,
       s.parsed->>'aim_location' as aim_location,
       s.parsed->>'auto_start' as auto_start,
       s.parsed->>'extra_notes' as extra_notes,
       s.scanned_at
  from public.scans27_raw s
 where s.kind = 'pit' and s.replaced_by is null and s.suspect is null
 order by s.event_key, (s.parsed->>'team_number')::int, s.scanned_at desc, s.id desc;

-- Teams page: each team's events, and its 2027 matches (team_events() is the 2026 one)
create or replace function public.team_events27()
returns table (team_number int, event_key text, listed boolean, matches int[], pit boolean)
language sql stable security definer set search_path = ''
as $$
  with scans as (
    select r.event_key as ev, r.kind, r.parsed ->> 'team_number' as t, r.parsed ->> 'match_number' as m
      from public.scans27_raw r where r.replaced_by is null and r.suspect is null and r.event_key is not null
  ), rows as (
    select t::int as n, ev, false as listed, case when kind = 'match' and m ~ '^\d{1,4}$' then m::int end as m, kind = 'pit' as pit
      from scans where t ~ '^\d{1,5}$'
    union all
    select e.team_number, e.event_key, true, null, false from public.event_teams e
  )
  select n, ev, bool_or(listed), coalesce(array_agg(distinct m order by m) filter (where m is not null), '{}'), bool_or(pit)
    from rows where n > 0 and (select public.has_any_role())
   group by n, ev order by n, ev;
$$;

revoke all on public.watchdawg27_matches, public.watchdawg27_team_summary, public.watchdawg27_team_summary_all, public.watchdawg27_pit from anon, authenticated;
grant select on public.watchdawg27_matches, public.watchdawg27_team_summary, public.watchdawg27_team_summary_all, public.watchdawg27_pit to authenticated;
revoke all on function public.team_events27(), public.match_seconds27() from public, anon;
grant execute on function public.team_events27(), public.match_seconds27() to authenticated;
