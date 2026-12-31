-- Permission fixes found by the role tests of 2026-12-31. Safe to re-run.
-- 1. Only an admin can permanently delete scans (scout leads still remove and restore them)
drop policy if exists "delete" on public.scans_raw;
create policy "delete" on public.scans_raw for delete to authenticated using (public.has_role('admin'));

-- 2. A login tied to one event can archive only that event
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

-- 3. Nobody using the app needs to empty whole tables. The app's API can't do it; this removes the right as well.
revoke truncate on all tables in schema public from anon, authenticated;
