-- Teams page: events and matches scouted for each team. Run once in the SQL Editor (safe to re-run).
-- New databases already have this from install.sql.
-- ---------- Teams page: each team's events, and the matches scouted there ----------
-- One row per team and event: on the event's posted team list, or scanned there. matches holds the match numbers with a
-- counted scan (not replaced, removed or suspect). An event whose scans were cleared after archiving is read from its archive.
-- Any login with a role can read it; it holds nothing they can't already see. Safe to re-run.
create or replace function public.team_events()
returns table (team_number int, event_key text, listed boolean, matches int[], pit boolean)
language sql stable security definer set search_path = ''
as $$
  with scans as (
    select r.event_key as ev, r.kind, r.parsed ->> 'team_number' as t, r.parsed ->> 'match_number' as m
      from public.scans_raw r where r.replaced_by is null and r.suspect is null and r.event_key is not null
    union all
    select h.event_key, h.kind, h.team_number::text, h.match_number::text
      from public.scan_history h where not exists (select 1 from public.scans_raw r where r.event_key = h.event_key)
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
revoke all on function public.team_events() from public, anon;
grant execute on function public.team_events() to authenticated;
