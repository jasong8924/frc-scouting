-- "All competitions" on Statistics and Charts: one row per team, over every event it was scouted at.
-- Safe to re-run. Same math as watchdawg_team_summary, but the medians and rates cover all of a
-- team's matches together. Test events (TEST in the event key) are left out.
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

grant select on public.watchdawg_team_summary_all to authenticated;
