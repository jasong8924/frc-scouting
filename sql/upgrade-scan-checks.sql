-- Scan checks, for a database that is already set up. New installs have this in install.sql. Safe to re-run.
-- No scan is deleted. Run it after sql/upgrade-regions.sql.

-- ---------- Scan checks ----------
-- A scan's values always come from its QR code, and one bad code can't stop the stats. Safe to re-run.

-- Same as before, except that a number of 10 digits or more is left empty: no count is that big, and it would stop the stats
create or replace function public.parse_scan(p_raw text, p_format text)
returns jsonb language plpgsql stable set search_path = ''
as $$
declare
  parts  text[] := string_to_array(p_raw, ',');
  n      int    := coalesce(array_length(parts, 1), 0);
  maxpos int; gpos int; extra int := 0;
  f record; v text; idx int; out jsonb := '{}'::jsonb;
begin
  select max(position), max(position) filter (where greedy)
    into maxpos, gpos
    from public.scan_fields where format = p_format;
  if gpos is not null and n > maxpos then extra := n - maxpos; end if;

  for f in select position, name, data_type from public.scan_fields
           where format = p_format order by position loop
    if gpos is not null and f.position = gpos then
      v := btrim(array_to_string(parts[f.position : f.position + extra], ','));
    else
      idx := f.position + case when gpos is not null and f.position > gpos then extra else 0 end;
      v := btrim(parts[idx]);
    end if;
    if v is null or v = '' or (f.data_type = 'text' and v = 'null') then
      out := out || jsonb_build_object(f.name, null);
    elsif f.data_type = 'int' then
      out := out || jsonb_build_object(f.name,
               case when v ~ '^-?\d{1,9}$' then v::bigint end);
    elsif f.data_type = 'number' then
      out := out || jsonb_build_object(f.name,
               case when v ~ '^-?(\d{1,9}(\.\d{0,30})?|\.\d{1,30})$' then v::numeric end);
    elsif f.data_type = 'bool' then
      out := out || jsonb_build_object(f.name, case
               when lower(v) in ('1','true','t','yes','y') then true
               when lower(v) in ('0','false','f','no','n') then false end);
    else
      out := out || jsonb_build_object(f.name, v);
    end if;
  end loop;
  return out;
end $$;

-- Same as before, and a number of 10 digits or more makes a scan suspect
create or replace function public.scan_suspect(p_raw text, p_format text)
returns text language plpgsql stable set search_path = ''
as $$
declare
  parts  text[] := string_to_array(p_raw, ',');
  n      int    := coalesce(array_length(parts, 1), 0);
  maxpos int; gpos int; extra int; nums int := 0; i int; big text;
begin
  select max(position), max(position) filter (where greedy)
    into maxpos, gpos from public.scan_fields where format = p_format;
  if maxpos is null then return null; end if;
  -- a number of 10 digits or more: two numbers read as one
  select f.label || ' "' || left(btrim(x.v), 14) || case when length(btrim(x.v)) > 14 then '...' else '' end || '"' into big
    from (select position, coalesce(label, name) as label from public.scan_fields where format = p_format and data_type in ('int', 'number') and not greedy) f,
         lateral (select parts[f.position + case when gpos is not null and f.position > gpos and n > maxpos then n - maxpos else 0 end] as v) x
   where btrim(x.v) ~ '^-?\d{10,}(\.\d*)?$' order by f.position limit 1;
  if big is not null then return 'has a number that is too long (' || big || ')'; end if;
  if n = maxpos then return null; end if;
  if n < maxpos then
    return 'is short (' || n || ' of ' || maxpos || ' fields)';
  end if;
  extra := n - maxpos;
  if gpos is null then
    return 'has ' || n || ' fields, expected ' || maxpos;
  end if;
  if btrim(parts[n]) = '' then                     -- extra text, then a trailing comma
    return 'has extra pieces and an empty last field (' || n || ' fields, expected ' || maxpos || ')';
  end if;
  for i in gpos + 1 .. gpos + extra loop        -- the pieces the free-text field absorbed
    if btrim(parts[i]) ~ '^-?\d+(\.\d+)?$' then nums := nums + 1; end if;
  end loop;
  if nums >= 4 or extra >= 8 then
    return 'looks like two codes run together (' || n || ' fields, expected ' || maxpos || ')';
  end if;
  return null;
end $$;

-- Same as before, and a login that has no region can't add scans anywhere, and only admins can add one with no event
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
    if reg is null then
      raise exception 'This login''s team has no region yet, so it can''t add or change scans. Ask an admin.' using errcode = '42501';
    end if;
    if tg_op = 'INSERT' and coalesce(btrim(new.event_key), '') = '' then
      raise exception 'A scan needs an event' using errcode = '42501';
    end if;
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

-- What a login may write itself: the code, and where and when it was scanned. An admin can also move a scan to another event.
-- Everything else (the values read from the code, suspect, replaced, accepted) is filled in by the database or changed by
-- remove_scan(), restore_scan(), accept_scan() and edit_scan(), which check the login and keep the original.
do $$
declare t text;
begin
  foreach t in array array['scans_raw', 'scans27_raw'] loop
    if to_regclass('public.' || t) is null then continue; end if;
    execute format('revoke insert, update on public.%I from anon, authenticated', t);
    execute format('grant insert (raw, kind, event_key, station, client_ts, dup_action), update (event_key) on public.%I to authenticated', t);
    -- check again the codes that hold a number that is too long
    execute format($q$update public.%I set raw = raw where raw ~ '(^|,)\s*-?\d{10,}(\.\d*)?\s*(,|$)'$q$, t);
  end loop;
end $$;
