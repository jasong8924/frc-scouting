-- =====================================================================
-- FRC Scouting: database install / upgrade script
-- https://github.com/ (Dawgma FRC 1712)  ·  MIT License
--
-- Run the WHOLE file in Supabase > SQL Editor. Safe to re-run: it also
-- upgrades an existing install without losing data.
--
-- After it runs, set up your team with the 3 lines in docs/SETUP.md (step 6).
-- =====================================================================

-- ---------- Version ----------
create table if not exists public.app_meta (
  key   text primary key,
  value text not null
);
insert into public.app_meta values ('schema_version', '2')
on conflict (key) do update set value = excluded.value;

-- ---------- Roles ----------
do $$ begin
  create type public.app_role as enum ('viewer', 'scanner', 'scout_lead', 'strategy', 'admin');
exception when duplicate_object then null; end $$;

-- A user can hold several roles. Admin implies all of them.
create table if not exists public.user_roles (
  user_id    uuid not null references auth.users(id) on delete cascade,
  role       public.app_role not null,
  granted_by uuid default auth.uid(),
  granted_at timestamptz not null default now(),
  primary key (user_id, role)
);

create table if not exists public.profiles (
  user_id      uuid primary key references auth.users(id) on delete cascade,
  display_name text not null,
  is_shared    boolean not null default false
);

create or replace function public.has_role(r public.app_role)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.user_roles ur
                 where ur.user_id = auth.uid() and (ur.role = r or ur.role = 'admin'));
$$;

create or replace function public.has_any_role()
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.user_roles ur where ur.user_id = auth.uid());
$$;

-- ---------- Team settings (one row) ----------
create table if not exists public.team_settings (
  id            int primary key default 1 check (id = 1),
  team_number   int,
  team_name     text,
  active_format text not null default 'default',   -- which QR field map new match scans use
  updated_by uuid, updated_at timestamptz
);
insert into public.team_settings (id) values (1) on conflict do nothing;
-- v2: pit scouting has its own QR format
alter table public.team_settings add column if not exists pit_format text;   -- field map for pit scans
-- v2: the view the Statistics page shows (set by a preset, e.g. 'watchdawg_team_summary').
-- It must have event_key and team_number columns; every other column becomes a table column.
alter table public.team_settings add column if not exists stats_view text;
-- v2: views the Team Overview page shows (set by a preset). Both need event_key and
-- team_number; the matches view also needs match_number.
alter table public.team_settings add column if not exists matches_view text;
alter table public.team_settings add column if not exists pit_view text;

-- ---------- QR field map ----------
-- Describe your scouting app's CSV: one row per field, in order.
-- Two names are special and should always be mapped: match_number, team_number.
create table if not exists public.scan_fields (
  format    text not null default 'default',   -- e.g. '2027' when your app changes
  position  int  not null check (position >= 1),
  name      text not null check (name ~ '^[a-z][a-z0-9_]*$'),
  data_type text not null default 'text' check (data_type in ('int', 'number', 'bool', 'text')),
  label     text,                               -- friendly name for the app
  primary key (format, position),
  unique (format, name)
);
-- v2: a "greedy" field soaks up extra commas (free-text notes typed with commas).
-- At most one per format. Fields after it are still read from the end of the line.
alter table public.scan_fields add column if not exists greedy boolean not null default false;
create unique index if not exists scan_fields_one_greedy
  on public.scan_fields (format) where greedy;

-- Turn one CSV line into JSON using a format's field map. Bad values become null.
-- If the line has more commas than the map expects and the format has a greedy
-- field, the extra pieces are joined back into that field.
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
               case when v ~ '^-?\d+$' then v::bigint end);
    elsif f.data_type = 'number' then
      out := out || jsonb_build_object(f.name,
               case when v ~ '^-?(\d+\.?\d*|\.\d+)$' then v::numeric end);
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

-- ---------- Scans ----------
create table if not exists public.scans_raw (
  id          bigint generated always as identity primary key,
  raw         text not null,
  event_key   text,
  station     text,
  client_ts   timestamptz,
  scanned_at  timestamptz not null default now(),
  raw_hash    text generated always as (md5(coalesce(event_key, '') || chr(31) || raw)) stored,
  constraint scans_raw_unique unique (raw_hash)
);
alter table public.scans_raw add column if not exists format     text;
alter table public.scans_raw add column if not exists parsed     jsonb;
alter table public.scans_raw add column if not exists created_by uuid;
alter table public.scans_raw add column if not exists updated_by uuid;
alter table public.scans_raw add column if not exists updated_at timestamptz;
-- v2: duplicates are per event (the same pit sheet at two events is two scans).
-- Older installs fingerprinted the raw text alone; rebuild the fingerprint once.
do $$ begin
  if pg_get_expr((select adbin from pg_attrdef d join pg_attribute a
                    on a.attrelid = d.adrelid and a.attnum = d.adnum
                  where d.adrelid = 'public.scans_raw'::regclass and a.attname = 'raw_hash'),
                 'public.scans_raw'::regclass) not like '%event_key%' then
    alter table public.scans_raw drop constraint if exists scans_raw_unique;
    alter table public.scans_raw drop column raw_hash;
    alter table public.scans_raw add column raw_hash text
      generated always as (md5(coalesce(event_key, '') || chr(31) || raw)) stored;
    alter table public.scans_raw add constraint scans_raw_unique unique (raw_hash);
  end if;
end $$;

-- v2: match or pit scan. Scans arrive as 'auto' and the database works out which.
alter table public.scans_raw add column if not exists kind text not null default 'match';  -- existing rows
alter table public.scans_raw alter column kind set default 'auto';
do $$ begin
  alter table public.scans_raw add constraint scans_raw_kind check (kind in ('match', 'pit'));
exception when duplicate_object then null; end $$;
-- v2: second scans of the same robot. A replaced scan is kept but left out of stats.
alter table public.scans_raw add column if not exists replaced_by bigint
  references public.scans_raw(id) on delete set null;
-- What the scan station's lead chose when a different scout already scanned this robot
alter table public.scans_raw add column if not exists dup_action text;
do $$ begin
  alter table public.scans_raw add constraint scans_raw_dup_action check (dup_action in ('replace', 'keep'));
exception when duplicate_object then null; end $$;
-- v2: scans that look like two QR codes run together (see scan_suspect). Suspect scans
-- never replace another scan and are left out of stats until a scout lead accepts them.
alter table public.scans_raw add column if not exists suspect text;
alter table public.scans_raw add column if not exists accepted boolean not null default false;
create index if not exists scans_raw_robot_idx on public.scans_raw
  (event_key, kind, (parsed ->> 'team_number'), (parsed ->> 'match_number')) where replaced_by is null;

-- How well does a scan fit a format? Higher is better.
-- Counts typed fields (int, number, bool) whose value fits, and penalizes
-- values that don't fit and lines with the wrong number of fields.
create or replace function public.scan_fit(p_raw text, p_format text)
returns int language plpgsql stable set search_path = ''
as $$
declare
  parts  text[] := string_to_array(p_raw, ',');
  n      int    := coalesce(array_length(parts, 1), 0);
  maxpos int; gpos int; extra int := 0; score int := 0;
  f record; v text;
begin
  select max(position), max(position) filter (where greedy)
    into maxpos, gpos from public.scan_fields where format = p_format;
  if maxpos is null then return -1000; end if;                       -- format not set up
  if n < maxpos then score := score - 20; end if;                     -- too short (flat, so content decides)
  if n > maxpos then
    if gpos is null then score := score - 5 * (n - maxpos);           -- too long
    else extra := n - maxpos; end if;
  end if;
  for f in select position, data_type from public.scan_fields
           where format = p_format and data_type <> 'text' loop
    v := btrim(parts[f.position + case when gpos is not null and f.position > gpos then extra else 0 end]);
    continue when v is null or v = '';
    if (f.data_type = 'int'    and v ~ '^-?\d+$')
    or (f.data_type = 'number' and v ~ '^-?(\d+\.?\d*|\.\d+)$')
    or (f.data_type = 'bool'   and lower(v) in ('1','0','true','false','t','f','yes','no','y','n')) then
      score := score + 1;
    else
      score := score - 10;
    end if;
  end loop;
  return score;
end $$;

-- Decide whether a scan is a match or pit scan. Ties go to match.
create or replace function public.detect_kind(p_raw text)
returns text language plpgsql stable set search_path = ''
as $$
declare mf text; pf text;
begin
  select active_format, pit_format into mf, pf from public.team_settings where id = 1;
  if pf is null or pf = mf then return 'match'; end if;
  if public.scan_fit(p_raw, pf) > public.scan_fit(p_raw, mf) then return 'pit'; end if;
  return 'match';
end $$;

-- Why a scan looks wrong (null if it looks fine): too few fields (cut off), two QR codes
-- read as one (plain numbers piled into the free-text field, or far too many fields), or
-- extra pieces followed by an empty last field (garbled or badly copied).
create or replace function public.scan_suspect(p_raw text, p_format text)
returns text language plpgsql stable set search_path = ''
as $$
declare
  parts  text[] := string_to_array(p_raw, ',');
  n      int    := coalesce(array_length(parts, 1), 0);
  maxpos int; gpos int; extra int; nums int := 0; i int;
begin
  select max(position), max(position) filter (where greedy)
    into maxpos, gpos from public.scan_fields where format = p_format;
  if maxpos is null or n = maxpos then return null; end if;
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

-- Fill kind + format + parsed on every insert/edit
create or replace function public.scan_parse_trigger()
returns trigger language plpgsql set search_path = ''
as $$
begin
  if new.kind is null or new.kind = 'auto' then
    new.kind := public.detect_kind(new.raw);
    new.format := null;
  end if;
  if new.format is null then
    select case when new.kind = 'pit' then coalesce(pit_format, active_format)
                else active_format end
      into new.format from public.team_settings where id = 1;
  end if;
  new.parsed := public.parse_scan(new.raw, coalesce(new.format, 'default'));
  new.suspect := case when new.accepted then null
                      else public.scan_suspect(new.raw, coalesce(new.format, 'default')) end;
  return new;
end $$;

-- Easy-to-query view: match and team as columns, everything else in "data"
create or replace view public.scans
with (security_invoker = true) as
select id, event_key,
       (parsed ->> 'match_number')::bigint as match_number,
       (parsed ->> 'team_number')::bigint  as team_number,
       parsed as data,
       station, format, client_ts, scanned_at, created_by, raw,
       kind, replaced_by, dup_action, suspect, accepted
from public.scans_raw;

-- ---------- Second scans of the same robot ----------
-- Scout's name from a parsed scan, for comparing (any of these field names works)
create or replace function public.scan_scout(p jsonb)
returns text language sql immutable set search_path = ''
as $$ select lower(btrim(coalesce(p ->> 'scout_name', p ->> 'scouter', p ->> 'scout', ''))) $$;

-- After each new scan:
--   match: an older active scan of the same team + match + event is replaced when the
--          scout is the same (a correction), or when the scan station chose 'replace'.
--          Different scout and no choice (or 'keep'): both stay; stats average them.
--   pit:   an older active scan of the same team + event is always replaced.
-- "Older" goes by when it was scanned on the device, so a late upload from an offline
-- device never replaces a newer scan; it gets marked replaced itself instead.
create or replace function public.scan_replace_trigger()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  t_new timestamptz := coalesce(new.client_ts, new.scanned_at);
  team  text := new.parsed ->> 'team_number';
  m     text := new.parsed ->> 'match_number';
  newer bigint;
begin
  if team is null or (new.kind = 'match' and m is null) then return null; end if;
  if new.suspect is not null then return null; end if;   -- never let a suspect scan replace a good one

  update public.scans_raw o set replaced_by = new.id
   where o.id <> new.id and o.replaced_by is null and o.kind = new.kind
     and o.event_key is not distinct from new.event_key
     and o.parsed ->> 'team_number' = team
     and (new.kind = 'pit' or o.parsed ->> 'match_number' = m)
     and coalesce(o.client_ts, o.scanned_at) <= t_new
     and (new.kind = 'pit' or new.dup_action = 'replace'
          or public.scan_scout(o.parsed) = public.scan_scout(new.parsed));

  select o.id into newer from public.scans_raw o
   where o.id <> new.id and o.replaced_by is null and o.kind = new.kind
     and o.event_key is not distinct from new.event_key
     and o.parsed ->> 'team_number' = team
     and (new.kind = 'pit' or o.parsed ->> 'match_number' = m)
     and coalesce(o.client_ts, o.scanned_at) > t_new and o.suspect is null
     and (new.kind = 'pit' or public.scan_scout(o.parsed) = public.scan_scout(new.parsed))
   order by coalesce(o.client_ts, o.scanned_at) desc limit 1;
  if newer is not null then
    update public.scans_raw set replaced_by = newer where id = new.id;
  end if;
  return null;
end $$;

-- A scout lead checked a suspect scan and it's fine: count it
create or replace function public.accept_scan(p_id bigint)
returns text language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is not null and not (public.has_role('scout_lead') or public.has_role('scanner')) then
    raise exception 'Only scout leads and scanners can accept scans';
  end if;
  update public.scans_raw set accepted = true, suspect = null where id = p_id;
  return 'Scan ' || p_id || ' accepted';
end $$;

-- Take a scan out of the stats without deleting it (wrong team/match number, junk).
-- Marked by pointing replaced_by at itself; restore_scan() brings it back.
create or replace function public.remove_scan(p_id bigint)
returns text language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is not null and not (public.has_role('scout_lead') or public.has_role('scanner')) then
    raise exception 'Only scout leads and scanners can remove scans';
  end if;
  update public.scans_raw set replaced_by = p_id where id = p_id;
  return 'Scan ' || p_id || ' removed from stats';
end $$;

-- Put a replaced scan back into the stats (the scan that replaced it stays too)
create or replace function public.restore_scan(p_id bigint)
returns text language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is not null and not (public.has_role('scout_lead') or public.has_role('scanner')) then
    raise exception 'Only scout leads and scanners can restore scans';
  end if;
  update public.scans_raw set replaced_by = null where id = p_id;
  return 'Scan ' || p_id || ' restored';
end $$;

-- ---------- Editing a scan (Scan Station) ----------
-- A scout lead corrects a scan's values. The edited version is saved as a new scan and
-- counts in the stats; the original stays on record, marked replaced by the edit, and
-- restore_scan() can bring it back.
alter table public.scans_raw add column if not exists edited_from bigint
  references public.scans_raw(id) on delete set null;

create or replace function public.edit_scan(p_id bigint, p_raw text)
returns bigint language plpgsql security definer set search_path = ''
as $$
declare
  o public.scans_raw;
  new_id bigint;
begin
  if auth.uid() is not null and not (public.has_role('scout_lead') or public.has_role('scanner')) then
    raise exception 'Only scout leads and scanners can edit scans';
  end if;
  select * into o from public.scans_raw where id = p_id;
  if not found then raise exception 'Scan % not found', p_id; end if;
  p_raw := btrim(coalesce(p_raw, ''));
  if p_raw = '' then raise exception 'The edited scan is empty'; end if;
  if p_raw = o.raw then raise exception 'Nothing changed'; end if;
  begin
    insert into public.scans_raw (raw, event_key, station, client_ts, kind, format, edited_from)
    values (p_raw, o.event_key, o.station, o.client_ts, o.kind, o.format, o.id)
    returning id into new_id;
  exception when unique_violation then
    raise exception 'A scan with exactly these values is already saved for this event';
  end;
  update public.scans_raw set replaced_by = new_id where id = o.id;
  return new_id;
end $$;

revoke all on function public.edit_scan(bigint, text) from public, anon;
grant execute on function public.edit_scan(bigint, text) to authenticated;

-- Robots with more than one active match scan (two scouts, or a typo in team/match)
create or replace view public.scan_conflicts
with (security_invoker = true) as
select event_key, team_number, match_number, count(*) as scans,
       array_agg(id order by id) as scan_ids,
       array_agg(coalesce(data ->> 'scout_name', data ->> 'scouter', data ->> 'scout') order by id) as scouts
from public.scans
where kind = 'match' and replaced_by is null and suspect is null
  and team_number is not null and match_number is not null
group by event_key, team_number, match_number
having count(*) > 1;

-- ---------- Events, pick list, notes ----------
create table if not exists public.events (
  event_key  text primary key,
  name       text,
  start_date date,
  end_date   date,
  is_active  boolean not null default false,
  location   text,
  created_by uuid, updated_by uuid, updated_at timestamptz
);

-- v2: only one event can be marked current
create unique index if not exists events_one_active on public.events (is_active) where is_active;

-- Mark one event as current (scan stations that haven't picked an event use it)
create or replace function public.set_active_event(p_event_key text)
returns text language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is not null and not public.has_role('admin') then
    raise exception 'Only admins can change the current event';
  end if;
  if not exists (select 1 from public.events where event_key = p_event_key) then
    raise exception 'No event %. Add it first: insert into events (event_key, name, start_date) values (...);', p_event_key;
  end if;
  update public.events set is_active = false where is_active and event_key <> p_event_key;
  update public.events set is_active = true where event_key = p_event_key;
  return p_event_key || ' is now the current event';
end $$;

create table if not exists public.pick_list (
  id          bigint generated always as identity primary key,
  event_key   text not null references public.events(event_key) on delete cascade,
  team_number int  not null,
  rank        int,
  tier        text,
  notes       text,
  created_by uuid, updated_by uuid, updated_at timestamptz,
  unique (event_key, team_number)
);

create table if not exists public.team_notes (
  id          bigint generated always as identity primary key,
  event_key   text,
  team_number int  not null,
  note        text not null,
  created_at  timestamptz not null default now(),
  created_by uuid, updated_by uuid, updated_at timestamptz
);

-- ---------- Who-did-what stamps (can't be faked from the app) ----------
alter table public.scan_fields add column if not exists created_by uuid;
alter table public.scan_fields add column if not exists updated_by uuid;
alter table public.scan_fields add column if not exists updated_at timestamptz;

create or replace function public.stamp_user()
returns trigger language plpgsql set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    if tg_table_name <> 'team_settings' then new.created_by := auth.uid(); end if;
    new.updated_by := null; new.updated_at := null;
  else
    if tg_table_name <> 'team_settings' then new.created_by := old.created_by; end if;
    new.updated_by := auth.uid(); new.updated_at := now();
  end if;
  return new;
end $$;

-- ---------- Audit log ----------
create table if not exists public.audit_log (
  id         bigint generated always as identity primary key,
  at         timestamptz not null default now(),
  user_id    uuid,
  user_email text,
  table_name text not null,
  action     text not null,
  old_data   jsonb,
  new_data   jsonb
);

create or replace function public.audit()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  -- skip re-parse-only updates (nothing a person changed)
  if tg_op = 'UPDATE' and tg_table_name = 'scans_raw'
     and (to_jsonb(new) - 'parsed' - 'updated_by' - 'updated_at')
       = (to_jsonb(old) - 'parsed' - 'updated_by' - 'updated_at') then
    return new;
  end if;
  insert into public.audit_log (user_id, user_email, table_name, action, old_data, new_data)
  values (auth.uid(), auth.jwt() ->> 'email', tg_table_name, tg_op,
          case when tg_op in ('UPDATE','DELETE') then to_jsonb(old) end,
          case when tg_op in ('INSERT','UPDATE') then to_jsonb(new) end);
  return coalesce(new, old);
end $$;

-- ---------- Triggers ----------
do $$
declare t text;
begin
  foreach t in array array['scans_raw','events','pick_list','team_notes','scan_fields','team_settings'] loop
    execute format('drop trigger if exists stamp_user on public.%I', t);
    execute format('create trigger stamp_user before insert or update on public.%I
                    for each row execute function public.stamp_user()', t);
  end loop;

  drop trigger if exists replace_older on public.scans_raw;
  create trigger replace_older after insert on public.scans_raw
    for each row execute function public.scan_replace_trigger();

  drop trigger if exists parse_scan on public.scans_raw;
  create trigger parse_scan before insert or update of raw, format, kind, accepted on public.scans_raw
    for each row execute function public.scan_parse_trigger();

  -- scans: log edits and deletes (inserts already record created_by)
  drop trigger if exists audit on public.scans_raw;
  create trigger audit after update or delete on public.scans_raw
    for each row execute function public.audit();

  foreach t in array array['events','pick_list','team_notes','user_roles','profiles','scan_fields','team_settings'] loop
    execute format('drop trigger if exists audit on public.%I', t);
    execute format('create trigger audit after insert or update or delete on public.%I
                    for each row execute function public.audit()', t);
  end loop;
end $$;

-- ---------- Row-level security ----------
do $$
declare t text; p record;
begin
  foreach t in array array['app_meta','user_roles','profiles','team_settings','scan_fields',
                           'scans_raw','events','pick_list','team_notes','audit_log'] loop
    execute format('alter table public.%I enable row level security', t);
  end loop;
  -- start clean so re-runs pick up changes
  for p in select policyname, tablename from pg_policies
           where schemaname = 'public'
             and tablename in ('app_meta','user_roles','profiles','team_settings','scan_fields',
                               'scans_raw','events','pick_list','team_notes','audit_log') loop
    execute format('drop policy %I on public.%I', p.policyname, p.tablename);
  end loop;
end $$;

-- Everyone with a role can read these; admins manage them
create policy "read"  on public.app_meta      for select to authenticated using (public.has_any_role());
create policy "read"  on public.team_settings for select to authenticated using (public.has_any_role());
create policy "admin" on public.team_settings for all    to authenticated
  using (public.has_role('admin')) with check (public.has_role('admin'));
create policy "read"  on public.scan_fields   for select to authenticated using (public.has_any_role());
create policy "admin" on public.scan_fields   for all    to authenticated
  using (public.has_role('admin')) with check (public.has_role('admin'));
create policy "read"  on public.events        for select to authenticated using (public.has_any_role());
create policy "admin" on public.events        for all    to authenticated
  using (public.has_role('admin')) with check (public.has_role('admin'));
create policy "read"  on public.profiles      for select to authenticated using (public.has_any_role());
create policy "admin" on public.profiles      for all    to authenticated
  using (public.has_role('admin')) with check (public.has_role('admin'));

-- Scans: everyone reads; scanners add; scout leads add, fix, delete
create policy "read"   on public.scans_raw for select to authenticated using (public.has_any_role());
-- (scanner = the scanning tablet: may add scans, nothing else)
create policy "insert" on public.scans_raw for insert to authenticated
  with check (public.has_role('scout_lead') or public.has_role('scanner'));
create policy "update" on public.scans_raw for update to authenticated
  using (public.has_role('scout_lead') or public.has_role('scanner'))
  with check (public.has_role('scout_lead') or public.has_role('scanner'));
create policy "delete" on public.scans_raw for delete to authenticated using (public.has_role('scout_lead'));

-- Pick list and notes: everyone reads; strategy edits
create policy "read"     on public.pick_list  for select to authenticated using (public.has_any_role());
create policy "strategy" on public.pick_list  for all    to authenticated
  using (public.has_role('strategy')) with check (public.has_role('strategy'));
create policy "read"     on public.team_notes for select to authenticated using (public.has_any_role());
create policy "strategy" on public.team_notes for all    to authenticated
  using (public.has_role('strategy')) with check (public.has_role('strategy'));

-- Roles: you see your own; admins see and manage everyone's
create policy "own"   on public.user_roles for select to authenticated
  using (user_id = auth.uid() or public.has_role('admin'));
create policy "admin" on public.user_roles for all to authenticated
  using (public.has_role('admin')) with check (public.has_role('admin'));

-- Audit log: admins read only
create policy "admin read" on public.audit_log for select to authenticated using (public.has_role('admin'));

-- ---------- Admin functions ----------
-- Callable from the SQL Editor, or from the app by an admin.
create or replace function public.grant_role(p_email text, p_role public.app_role)
returns text language plpgsql security definer set search_path = ''
as $$
declare uid uuid;
begin
  if auth.uid() is not null and not public.has_role('admin') then
    raise exception 'Only admins can grant roles';
  end if;
  select id into uid from auth.users where lower(email) = lower(btrim(p_email));
  if uid is null then
    raise exception 'No user with email %. Create them first under Authentication > Users.', p_email;
  end if;
  insert into public.user_roles (user_id, role) values (uid, p_role) on conflict do nothing;
  return p_email || ' now has role ' || p_role;
end $$;

create or replace function public.revoke_role(p_email text, p_role public.app_role)
returns text language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is not null and not public.has_role('admin') then
    raise exception 'Only admins can remove roles';
  end if;
  delete from public.user_roles ur using auth.users u
  where ur.user_id = u.id and lower(u.email) = lower(btrim(p_email)) and ur.role = p_role;
  return p_email || ' no longer has role ' || p_role;
end $$;

create or replace function public.setup_team(p_team_number int, p_team_name text, p_admin_email text)
returns text language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is not null and not public.has_role('admin') then
    raise exception 'Only admins can change team setup';
  end if;
  update public.team_settings set team_number = p_team_number, team_name = p_team_name where id = 1;
  perform public.grant_role(p_admin_email, 'admin');
  return 'Team ' || p_team_number || ' set up. Admin: ' || p_admin_email;
end $$;

-- Re-parse stored scans after you change the field map
create or replace function public.reparse_scans(p_format text default null)
returns int language plpgsql security definer set search_path = ''
as $$
declare n int;
begin
  if auth.uid() is not null and not public.has_role('admin') then
    raise exception 'Only admins can re-parse scans';
  end if;
  update public.scans_raw
     set parsed = public.parse_scan(raw, coalesce(format, 'default'))
   where p_format is null or format = p_format;
  get diagnostics n = row_count;
  return n;
end $$;

-- Point existing scans at a different field map, then re-parse them.
-- e.g. select set_scan_format('pit', 'watchdawg-2026-pit');
create or replace function public.set_scan_format(p_kind text, p_format text)
returns int language plpgsql security definer set search_path = ''
as $$
declare n int;
begin
  if auth.uid() is not null and not public.has_role('admin') then
    raise exception 'Only admins can change scan formats';
  end if;
  update public.scans_raw set format = p_format where kind = p_kind;
  get diagnostics n = row_count;
  return n;
end $$;

-- Re-check match vs pit for scans already uploaded (e.g. after adding a pit format)
create or replace function public.redetect_kinds()
returns int language plpgsql security definer set search_path = ''
as $$
declare n int;
begin
  if auth.uid() is not null and not public.has_role('admin') then
    raise exception 'Only admins can re-check scans';
  end if;
  update public.scans_raw set kind = 'auto'
   where kind is distinct from public.detect_kind(raw);
  get diagnostics n = row_count;
  return n;
end $$;

-- Who has which role (admins only from the app)
create or replace function public.list_roles()
returns table (email text, role public.app_role) language sql stable security definer set search_path = ''
as $$
  select u.email::text, r.role from public.user_roles r join auth.users u on u.id = r.user_id
  where auth.uid() is null or public.has_role('admin')
  order by 1, 2;
$$;

-- ---------- Privileges (RLS decides which rows) ----------
grant usage on schema public to authenticated;
grant usage on type public.app_role to authenticated;
grant select on public.app_meta, public.audit_log, public.scans, public.scan_conflicts to authenticated;
grant select, insert, update, delete on
  public.scans_raw, public.events, public.pick_list, public.team_notes,
  public.user_roles, public.profiles, public.scan_fields, public.team_settings
to authenticated;

revoke all on function public.stamp_user(), public.audit(), public.scan_parse_trigger(),
  public.scan_replace_trigger()
  from public, anon, authenticated;
revoke all on function public.has_role(public.app_role), public.has_any_role(),
  public.parse_scan(text, text), public.scan_fit(text, text), public.detect_kind(text)
  from public, anon;
revoke all on function public.grant_role(text, public.app_role), public.revoke_role(text, public.app_role),
  public.setup_team(int, text, text), public.reparse_scans(text), public.list_roles(),
  public.set_scan_format(text, text), public.redetect_kinds(), public.restore_scan(bigint),
  public.scan_scout(jsonb), public.set_active_event(text), public.accept_scan(bigint),
  public.scan_suspect(text, text), public.remove_scan(bigint)
  from public, anon;
grant execute on function public.has_role(public.app_role), public.has_any_role(),
  public.parse_scan(text, text), public.scan_fit(text, text), public.detect_kind(text),
  public.grant_role(text, public.app_role), public.revoke_role(text, public.app_role),
  public.setup_team(int, text, text), public.reparse_scans(text), public.list_roles(),
  public.set_scan_format(text, text), public.redetect_kinds(), public.restore_scan(bigint),
  public.scan_scout(jsonb), public.set_active_event(text), public.accept_scan(bigint),
  public.scan_suspect(text, text), public.remove_scan(bigint)
to authenticated;

-- ---------- Event archive ----------
-- A permanent copy of every approved scan, filled after each event with archive_event().
-- "Approved" = counted in the stats: not replaced or removed, and not suspect (or a
-- suspect scan a scout lead chose to count). Re-archiving an event refreshes that event only.
create table if not exists public.scan_history (
  id           bigint generated always as identity primary key,
  source_id    bigint not null unique,          -- scans_raw.id it was copied from
  event_key    text   not null,
  kind         text,
  format       text,
  team_number  bigint,
  match_number bigint,
  scout        text,
  data         jsonb  not null,                 -- every field, by name
  raw          text   not null,                 -- the QR text exactly as scanned
  station      text,
  client_ts    timestamptz,
  scanned_at   timestamptz,
  archived_at  timestamptz not null default now(),
  archived_by  uuid default auth.uid()
);
create index if not exists scan_history_event on public.scan_history (event_key, kind);
create index if not exists scan_history_team  on public.scan_history (team_number);

alter table public.events add column if not exists archived_at    timestamptz;
alter table public.events add column if not exists archived_count int;

create or replace function public.archive_event(p_event text)
returns text language plpgsql security definer set search_path = ''
as $$
declare n_match int; n_pit int; n_new int; n_old int;
begin
  if auth.uid() is not null and not public.has_role('scout_lead') then
    raise exception 'Only scout leads can archive an event';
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
end $$;

alter table public.scan_history enable row level security;
drop policy if exists "read" on public.scan_history;
create policy "read" on public.scan_history for select to authenticated using (public.has_any_role());
-- no insert/update/delete policies: only archive_event() writes here
grant select on public.scan_history to authenticated;
revoke all on function public.archive_event(text) from public, anon;
grant execute on function public.archive_event(text) to authenticated;

select 'Install complete. Schema version ' || value as status from public.app_meta where key = 'schema_version';

-- ---------- New events appear by themselves (rev 2.38 database upgrade) ----------
create or replace function public.ensure_event()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if coalesce(btrim(new.event_key), '') <> '' then
    insert into public.events (event_key, name, start_date)
    values (new.event_key, new.event_key, current_date)
    on conflict (event_key) do nothing;
  end if;
  return new;
end $$;

drop trigger if exists ensure_event on public.scans_raw;
create trigger ensure_event before insert on public.scans_raw
  for each row execute function public.ensure_event();

-- ---------- User Admin page (rev 2.40 database upgrade) ----------
-- Every login with its roles, for the User Admin page (admins only)
drop function if exists public.list_users();   -- replaced again below, with one more column
drop function if exists public.list_users();
create or replace function public.list_users()
returns table (email text, display_name text, roles public.app_role[], created_at timestamptz, last_sign_in_at timestamptz)
language sql stable security definer set search_path = ''
as $$
  select u.email::text, p.display_name,
         coalesce(array_agg(r.role order by r.role) filter (where r.role is not null), '{}'),
         u.created_at, u.last_sign_in_at
    from auth.users u
    left join public.user_roles r on r.user_id = u.id
    left join public.profiles p on p.user_id = u.id
   where auth.uid() is null or public.has_role('admin')
   group by u.id, u.email, p.display_name, u.created_at, u.last_sign_in_at
   order by u.email;
$$;

-- Removing a role; refuses to remove the last admin so nobody gets locked out
create or replace function public.revoke_role(p_email text, p_role public.app_role)
returns text language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is not null and not public.has_role('admin') then
    raise exception 'Only admins can remove roles';
  end if;
  if p_role = 'admin'
     and exists (select 1 from public.user_roles ur join auth.users u on u.id = ur.user_id
                  where lower(u.email) = lower(btrim(p_email)) and ur.role = 'admin')
     and (select count(*) from public.user_roles where role = 'admin') <= 1 then
    raise exception 'Can''t remove the last admin. Make someone else an admin first.';
  end if;
  delete from public.user_roles ur using auth.users u
  where ur.user_id = u.id and lower(u.email) = lower(btrim(p_email)) and ur.role = p_role;
  return p_email || ' no longer has role ' || p_role;
end $$;

revoke all on function public.list_users() from public, anon;
grant execute on function public.list_users() to authenticated;

-- Teams reference table (FIRST Mid-Atlantic 2026 district, 143 teams). Read: any role. Edit: admin only.
create table if not exists public.teams (
  team_number integer primary key,
  nickname    text not null,
  city        text,
  state       text,
  district    text,
  updated_at  timestamptz not null default now(),
  updated_by  uuid default auth.uid()
);
alter table public.teams enable row level security;
grant select, insert, update, delete on public.teams to authenticated;
drop policy if exists read on public.teams;
drop policy if exists admin on public.teams;
create policy read  on public.teams for select using (public.has_any_role());
create policy admin on public.teams for all using (public.has_role('admin')) with check (public.has_role('admin'));
insert into public.teams (team_number,nickname,city,state) values
  (11,'MORT','Flanders','New Jersey'),
  (25,'Raider Robotix','North Brunswick','New Jersey'),
  (41,'RoboWarriors','Warren','New Jersey'),
  (56,'R.O.B.B.E.','Bound Brook','New Jersey'),
  (75,'RoboRaiders','Hillsborough','New Jersey'),
  (87,'Diablo','Mount Holly','New Jersey'),
  (102,'The Gearheads','Somerville','New Jersey'),
  (103,'Cybersonics','Kintnersville','Pennsylvania'),
  (193,'MORT Beta','Flanders','New Jersey'),
  (203,'SOUPERBOTS','Sicklerville','New Jersey'),
  (204,'Eastern Robotic Vikings','Voorhees','New Jersey'),
  (219,'Team Impact','Washington','New Jersey'),
  (222,'Tigertrons','Tunkhannock','Pennsylvania'),
  (223,'Xtreme Heat','Wanaque','New Jersey'),
  (272,'Cyber Crusaders','Lansdale','Pennsylvania'),
  (293,'SPIKE','Pennington','New Jersey'),
  (303,'The T.E.S.T. Team','Bridgewater','New Jersey'),
  (316,'LUNATECS','Carneys Point','New Jersey'),
  (321,'RoboLancers','Philadelphia','Pennsylvania'),
  (341,'Miss Daisy','Ambler','Pennsylvania'),
  (365,'Miracle Workerz','Wilmington','Delaware'),
  (423,'Simple Machines','Elkins Park','Pennsylvania'),
  (427,'LANCE-A-LOT','Philadelphia','Pennsylvania'),
  (428,'BoroBlasters','Hillsborough','New Jersey'),
  (430,'MORT GAMMA','Budd Lake','New Jersey'),
  (433,'Firebirds','Flourtown','Pennsylvania'),
  (484,'Roboforce','Havertown','Pennsylvania'),
  (486,'Positronic Panthers','Wallingford','Pennsylvania'),
  (555,'Montclair Robotics','Montclair','New Jersey'),
  (708,'Hatters Robotics','Horsham','Pennsylvania'),
  (709,'Femme Tech Fatale','Bryn Mawr','Pennsylvania'),
  (714,'Panthera','Newark','New Jersey'),
  (752,'Chargers','Newark','New Jersey'),
  (816,'Anomaly','Mount Holly','New Jersey'),
  (834,'SparTechs','Center Valley','Pennsylvania'),
  (1089,'Team Mercury','Hightstown','New Jersey'),
  (1168,'Malvern Robotics','Malvern','Pennsylvania'),
  (1218,'SCH Robotics','Philadelphia','Pennsylvania'),
  (1257,'Parallel Universe','Scotch Plains','New Jersey'),
  (1279,'Cold Fusion','Somerville','New Jersey'),
  (1391,'The Metal Moose','West Chester','Pennsylvania'),
  (1403,'Team 1403 Cougar Robotics','Skillman','New Jersey'),
  (1626,'Falcon Robotics','Metuchen','New Jersey'),
  (1640,'Sab-BOT-age','Downingtown','Pennsylvania'),
  (1647,'Iron Devils','Tabernacle','New Jersey'),
  (1672,'Robo T-Birds','Mahwah','New Jersey'),
  (1676,'The Pascack PI-oneers','Montvale','New Jersey'),
  (1712,'Dawgma','Ardmore','Pennsylvania'),
  (1807,'Redbird Robotics','Allentown','New Jersey'),
  (1811,'FRESH','Newark','New Jersey'),
  (1923,'The MidKnight Inventors','Plainsboro','New Jersey'),
  (2016,'Mighty Monkey Wrenches','Ewing','New Jersey'),
  (2095,'Direct Current','Newtown Square','Pennsylvania'),
  (2180,'Zero Gravity','Hamilton','New Jersey'),
  (2191,'Flux Core','Hamilton','New Jersey'),
  (2234,'Alternating Current','Newtown Square','Pennsylvania'),
  (2458,'Team Chaos','Gladstone','New Jersey'),
  (2495,'Hive Mind','Hamilton','New Jersey'),
  (2539,'Krypton Cougars','Palmyra','Pennsylvania'),
  (2554,'The Warhawks','Edison','New Jersey'),
  (2559,'Normality Zero','Harrisburg','Pennsylvania'),
  (2577,'Pingry Robotics','Basking Ridge','New Jersey'),
  (2590,'Nemesis','Robbinsville','New Jersey'),
  (2607,'The Fighting RoboVikings','Warminster','Pennsylvania'),
  (2720,'Red Watch Robotics','Medford','New Jersey'),
  (2722,'Charge Robotics','Marlton','New Jersey'),
  (3142,'Aperture','Newton','New Jersey'),
  (3314,'Mechanical Mustangs','Clifton','New Jersey'),
  (3340,'Union City EagleX Robotics','Union City','New Jersey'),
  (3637,'The Daleks','Flemington','New Jersey'),
  (4285,'Camo-Bots','Honesdale','Pennsylvania'),
  (4342,'Demon Robotics','Kennett Square','Pennsylvania'),
  (4361,'Roxbotix','Roxbury Township','New Jersey'),
  (4573,'Rambotics','South River','New Jersey'),
  (4575,'Gemini','Media','Pennsylvania'),
  (4637,'BambieBotz','Philadelphia','Pennsylvania'),
  (4652,'Ironmen 2','Ramsey','New Jersey'),
  (4653,'Ironmen Robotics','Ramsey','New Jersey'),
  (4750,'Bert','Pennsauken','New Jersey'),
  (5113,'Combustible Lemons','Moorestown','New Jersey'),
  (5181,'Explorer Robotics','Wyndmoor','Pennsylvania'),
  (5401,'Fightin'' Robotic Owls','Bensalem','Pennsylvania'),
  (5407,'Wolfpack Robotics','Conshohocken','Pennsylvania'),
  (5438,'Technological Terrors','Jersey City','New Jersey'),
  (5490,'The Dark Byte','Bethlehem','Pennsylvania'),
  (5624,'TIGER TECH Robotics','South Plainfield','New Jersey'),
  (5684,'Titans of Tech','Hamilton','New Jersey'),
  (5732,'ROBOTIGERS','Bloomfield','New Jersey'),
  (5789,'The Other Owls','Bensalem','Pennsylvania'),
  (5895,'Peddie Robotics','Hightstown','New Jersey'),
  (5992,'Pirates','West Orange','New Jersey'),
  (6016,'Tiger Robotics','Hackettstown','New Jersey'),
  (6226,'Blue Devils','Burlington','New Jersey'),
  (6808,'William Tennent Robotics','Warminster','Pennsylvania'),
  (6860,'Equitum Robotics','Paterson','New Jersey'),
  (6897,'Astraea Robotics','East Brunswick','New Jersey'),
  (6921,'Technados','Pennsauken','New Jersey'),
  (6945,'Children of the Corn','Blairstown','New Jersey'),
  (7045,'MCCrusaders','Denville','New Jersey'),
  (7110,'Heights Bytes','Haddon Heights','New Jersey'),
  (7414,'Retrobotics','Collegeville','Pennsylvania'),
  (7587,'Metuchen Momentum','Metuchen','New Jersey'),
  (8075,'CyberTigers','Dover','New Jersey'),
  (8117,'Easton RoboRovers','Easton','Pennsylvania'),
  (8130,'Absegami Robotics','Absecon','New Jersey'),
  (8513,'Sisters 1st','Morristown','New Jersey'),
  (8588,'Tech Devils','Denville','New Jersey'),
  (8628,'Newark School of Global Studies','Newark','New Jersey'),
  (8630,'CAP ROBOTICS','Paterson','New Jersey'),
  (8704,'Void Warranty','Cape May','New Jersey'),
  (8706,'MXS Bulldog Bots','Newark','New Jersey'),
  (8707,'The Newark Circuit Breakers','Newark','New Jersey'),
  (8714,'Robo Griffins''','Toms River','New Jersey'),
  (8721,'Code Name M.I.T.','Cape May Court House','New Jersey'),
  (8771,'PioTech','Wayne','New Jersey'),
  (9014,'Vulcan Mechanics','Philadelphia','Pennsylvania'),
  (9015,'Questionable Engineering','Jersey City','New Jersey'),
  (9027,'PATH to Domination','Norristown','Pennsylvania'),
  (9094,'The Earthquakers','Wynnewood','Pennsylvania'),
  (9100,'Robo Roses','Belmar','New Jersey'),
  (9116,'The Canucks & Bolts','North Plainfield','New Jersey'),
  (9416,'International Θperatives of World Affairs','Philadelphia','Pennsylvania'),
  (9424,'E.O. JAG BOTS','East Orange','New Jersey'),
  (9439,'Knights of Polaris','Newark','New Jersey'),
  (10070,'Ghost Bots','Abington','Pennsylvania'),
  (10143,'Northeast Vikings','Philadelphia','Pennsylvania'),
  (10157,'Roman Robotics','Philadelphia','Pennsylvania'),
  (10170,'ND Robotics','Lawrence Township','New Jersey'),
  (10232,'Killer Kardinals 2','Plainfield','New Jersey'),
  (10366,'Builder Bears','Bergenfield','New Jersey'),
  (10400,'DART Doane Academy Robotics Team','Burlington','New Jersey'),
  (10584,'Ridge Robotics','Perkasie','Pennsylvania'),
  (10600,'Two Steps Ahead','Edison','New Jersey'),
  (10918,'Bluesteel Dragons','Philadelphia','Pennsylvania'),
  (10949,'Metalheads','Philadelphia','Pennsylvania'),
  (10979,'Tiger Robotics','Philadelphia','Pennsylvania'),
  (10989,'Blast Robotics','Berwyn','Pennsylvania'),
  (10993,'EP Robotics','Enola','Pennsylvania'),
  (10995,'ACS Eagle Robotics','Rockaway','New Jersey'),
  (10997,'St. George','Jersey City','New Jersey'),
  (11104,'Phoenix Phanatics','East Brunswick','New Jersey'),
  (11225,'Wolfimus','Camden','New Jersey'),
  (11366,'Red Devil''s Redemption','West Grove','Pennsylvania')
on conflict (team_number) do nothing;
update public.teams set district='FMA' where district is null;

-- ---------- Team list for each event (event_teams) ----------
-- Post each event's teams ahead of time (Events page, or set_event_teams below). A scan for a
-- team that isn't on its event's list is marked suspect: kept, but left out of the stats until
-- it is fixed or accepted. An event with no list isn't checked. Safe to re-run.
create table if not exists public.event_teams (
  event_key   text not null references public.events(event_key) on update cascade on delete cascade,
  team_number int  not null check (team_number > 0),
  added_at    timestamptz not null default now(),
  added_by    uuid default auth.uid(),
  primary key (event_key, team_number)
);
alter table public.event_teams enable row level security;
drop policy if exists "read" on public.event_teams;
create policy "read" on public.event_teams for select to authenticated using (public.has_any_role());
-- no insert/update/delete policies: only set_event_teams() writes here
revoke all on public.event_teams from anon, authenticated;
grant select on public.event_teams to authenticated;

-- What's wrong with a scan's team number at this event (null if it looks fine)
create or replace function public.scan_team_problem(p_event text, p_parsed jsonb)
returns text language plpgsql stable set search_path = ''
as $$
declare t text := p_parsed ->> 'team_number';
begin
  if p_parsed is null or not jsonb_exists(p_parsed, 'team_number') then return null; end if;  -- format has no team field
  if t is null or t !~ '^\d+$' then return 'has no valid team number'; end if;
  if exists (select 1 from public.event_teams where event_key = p_event)
     and not exists (select 1 from public.event_teams where event_key = p_event and team_number::text = t) then
    return 'is for team ' || t || ', not on the ' || p_event || ' team list';
  end if;
  return null;
end $$;

create or replace function public.scan_parse_trigger()
returns trigger language plpgsql set search_path = ''
as $$
begin
  if new.kind is null or new.kind = 'auto' then
    new.kind := public.detect_kind(new.raw);
    new.format := null;
  end if;
  if new.format is null then
    select case when new.kind = 'pit' then coalesce(pit_format, active_format)
                else active_format end
      into new.format from public.team_settings where id = 1;
  end if;
  new.parsed := public.parse_scan(new.raw, coalesce(new.format, 'default'));
  new.suspect := case when new.accepted then null
                      else coalesce(public.scan_suspect(new.raw, coalesce(new.format, 'default')),
                                    public.scan_team_problem(new.event_key, new.parsed)) end;
  return new;
end $$;
revoke all on function public.scan_parse_trigger() from public, anon, authenticated;

-- event_key added: moving a scan to another event checks it against that event's list
drop trigger if exists parse_scan on public.scans_raw;
create trigger parse_scan before insert or update of raw, format, kind, accepted, event_key on public.scans_raw
  for each row execute function public.scan_parse_trigger();

-- Post (or replace) an event's team list, then re-check that event's scans against it.
-- An empty list turns the check off. e.g. select set_event_teams('2027PAHAT', array[103, 272, 1712]);
create or replace function public.set_event_teams(p_event text, p_teams int[])
returns text language plpgsql security definer set search_path = ''
as $$
declare n int; bad int;
begin
  if auth.uid() is not null and not public.has_role('admin') then
    raise exception 'Only admins can change an event''s team list';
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
end $$;
revoke all on function public.scan_team_problem(text, jsonb), public.set_event_teams(text, int[]) from public, anon;
grant execute on function public.scan_team_problem(text, jsonb), public.set_event_teams(text, int[]) to authenticated;

-- ---------- Tie a login to one event (two or more events on the same weekend) ----------
-- An admin sets it on the User Admin page. The Scan Station then always uses that event,
-- and the login can only add or change scans at that event. It can still read every
-- event. A login with no event set picks one on the Scan Station. Safe to re-run.
create table if not exists public.user_events (
  user_id   uuid primary key references auth.users(id) on delete cascade,
  -- no "on delete cascade" here: deleting an event must not quietly unlock its logins
  event_key text not null references public.events(event_key) on update cascade,
  set_at    timestamptz not null default now(),
  set_by    uuid default auth.uid()
);
alter table public.user_events enable row level security;
drop policy if exists "own" on public.user_events;
create policy "own" on public.user_events for select to authenticated
  using (user_id = auth.uid() or public.has_role('admin'));
-- no insert/update/delete policies: only set_user_event() writes here
revoke all on public.user_events from anon, authenticated;
grant select on public.user_events to authenticated;
drop trigger if exists audit on public.user_events;
create trigger audit after insert or update or delete on public.user_events
  for each row execute function public.audit();

-- The event this login is tied to (null = none: it picks one on the Scan Station). Admins are never tied.
create or replace function public.my_event()
returns text language sql stable security definer set search_path = ''
as $$
  select event_key from public.user_events
   where user_id = auth.uid() and not public.has_role('admin');
$$;

create or replace function public.set_user_event(p_email text, p_event text)
returns text language plpgsql security definer set search_path = ''
as $$
declare uid uuid; ev text := nullif(btrim(p_event), '');
begin
  if auth.uid() is not null and not public.has_role('admin') then
    raise exception 'Only admins can set a login''s event';
  end if;
  select id into uid from auth.users where lower(email) = lower(btrim(p_email));
  if uid is null then raise exception 'No user with email %', p_email; end if;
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
end $$;

-- One check for every way a scan can change: uploads, edits, moves, deletes, and the
-- accept / remove / restore / edit functions.
create or replace function public.scan_event_lock()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare ev text := public.my_event();
begin
  if ev is not null
     and ((tg_op <> 'DELETE' and new.event_key is distinct from ev)
       or (tg_op <> 'INSERT' and old.event_key is distinct from ev)) then
    raise exception 'This login can only add or change scans at %', ev using errcode = '42501';
  end if;
  -- Moving a scan changes the stats at two events, so only an admin may (auth.uid() is null in the SQL Editor)
  if tg_op = 'UPDATE' and new.event_key is distinct from old.event_key
     and auth.uid() is not null and not public.has_role('admin') then
    raise exception 'Only an admin can move a scan to another event' using errcode = '42501';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end $$;
drop trigger if exists a_event_lock on public.scans_raw;      -- "a_": runs before the others
create trigger a_event_lock before insert or update or delete on public.scans_raw
  for each row execute function public.scan_event_lock();

-- Picklist and team notes: not for logins that only scan (such as partner teams)
drop policy if exists "read" on public.pick_list;
create policy "read" on public.pick_list for select to authenticated
  using (public.has_role('viewer') or public.has_role('scout_lead') or public.has_role('strategy'));
drop policy if exists "read" on public.team_notes;
create policy "read" on public.team_notes for select to authenticated
  using (public.has_role('viewer') or public.has_role('scout_lead') or public.has_role('strategy'));

-- User Admin page: the list of logins now includes each one's event
drop function if exists public.list_users();
create function public.list_users()
returns table (email text, display_name text, roles public.app_role[], created_at timestamptz,
               last_sign_in_at timestamptz, event_key text)
language sql stable security definer set search_path = ''
as $$
  select u.email::text, p.display_name,
         coalesce(array_agg(r.role order by r.role) filter (where r.role is not null), '{}'),
         u.created_at, u.last_sign_in_at, e.event_key
    from auth.users u
    left join public.user_roles r on r.user_id = u.id
    left join public.profiles p on p.user_id = u.id
    left join public.user_events e on e.user_id = u.id
   where auth.uid() is null or public.has_role('admin')
   group by u.id, u.email, p.display_name, u.created_at, u.last_sign_in_at, e.event_key
   order by u.email;
$$;

revoke all on function public.scan_event_lock() from public, anon, authenticated;
revoke all on function public.my_event(), public.set_user_event(text, text), public.list_users() from public, anon;
grant execute on function public.my_event(), public.set_user_event(text, text), public.list_users() to authenticated;

-- ---------- Sign-ups and self-service logins (User Admin page) ----------
-- Anyone with the sign-up link can ask for a login. It starts with no role, so it can't read or
-- change any team data until an admin approves it. Supabase's own public sign-ups stay OFF: logins
-- are made only by the "accounts" Edge Function (supabase/functions/accounts). Safe to re-run.
create table if not exists public.signups (
  user_id      uuid primary key references auth.users(id) on delete cascade,
  email        text not null,
  person       text not null,
  team_number  int  not null,
  note         text,
  status       text not null default 'pending' check (status in ('pending', 'approved', 'declined')),
  requested_at timestamptz not null default now(),
  decided_at   timestamptz,
  decided_by   uuid
);
alter table public.signups add column if not exists agreed text;   -- the checkbox wording they confirmed (at requested_at)
alter table public.signups enable row level security;
drop policy if exists "own" on public.signups;
create policy "own" on public.signups for select to authenticated
  using (user_id = auth.uid() or public.has_role('admin'));
-- no insert/update/delete policies: only the functions below write here
revoke all on public.signups from anon, authenticated;
grant select on public.signups to authenticated;
drop trigger if exists audit on public.signups;
create trigger audit after insert or update or delete on public.signups
  for each row execute function public.audit();

-- Used by the Edge Function only. Limits stop a script from filling the list.
create or replace function public.signup_open()
returns text language sql stable security definer set search_path = ''
as $$
  select case
    when (select count(*) from public.signups where status = 'pending') >= 100
      then 'Too many sign-ups are waiting for approval. Please try again later.'
    when (select count(*) from public.signups where requested_at > now() - interval '1 hour') >= 30
      then 'Too many sign-ups in the last hour. Please try again later.'
  end;
$$;

drop function if exists public.record_signup(uuid, text, int, text);     -- rev 2.52: before "agreed"
create or replace function public.record_signup(p_user uuid, p_person text, p_team int, p_note text, p_agreed text default null)
returns void language plpgsql security definer set search_path = ''
as $$
declare why text;
begin
  perform pg_advisory_xact_lock(1712001);          -- one at a time, so the limits hold
  why := public.signup_open();
  if why is not null then raise exception '%', why; end if;
  insert into public.signups (user_id, email, person, team_number, note, agreed)
  select id, email, left(btrim(p_person), 80), p_team, nullif(left(btrim(p_note), 300), ''), p_agreed
    from auth.users where id = p_user;
end $$;

-- Give a login its role, event and team name in one step. Approves its sign-up if it had one.
create or replace function public.approve_login(p_user uuid, p_role public.app_role,
                                                p_event text default null, p_name text default null)
returns text language plpgsql security definer set search_path = ''
as $$
declare em text; st text; nm text := nullif(left(btrim(p_name), 80), '');
begin
  if auth.uid() is null or not public.has_role('admin') then
    raise exception 'Only admins can approve logins';
  end if;
  select email into em from auth.users where id = p_user;
  if em is null then raise exception 'That login no longer exists'; end if;
  select status into st from public.signups where user_id = p_user for update;
  if st = 'declined' then raise exception 'That sign-up was already declined'; end if;
  perform public.grant_role(em, p_role);
  if nullif(btrim(p_event), '') is not null then perform public.set_user_event(em, p_event); end if;
  if nm is not null then
    insert into public.profiles (user_id, display_name) values (p_user, nm)
    on conflict (user_id) do update set display_name = excluded.display_name;
  end if;
  update public.signups set status = 'approved', decided_at = now(), decided_by = auth.uid()
   where user_id = p_user and status = 'pending';
  return em || ' can now sign in as ' || p_role;
end $$;

-- Decline a sign-up. The Edge Function then deletes the login.
create or replace function public.decline_signup(p_user uuid)
returns void language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is null or not public.has_role('admin') then
    raise exception 'Only admins can decline sign-ups';
  end if;
  if exists (select 1 from public.user_roles where user_id = p_user) then
    raise exception 'That login already has a role, so it was not removed';
  end if;
  update public.signups set status = 'declined', decided_at = now(), decided_by = auth.uid()
   where user_id = p_user and status in ('pending', 'declined');
  if not found then raise exception 'That sign-up is no longer waiting'; end if;
end $$;

-- Check that an admin is asking, record it in the audit log, and find the login
create or replace function public.password_reset_user(p_email text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare uid uuid;
begin
  if auth.uid() is null or not public.has_role('admin') then
    raise exception 'Only admins can set passwords';
  end if;
  select id into uid from auth.users where lower(email) = lower(btrim(p_email));
  if uid is null then raise exception 'No user with email %', p_email; end if;
  insert into public.audit_log (user_id, user_email, table_name, action, new_data)
  values (auth.uid(), auth.jwt() ->> 'email', 'logins', 'SET PASSWORD', jsonb_build_object('email', p_email));
  return uid;
end $$;

revoke all on function public.signup_open(), public.record_signup(uuid, text, int, text, text),
  public.approve_login(uuid, public.app_role, text, text), public.decline_signup(uuid),
  public.password_reset_user(text) from public, anon, authenticated;
grant usage on schema public to service_role;
grant execute on function public.signup_open(), public.record_signup(uuid, text, int, text, text) to service_role;
grant execute on function public.approve_login(uuid, public.app_role, text, text), public.decline_signup(uuid),
  public.password_reset_user(text) to authenticated;

-- ---------- Typed lists on the Picklist page ----------
-- Free-text lists beside the picklist (New List / Save List / Delete List), saved per event.
-- Only strategy and admin logins can see or change them. Safe to re-run.
create table if not exists public.pick_notes (
  id         bigint generated always as identity primary key,
  event_key  text not null references public.events(event_key) on delete cascade,
  title      text not null check (length(title) between 1 and 80),
  body       text not null default '' check (length(body) <= 20000),
  created_by uuid, updated_by uuid, updated_at timestamptz
);
create index if not exists pick_notes_event on public.pick_notes (event_key);
alter table public.pick_notes enable row level security;
drop policy if exists "strategy" on public.pick_notes;
create policy "strategy" on public.pick_notes for all to authenticated      -- has_role() is also true for admins
  using (public.has_role('strategy')) with check (public.has_role('strategy'));
revoke all on public.pick_notes from anon, authenticated;
grant select, insert, update, delete on public.pick_notes to authenticated;
drop trigger if exists stamp_user on public.pick_notes;
create trigger stamp_user before insert or update on public.pick_notes
  for each row execute function public.stamp_user();
drop trigger if exists audit on public.pick_notes;
create trigger audit after insert or update or delete on public.pick_notes
  for each row execute function public.audit();

-- ---------- Edit Teams page: school or affiliation, and team notes ----------
-- Admins change a team's name, school, town and note. Team numbers can't be changed here.
alter table public.teams add column if not exists school text;   -- school or affiliation

-- One general note per team lives in team_notes with no event (partner scanner logins can't read it)
create unique index if not exists team_notes_general on public.team_notes (team_number) where event_key is null;

drop trigger if exists audit on public.teams;
create trigger audit after insert or update or delete on public.teams
  for each row execute function public.audit();

-- Every team, plus numbers that were scanned or posted to an event but have no name yet (nickname is null)
create or replace function public.admin_teams()
returns table (team_number int, nickname text, school text, city text, state text, note text, scans bigint, events text)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if auth.uid() is not null and not public.has_role('admin') then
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
  select coalesce(t.team_number, seen.n), t.nickname, t.school, t.city, t.state, tn.note, coalesce(seen.c, 0), seen.evs
    from public.teams t
    full join seen on seen.n = t.team_number
    left join public.team_notes tn on tn.team_number = coalesce(t.team_number, seen.n) and tn.event_key is null
   order by 1;
end $$;

-- Save one team's details and note together. Names a number that has none yet; never changes a number.
create or replace function public.save_team(p_team int, p_name text, p_school text, p_city text, p_state text, p_note text)
returns void language plpgsql security definer set search_path = ''
as $$
declare nt text := nullif(btrim(p_note), '');
begin
  if auth.uid() is not null and not public.has_role('admin') then
    raise exception 'Only admins can edit teams';
  end if;
  if p_team is null or p_team not between 1 and 99999 then raise exception 'That isn''t a team number'; end if;
  if coalesce(btrim(p_name), '') = '' then raise exception 'Enter a team name'; end if;
  if length(p_name) > 120 or length(p_school) > 300 or length(p_note) > 5000 then raise exception 'That text is too long'; end if;
  insert into public.teams as t (team_number, nickname, school, city, state)
  values (p_team, btrim(p_name), nullif(btrim(p_school), ''), nullif(btrim(p_city), ''), nullif(btrim(p_state), ''))
  on conflict (team_number) do update
     set nickname = excluded.nickname, school = excluded.school, city = excluded.city, state = excluded.state,
         updated_at = now(), updated_by = auth.uid()
   where (t.nickname, t.school, t.city, t.state) is distinct from (excluded.nickname, excluded.school, excluded.city, excluded.state);
  if nt is null then
    delete from public.team_notes where team_number = p_team and event_key is null;
  else
    insert into public.team_notes as n (event_key, team_number, note) values (null, p_team, nt)
    on conflict (team_number) where event_key is null do update set note = excluded.note
     where n.note is distinct from excluded.note;
  end if;
end $$;

revoke all on function public.admin_teams(), public.save_team(int, text, text, text, text, text) from public, anon;
grant execute on function public.admin_teams(), public.save_team(int, text, text, text, text, text) to authenticated;

-- ---------- Which team each login belongs to ("us" on the pages follows the login) ----------
-- The team is, in order: the one an admin set on the User Admin page, the one given at sign-up, or
-- the database's own team. It decides what is marked "us" and whose picklist the login sees. Safe to re-run.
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

-- ---------- Picklist changes made with no connection ----------
-- The Picklist keeps changes on the device and sends them when the connection is back. Each change says
-- how long ago it was made (an age, so a device with a wrong clock can't win), and for each team the most
-- recent change wins, even if it arrives later. Safe to re-run.
alter table public.pick_list add column if not exists added_at timestamptz;
alter table public.pick_list add column if not exists tier_at  timestamptz;
alter table public.pick_list add column if not exists notes_at timestamptz;

-- When a team was last taken off an event's list, so an older change can't bring it back
create table if not exists public.pick_removed (
  event_key   text not null references public.events(event_key) on delete cascade,
  team_number int  not null,
  removed_at  timestamptz not null,
  primary key (event_key, team_number)
);
alter table public.pick_removed enable row level security;      -- no policies: only the functions below use it
revoke all on public.pick_removed from anon, authenticated;

-- Changes that don't come through apply_picks() (older copies of the page) count as made now
create or replace function public.pick_times()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    new.added_at := coalesce(new.added_at, now());
    if new.tier  is not null then new.tier_at  := coalesce(new.tier_at,  now()); end if;
    if new.notes is not null then new.notes_at := coalesce(new.notes_at, now()); end if;
    return new;
  elsif tg_op = 'UPDATE' then
    if new.tier  is distinct from old.tier  and new.tier_at  is not distinct from old.tier_at  then new.tier_at  := now(); end if;
    if new.notes is distinct from old.notes and new.notes_at is not distinct from old.notes_at then new.notes_at := now(); end if;
    return new;
  end if;
  if exists (select 1 from public.events e where e.event_key = old.event_key) then   -- not while the event itself is deleted
    insert into public.pick_removed values (old.event_key, old.team_number, now())
    on conflict (event_key, team_number) do update set removed_at = excluded.removed_at;
  end if;
  return old;
end $$;
drop trigger if exists pick_times on public.pick_list;
create trigger pick_times before insert or update on public.pick_list for each row execute function public.pick_times();
drop trigger if exists pick_gone on public.pick_list;
create trigger pick_gone after delete on public.pick_list for each row execute function public.pick_times();
revoke all on function public.pick_times() from public, anon, authenticated;

-- p_changes: [{"team":341,"age":1500,"do":"add"|"remove"|"set","tier":...,"notes":...}], oldest first; age in ms.
-- Returns the teams whose change was left out because a newer one was already here.
create or replace function public.apply_picks(p_event text, p_changes jsonb)
returns int[] language plpgsql security definer set search_path = ''
as $$
declare c jsonb; r public.pick_list; t int; t_at timestamptz; gone timestamptz; late int[] := '{}';
begin
  if auth.uid() is not null and not public.has_role('strategy') then
    raise exception 'Only strategy and admin logins can change the picklist';
  end if;
  if not exists (select 1 from public.events where event_key = p_event) then raise exception 'There is no event %', p_event; end if;
  if jsonb_typeof(p_changes) <> 'array' or jsonb_array_length(p_changes) > 1000 then raise exception 'Bad list of changes'; end if;
  perform pg_advisory_xact_lock(hashtext('picks ' || p_event));     -- one device at a time
  for c in select value from jsonb_array_elements(p_changes) loop
    t := (c ->> 'team')::int;
    if t is null or t not between 1 and 99999 then raise exception 'That isn''t a team number'; end if;
    t_at := now() - make_interval(secs => least(greatest(coalesce((c ->> 'age')::numeric, 0), 0), 5184000000) / 1000.0);
    select * into r from public.pick_list where event_key = p_event and team_number = t;
    if c ->> 'do' = 'remove' then
      if r.id is null then continue; end if;
      if greatest(r.added_at, r.tier_at, r.notes_at) > t_at then late := late || t; continue; end if;
      delete from public.pick_list where id = r.id;
      update public.pick_removed set removed_at = t_at where event_key = p_event and team_number = t;
      continue;
    end if;
    if r.id is null then
      select removed_at into gone from public.pick_removed where event_key = p_event and team_number = t;
      if gone > t_at then late := late || t; continue; end if;
      insert into public.pick_list (event_key, team_number, rank, added_at)
      values (p_event, t, (select coalesce(max(rank), 0) + 1 from public.pick_list where event_key = p_event), t_at)
      returning * into r;
    end if;
    if c ? 'tier' then
      if r.tier_at > t_at then
        if r.tier is distinct from (c ->> 'tier') then late := late || t; end if;
      else update public.pick_list set tier = c ->> 'tier', tier_at = t_at where id = r.id; end if;
    end if;
    if c ? 'notes' then
      if r.notes_at > t_at then
        if r.notes is distinct from left(c ->> 'notes', 2000) then late := late || t; end if;
      else update public.pick_list set notes = left(c ->> 'notes', 2000), notes_at = t_at where id = r.id; end if;
    end if;
  end loop;
  update public.pick_list p set rank = x.n                           -- close any gaps in the order
    from (select id, row_number() over (order by rank nulls last, id) as n from public.pick_list where event_key = p_event) x
   where p.id = x.id and p.rank is distinct from x.n;
  return late;
end $$;

-- ---------- Our Lists, saved with or without a connection ----------
-- p_key marks one save, so sending it twice (the answer got lost) can't make two lists.
-- If the list changed since it was opened (p_base): p_copy keeps both, saving this one as a copy; otherwise
-- nothing is saved and the answer is 'conflict' (with the other version) or 'deleted'.
alter table public.pick_notes add column if not exists save_key uuid;

create or replace function public.save_pick_note(p_event text, p_id bigint, p_base timestamptz, p_key uuid,
                                                 p_title text, p_body text, p_copy boolean, p_who text)
returns jsonb language plpgsql set search_path = ''                  -- runs as the login: row-level security applies
as $$
declare r public.pick_notes; did text := 'saved'; ttl text := p_title; tail text;
begin
  if not public.has_role('strategy') then raise exception 'Only strategy and admin logins can save lists'; end if;
  if p_key is null then raise exception 'Missing save key'; end if;
  perform pg_advisory_xact_lock(hashtext('pick note ' || p_event));
  select * into r from public.pick_notes where save_key = p_key and event_key = p_event;
  if r.id is null and p_id is not null then
    select * into r from public.pick_notes where id = p_id and event_key = p_event for update;
    if r.id is null then
      if not p_copy then return jsonb_build_object('did', 'deleted'); end if;
    elsif r.updated_at is not distinct from p_base then
      update public.pick_notes set title = p_title, body = p_body, save_key = p_key where id = r.id returning * into r;
    elsif r.title = p_title and r.body = p_body then
      null;                                                          -- already the same
    elsif not p_copy then
      did := 'conflict';
    else
      did := 'copied'; tail := ' (' || left(coalesce(nullif(btrim(p_who), ''), 'copy'), 30) || ')';
      ttl := left(p_title, 80 - length(tail)) || tail; r := null;
    end if;
  end if;
  if r.id is null then
    insert into public.pick_notes (event_key, title, body, save_key) values (p_event, ttl, p_body, p_key) returning * into r;
  end if;
  return jsonb_build_object('did', did, 'row', jsonb_build_object('id', r.id, 'title', r.title, 'body', r.body, 'updated_at', r.updated_at));
end $$;

revoke all on function public.apply_picks(text, jsonb),
  public.save_pick_note(text, bigint, timestamptz, uuid, text, text, boolean, text) from public, anon;
grant execute on function public.apply_picks(text, jsonb),
  public.save_pick_note(text, bigint, timestamptz, uuid, text, text, boolean, text) to authenticated;

-- ---------- Each team has its own picklist and typed lists ----------
-- A login sees and changes only its own team's picks (its team: see my_team()). Roles still decide what it can
-- do with them: viewer and scout_lead look, strategy and admin change. Lists made before this belong to the
-- database's own team, and so do team notes. Safe to re-run.
create or replace function public.pick_team()
returns int language sql stable security definer set search_path = ''
as $$ select coalesce(public.my_team(), (select team_number from public.team_settings where id = 1), 0) $$;
create or replace function public.is_home_team()
returns boolean language sql stable security definer set search_path = ''
as $$ select public.pick_team() = coalesce((select team_number from public.team_settings where id = 1), 0) $$;
revoke all on function public.pick_team(), public.is_home_team() from public, anon;
grant execute on function public.pick_team(), public.is_home_team() to authenticated;

alter table public.pick_list    add column if not exists for_team int;     -- whose picklist this is
alter table public.pick_notes   add column if not exists for_team int;
alter table public.pick_removed add column if not exists for_team int;
do $$
declare home int := coalesce((select team_number from public.team_settings where id = 1), 0); t text;
begin
  foreach t in array array['pick_list','pick_notes','pick_removed'] loop
    execute format('alter table public.%I disable trigger user', t);            -- not a change anyone made
    execute format('update public.%I set for_team = %s where for_team is null or (for_team = 0 and %s <> 0)', t, home, home);
    execute format('alter table public.%I enable trigger user', t);
    execute format('alter table public.%I alter column for_team set not null, alter column for_team set default public.pick_team()', t);
  end loop;
end $$;
alter table public.pick_list drop constraint if exists pick_list_event_key_team_number_key;
create unique index if not exists pick_list_one on public.pick_list (for_team, event_key, team_number);
alter table public.pick_removed drop constraint if exists pick_removed_pkey;
alter table public.pick_removed add constraint pick_removed_pkey primary key (for_team, event_key, team_number);

drop policy if exists "read" on public.pick_list;
create policy "read" on public.pick_list for select to authenticated
  using (for_team = (select public.pick_team()) and (public.has_role('scout_lead') or public.has_role('strategy')));
drop policy if exists "strategy" on public.pick_list;
create policy "strategy" on public.pick_list for all to authenticated
  using      (for_team = (select public.pick_team()) and public.has_role('strategy'))
  with check (for_team = (select public.pick_team()) and public.has_role('strategy'));
drop policy if exists "strategy" on public.pick_notes;
create policy "strategy" on public.pick_notes for all to authenticated
  using      (for_team = (select public.pick_team()) and public.has_role('strategy'))
  with check (for_team = (select public.pick_team()) and public.has_role('strategy'));
-- Notes from the Edit Teams page belong to the database's own team
drop policy if exists "read" on public.team_notes;
create policy "read" on public.team_notes for select to authenticated
  using ((select public.is_home_team())
         and (public.has_role('viewer') or public.has_role('scout_lead') or public.has_role('strategy')));
drop policy if exists "strategy" on public.team_notes;
create policy "strategy" on public.team_notes for all to authenticated
  using      ((select public.is_home_team()) and public.has_role('strategy'))
  with check ((select public.is_home_team()) and public.has_role('strategy'));

create or replace function public.pick_times()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    new.added_at := coalesce(new.added_at, now());
    if new.tier  is not null then new.tier_at  := coalesce(new.tier_at,  now()); end if;
    if new.notes is not null then new.notes_at := coalesce(new.notes_at, now()); end if;
    return new;
  elsif tg_op = 'UPDATE' then
    if new.tier  is distinct from old.tier  and new.tier_at  is not distinct from old.tier_at  then new.tier_at  := now(); end if;
    if new.notes is distinct from old.notes and new.notes_at is not distinct from old.notes_at then new.notes_at := now(); end if;
    return new;
  end if;
  if exists (select 1 from public.events e where e.event_key = old.event_key) then   -- not while the event itself is deleted
    insert into public.pick_removed (for_team, event_key, team_number, removed_at) values (old.for_team, old.event_key, old.team_number, now())
    on conflict (for_team, event_key, team_number) do update set removed_at = excluded.removed_at;
  end if;
  return old;
end $$;

create or replace function public.apply_picks(p_event text, p_changes jsonb)
returns int[] language plpgsql security definer set search_path = ''
as $$
declare c jsonb; r public.pick_list; t int; t_at timestamptz; gone timestamptz; late int[] := '{}';
  f int := public.pick_team();                                    -- the login's team: only its own picklist
begin
  if auth.uid() is not null and not public.has_role('strategy') then
    raise exception 'Only strategy and admin logins can change the picklist';
  end if;
  if not exists (select 1 from public.events where event_key = p_event) then raise exception 'There is no event %', p_event; end if;
  if jsonb_typeof(p_changes) <> 'array' or jsonb_array_length(p_changes) > 1000 then raise exception 'Bad list of changes'; end if;
  perform pg_advisory_xact_lock(hashtext('picks ' || f || ' ' || p_event));     -- one device at a time
  for c in select value from jsonb_array_elements(p_changes) loop
    t := (c ->> 'team')::int;
    if t is null or t not between 1 and 99999 then raise exception 'That isn''t a team number'; end if;
    t_at := now() - make_interval(secs => least(greatest(coalesce((c ->> 'age')::numeric, 0), 0), 5184000000) / 1000.0);
    select * into r from public.pick_list where for_team = f and event_key = p_event and team_number = t;
    if c ->> 'do' = 'remove' then
      if r.id is null then continue; end if;
      if greatest(r.added_at, r.tier_at, r.notes_at) > t_at then late := late || t; continue; end if;
      delete from public.pick_list where id = r.id;
      update public.pick_removed set removed_at = t_at where for_team = f and event_key = p_event and team_number = t;
      continue;
    end if;
    if r.id is null then
      select removed_at into gone from public.pick_removed where for_team = f and event_key = p_event and team_number = t;
      if gone > t_at then late := late || t; continue; end if;
      insert into public.pick_list (for_team, event_key, team_number, rank, added_at)
      values (f, p_event, t, (select coalesce(max(rank), 0) + 1 from public.pick_list where for_team = f and event_key = p_event), t_at)
      returning * into r;
    end if;
    if c ? 'tier' then
      if r.tier_at > t_at then
        if r.tier is distinct from (c ->> 'tier') then late := late || t; end if;
      else update public.pick_list set tier = c ->> 'tier', tier_at = t_at where id = r.id; end if;
    end if;
    if c ? 'notes' then
      if r.notes_at > t_at then
        if r.notes is distinct from left(c ->> 'notes', 2000) then late := late || t; end if;
      else update public.pick_list set notes = left(c ->> 'notes', 2000), notes_at = t_at where id = r.id; end if;
    end if;
  end loop;
  update public.pick_list p set rank = x.n                           -- close any gaps in the order
    from (select id, row_number() over (order by rank nulls last, id) as n from public.pick_list where for_team = f and event_key = p_event) x
   where p.id = x.id and p.rank is distinct from x.n;
  return late;
end $$;

create or replace function public.save_pick_note(p_event text, p_id bigint, p_base timestamptz, p_key uuid,
                                                 p_title text, p_body text, p_copy boolean, p_who text)
returns jsonb language plpgsql set search_path = ''                  -- runs as the login: row-level security keeps it to its own team's lists
as $$
declare r public.pick_notes; did text := 'saved'; ttl text := p_title; tail text;
begin
  if not public.has_role('strategy') then raise exception 'Only strategy and admin logins can save lists'; end if;
  if p_key is null then raise exception 'Missing save key'; end if;
  perform pg_advisory_xact_lock(hashtext('pick note ' || p_event));
  select * into r from public.pick_notes where save_key = p_key and event_key = p_event;
  if r.id is null and p_id is not null then
    select * into r from public.pick_notes where id = p_id and event_key = p_event for update;
    if r.id is null then
      if not p_copy then return jsonb_build_object('did', 'deleted'); end if;
    elsif r.updated_at is not distinct from p_base then
      update public.pick_notes set title = p_title, body = p_body, save_key = p_key where id = r.id returning * into r;
    elsif r.title = p_title and r.body = p_body then
      null;                                                          -- already the same
    elsif not p_copy then
      did := 'conflict';
    else
      did := 'copied'; tail := ' (' || left(coalesce(nullif(btrim(p_who), ''), 'copy'), 30) || ')';
      ttl := left(p_title, 80 - length(tail)) || tail; r := null;
    end if;
  end if;
  if r.id is null then
    insert into public.pick_notes (event_key, title, body, save_key) values (p_event, ttl, p_body, p_key) returning * into r;
  end if;
  return jsonb_build_object('did', did, 'row', jsonb_build_object('id', r.id, 'title', r.title, 'body', r.body, 'updated_at', r.updated_at));
end $$;

-- ---------- Disable a login (User Admin page) ----------
-- A disabled login keeps its settings and scans but can't sign in or see or change any team data, and its
-- email can't be used to sign up again. An admin can enable it later. Two locks: has_role() below stops all
-- data access at once, even where it is already signed in, and the "accounts" Edge Function also blocks its
-- sign-in. Safe to re-run.
create table if not exists public.disabled_logins (
  user_id     uuid primary key references auth.users(id) on delete cascade,
  disabled_at timestamptz not null default now(),
  disabled_by uuid default auth.uid()
);
alter table public.disabled_logins enable row level security;
-- no policies: only the functions below read or write it
revoke all on public.disabled_logins from anon, authenticated;
drop trigger if exists audit on public.disabled_logins;
create trigger audit after insert or update or delete on public.disabled_logins
  for each row execute function public.audit();

create or replace function public.has_role(r public.app_role)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.user_roles ur
                 where ur.user_id = auth.uid() and (ur.role = r or ur.role = 'admin'))
     and not exists (select 1 from public.disabled_logins d where d.user_id = auth.uid());
$$;

create or replace function public.has_any_role()
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.user_roles ur where ur.user_id = auth.uid())
     and not exists (select 1 from public.disabled_logins d where d.user_id = auth.uid());
$$;

-- A disabled login reads as having no roles, so the app hides its tabs too
drop policy if exists "own" on public.user_roles;
create policy "own" on public.user_roles for select to authenticated
  using ((user_id = auth.uid() and public.has_any_role()) or public.has_role('admin'));

-- Disable or enable a login. Called by the Edge Function as the admin who asked; returns the login's id.
create or replace function public.set_login_disabled(p_email text, p_disabled boolean)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare uid uuid;
begin
  if auth.uid() is null or not public.has_role('admin') then
    raise exception 'Only admins can disable or enable logins';
  end if;
  select id into uid from auth.users where lower(email) = lower(btrim(p_email));
  if uid is null then raise exception 'No user with email %', p_email; end if;
  if uid = auth.uid() then raise exception 'You can''t disable your own login'; end if;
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
end $$;

-- The last admin can't be removed; disabled admins don't count
create or replace function public.revoke_role(p_email text, p_role public.app_role)
returns text language plpgsql security definer set search_path = ''
as $$
declare uid uuid;
begin
  if auth.uid() is not null and not public.has_role('admin') then
    raise exception 'Only admins can remove roles';
  end if;
  select id into uid from auth.users where lower(email) = lower(btrim(p_email));
  if p_role = 'admin'
     and exists (select 1 from public.user_roles where user_id = uid and role = 'admin')
     and not exists (select 1 from public.user_roles ur where ur.role = 'admin' and ur.user_id <> uid
                      and not exists (select 1 from public.disabled_logins d where d.user_id = ur.user_id)) then
    raise exception 'Can''t remove the last admin. Make someone else an admin first.';
  end if;
  delete from public.user_roles where user_id = uid and role = p_role;
  return p_email || ' no longer has role ' || p_role;
end $$;

drop function if exists public.list_users();
create function public.list_users()
returns table (email text, display_name text, roles public.app_role[], created_at timestamptz, last_sign_in_at timestamptz,
               event_key text, team_number int, disabled_at timestamptz, disabled_by text)
language sql stable security definer set search_path = ''
as $$
  select u.email::text, p.display_name,
         coalesce((select array_agg(r.role order by r.role) from public.user_roles r where r.user_id = u.id), '{}'),
         u.created_at, u.last_sign_in_at, e.event_key,
         coalesce(ut.team_number, s.team_number, (select t.team_number from public.team_settings t where t.id = 1)),
         d.disabled_at, (select b.email::text from auth.users b where b.id = d.disabled_by)
    from auth.users u
    left join public.profiles p on p.user_id = u.id
    left join public.user_events e on e.user_id = u.id
    left join public.user_teams ut on ut.user_id = u.id
    left join public.signups s on s.user_id = u.id
    left join public.disabled_logins d on d.user_id = u.id
   where auth.uid() is null or public.has_role('admin')
   order by u.email;
$$;

revoke all on function public.set_login_disabled(text, boolean), public.list_users(), public.revoke_role(text, public.app_role),
  public.has_role(public.app_role), public.has_any_role() from public, anon;
grant execute on function public.set_login_disabled(text, boolean), public.list_users(), public.revoke_role(text, public.app_role),
  public.has_role(public.app_role), public.has_any_role() to authenticated;

-- ---------- Notes on a login (User Admin page) ----------
-- One free-text note per login, for admins only: the login itself can't see it. Kept while the login exists;
-- old versions stay in the audit log. Safe to re-run.
create table if not exists public.login_notes (
  user_id    uuid primary key references auth.users(id) on delete cascade,
  note       text not null check (char_length(note) between 1 and 2000),
  updated_at timestamptz not null default now(),
  updated_by uuid default auth.uid()
);
alter table public.login_notes enable row level security;
-- no policies: only the functions below read or write it
revoke all on public.login_notes from anon, authenticated;
drop trigger if exists audit on public.login_notes;
create trigger audit after insert or update or delete on public.login_notes
  for each row execute function public.audit();

create or replace function public.list_login_notes()
returns table (email text, note text, updated_at timestamptz, updated_by text)
language sql stable security definer set search_path = ''
as $$
  select u.email::text, n.note, n.updated_at, (select b.email::text from auth.users b where b.id = n.updated_by)
    from public.login_notes n join auth.users u on u.id = n.user_id
   where public.has_role('admin');
$$;

-- An empty note removes it
create or replace function public.set_login_note(p_email text, p_note text)
returns text language plpgsql security definer set search_path = ''
as $$
declare uid uuid; t text := btrim(coalesce(p_note, ''), E' \t\r\n');
begin
  if not public.has_role('admin') then raise exception 'Only admins can change notes'; end if;
  select id into uid from auth.users where lower(email) = lower(btrim(p_email));
  if uid is null then raise exception 'No login with the email %', p_email; end if;
  if char_length(t) > 2000 then raise exception 'That note is too long. Keep it under 2000 characters.'; end if;
  if t = '' then
    delete from public.login_notes where user_id = uid;
    return 'Note removed from ' || p_email;
  end if;
  insert into public.login_notes (user_id, note, updated_at, updated_by) values (uid, t, now(), auth.uid())
    on conflict (user_id) do update set note = excluded.note, updated_at = excluded.updated_at, updated_by = excluded.updated_by;
  return 'Note saved for ' || p_email;
end $$;

revoke all on function public.list_login_notes(), public.set_login_note(text, text) from public, anon;
grant execute on function public.list_login_notes(), public.set_login_note(text, text) to authenticated;

-- ---------- Two-factor sign-in for admins (User Admin page) ----------
-- Admins can add an authenticator app to their login on the 2FA page; Supabase keeps it and checks the codes.
-- These let User Admin show who has it, and let one admin reset another's after a lost phone.
-- This step does not make 2FA required. Safe to re-run.
create or replace function public.list_two_factor()
returns table (email text, since timestamptz, phones int)
language sql stable security definer set search_path = ''
as $$
  select u.email::text, min(f.created_at), count(*)::int
    from auth.mfa_factors f join auth.users u on u.id = f.user_id
   where f.status = 'verified' and public.has_role('admin')
   group by u.id, u.email;
$$;

-- Used by the "accounts" Edge Function, as the admin who asked. That admin must have entered a 2FA code
-- ("aal2"), so a stolen password alone can't switch off someone else's 2FA.
create or replace function public.two_factor_reset_user(p_email text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare uid uuid;
begin
  if auth.uid() is null or not public.has_role('admin') then
    raise exception 'Only admins can reset 2FA';
  end if;
  if coalesce(auth.jwt() ->> 'aal', '') <> 'aal2' then
    raise exception 'Set up 2FA on your own login first, then you can reset someone else''s';
  end if;
  select id into uid from auth.users where lower(email) = lower(btrim(p_email));
  if uid is null then raise exception 'No user with email %', p_email; end if;
  if uid = auth.uid() then raise exception 'Change your own 2FA on the 2FA page'; end if;
  insert into public.audit_log (user_id, user_email, table_name, action, new_data)
  values (auth.uid(), auth.jwt() ->> 'email', 'logins', 'RESET 2FA', jsonb_build_object('email', lower(btrim(p_email))));
  return uid;
end $$;

revoke all on function public.list_two_factor(), public.two_factor_reset_user(text) from public, anon;
grant execute on function public.list_two_factor(), public.two_factor_reset_user(text) to authenticated;

-- ---------- Admin logins must use two-factor sign-in ----------
-- Every permission in this database goes through has_role() and has_any_role(). A login with the admin role now has
-- no access at all, not even through its other roles, until it has signed in with a 2FA code ("aal2", set by Supabase
-- in the sign-in itself, so the app can't fake it). Other logins are unchanged, and so is the SQL Editor.
-- Before running this on a database in use: have every admin tap Set Up 2FA on the start page. One who hasn't is
-- sent to set it up at their next sign-in. Safe to re-run. To undo it: sql/undo-require-admin-2fa.sql
create or replace function public.needs_two_factor()
returns boolean language sql stable security definer set search_path = ''
as $$
  select coalesce(auth.jwt() ->> 'aal', '') <> 'aal2'
     and exists (select 1 from public.user_roles ur where ur.user_id = auth.uid() and ur.role = 'admin')
     and not exists (select 1 from public.disabled_logins d where d.user_id = auth.uid());
$$;

create or replace function public.has_role(r public.app_role)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.user_roles ur
                 where ur.user_id = auth.uid() and (ur.role = r or ur.role = 'admin'))
     and not exists (select 1 from public.disabled_logins d where d.user_id = auth.uid())
     and not public.needs_two_factor();
$$;

create or replace function public.has_any_role()
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.user_roles ur where ur.user_id = auth.uid())
     and not exists (select 1 from public.disabled_logins d where d.user_id = auth.uid())
     and not public.needs_two_factor();
$$;

revoke all on function public.needs_two_factor(), public.has_role(public.app_role), public.has_any_role() from public, anon;
grant execute on function public.needs_two_factor(), public.has_role(public.app_role), public.has_any_role() to authenticated;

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

-- ---------- Delete a login for good (User Admin page) ----------
-- Called by the Edge Function as the admin who asked: checks them, records it, and returns the login's id.
-- The function then deletes the login; its roles, team, event, note and sign-up go with it. Scans, team
-- lists, picklists and the audit log stay. Safe to re-run.
create or replace function public.delete_login_user(p_email text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare uid uuid;
begin
  if auth.uid() is null or not public.has_role('admin') then
    raise exception 'Only admins can delete logins';
  end if;
  select id into uid from auth.users where lower(email) = lower(btrim(p_email));
  if uid is null then raise exception 'No user with email %', p_email; end if;
  if uid = auth.uid() then raise exception 'You can''t delete your own login'; end if;   -- so an admin is always left
  insert into public.audit_log (user_id, user_email, table_name, action, old_data)
  values (auth.uid(), auth.jwt() ->> 'email', 'logins', 'DELETE LOGIN', jsonb_build_object('user_id', uid, 'email', lower(btrim(p_email)),
    'roles', (select coalesce(jsonb_agg(role order by role), '[]') from public.user_roles where user_id = uid)));
  return uid;
end $$;

revoke all on function public.delete_login_user(text) from public, anon;
grant execute on function public.delete_login_user(text) to authenticated;

-- ---------- Permission fixes (sql/upgrade-lockdown.sql) ----------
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

-- ---------- No team number = no team (sql/upgrade-no-team-default.sql) ----------
-- A login with no team number belongs to no team: it sees no picklist, lists or team notes until an admin gives it one.
-- (Before, it counted as the database's own team.) Admins without a number still count as the database's own team.
-- Logins that had no number when this first runs keep what they had: they are written down as the database's own team.
-- Later runs leave them alone. Safe to re-run.
do $$
begin
  if not exists (select 1 from public.app_meta where key = 'team_must_be_set') then
    insert into public.user_teams (user_id, team_number)
    select u.id, t.team_number from auth.users u, public.team_settings t
     where t.id = 1 and t.team_number is not null
       and exists (select 1 from public.user_roles r where r.user_id = u.id)
       and not exists (select 1 from public.signups s where s.user_id = u.id)
    on conflict (user_id) do nothing;
    insert into public.app_meta values ('team_must_be_set', 'yes');
  end if;
end $$;

create or replace function public.my_team()
returns int language sql stable security definer set search_path = ''
as $$
  select coalesce((select team_number from public.user_teams where user_id = auth.uid()),
                  (select team_number from public.signups where user_id = auth.uid()),
                  (select team_number from public.team_settings where id = 1 and public.has_role('admin')));
$$;

-- Null for a login with no team: it matches no picklist and can't start one. (0 only while the database has no team set up.)
create or replace function public.pick_team()
returns int language sql stable security definer set search_path = ''
as $$
  select coalesce(public.my_team(),
                  case when (select team_number from public.team_settings where id = 1) is null then 0 end);
$$;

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
                  (select t.team_number from public.team_settings t where t.id = 1
                    and exists (select 1 from public.user_roles a where a.user_id = uid and a.role = 'admin'))) into n;
  return p_email || case when n is null then ' has no team now, so it can''t see any picklist' else ' now belongs to team ' || n end;
end $$;

create or replace function public.list_users()
returns table (email text, display_name text, roles public.app_role[], created_at timestamptz, last_sign_in_at timestamptz,
               event_key text, team_number int, disabled_at timestamptz, disabled_by text)
language sql stable security definer set search_path = ''
as $$
  select u.email::text, p.display_name,
         coalesce((select array_agg(r.role order by r.role) from public.user_roles r where r.user_id = u.id), '{}'),
         u.created_at, u.last_sign_in_at, e.event_key,
         coalesce(ut.team_number, s.team_number, (select t.team_number from public.team_settings t where t.id = 1
           and exists (select 1 from public.user_roles a where a.user_id = u.id and a.role = 'admin'))),
         d.disabled_at, (select b.email::text from auth.users b where b.id = d.disabled_by)
    from auth.users u
    left join public.profiles p on p.user_id = u.id
    left join public.user_events e on e.user_id = u.id
    left join public.user_teams ut on ut.user_id = u.id
    left join public.signups s on s.user_id = u.id
    left join public.disabled_logins d on d.user_id = u.id
   where auth.uid() is null or public.has_role('admin')
   order by u.email;
$$;

-- ---------- Scout leads can change the Picklist and Our Lists ----------
-- Scout leads can change their own team's Picklist and Our Lists too, not just look (before: only strategy and admin).
-- Each login still sees and changes only its own team's. Safe to re-run.
drop policy if exists "strategy" on public.pick_list;
create policy "strategy" on public.pick_list for all to authenticated
  using      (for_team = (select public.pick_team()) and (public.has_role('scout_lead') or public.has_role('strategy')))
  with check (for_team = (select public.pick_team()) and (public.has_role('scout_lead') or public.has_role('strategy')));
drop policy if exists "strategy" on public.pick_notes;
create policy "strategy" on public.pick_notes for all to authenticated
  using      (for_team = (select public.pick_team()) and (public.has_role('scout_lead') or public.has_role('strategy')))
  with check (for_team = (select public.pick_team()) and (public.has_role('scout_lead') or public.has_role('strategy')));

create or replace function public.apply_picks(p_event text, p_changes jsonb)
returns int[] language plpgsql security definer set search_path = ''
as $$
declare c jsonb; r public.pick_list; t int; t_at timestamptz; gone timestamptz; late int[] := '{}';
  f int := public.pick_team();                                    -- the login's team: only its own picklist
begin
  if auth.uid() is not null and not (public.has_role('scout_lead') or public.has_role('strategy')) then
    raise exception 'Only scout lead, strategy and admin logins can change the picklist';
  end if;
  if not exists (select 1 from public.events where event_key = p_event) then raise exception 'There is no event %', p_event; end if;
  if jsonb_typeof(p_changes) <> 'array' or jsonb_array_length(p_changes) > 1000 then raise exception 'Bad list of changes'; end if;
  perform pg_advisory_xact_lock(hashtext('picks ' || f || ' ' || p_event));     -- one device at a time
  for c in select value from jsonb_array_elements(p_changes) loop
    t := (c ->> 'team')::int;
    if t is null or t not between 1 and 99999 then raise exception 'That isn''t a team number'; end if;
    t_at := now() - make_interval(secs => least(greatest(coalesce((c ->> 'age')::numeric, 0), 0), 5184000000) / 1000.0);
    select * into r from public.pick_list where for_team = f and event_key = p_event and team_number = t;
    if c ->> 'do' = 'remove' then
      if r.id is null then continue; end if;
      if greatest(r.added_at, r.tier_at, r.notes_at) > t_at then late := late || t; continue; end if;
      delete from public.pick_list where id = r.id;
      update public.pick_removed set removed_at = t_at where for_team = f and event_key = p_event and team_number = t;
      continue;
    end if;
    if r.id is null then
      select removed_at into gone from public.pick_removed where for_team = f and event_key = p_event and team_number = t;
      if gone > t_at then late := late || t; continue; end if;
      insert into public.pick_list (for_team, event_key, team_number, rank, added_at)
      values (f, p_event, t, (select coalesce(max(rank), 0) + 1 from public.pick_list where for_team = f and event_key = p_event), t_at)
      returning * into r;
    end if;
    if c ? 'tier' then
      if r.tier_at > t_at then
        if r.tier is distinct from (c ->> 'tier') then late := late || t; end if;
      else update public.pick_list set tier = c ->> 'tier', tier_at = t_at where id = r.id; end if;
    end if;
    if c ? 'notes' then
      if r.notes_at > t_at then
        if r.notes is distinct from left(c ->> 'notes', 2000) then late := late || t; end if;
      else update public.pick_list set notes = left(c ->> 'notes', 2000), notes_at = t_at where id = r.id; end if;
    end if;
  end loop;
  update public.pick_list p set rank = x.n                           -- close any gaps in the order
    from (select id, row_number() over (order by rank nulls last, id) as n from public.pick_list where for_team = f and event_key = p_event) x
   where p.id = x.id and p.rank is distinct from x.n;
  return late;
end $$;

create or replace function public.save_pick_note(p_event text, p_id bigint, p_base timestamptz, p_key uuid,
                                                 p_title text, p_body text, p_copy boolean, p_who text)
returns jsonb language plpgsql set search_path = ''                  -- runs as the login: row-level security keeps it to its own team's lists
as $$
declare r public.pick_notes; did text := 'saved'; ttl text := p_title; tail text;
begin
  if not (public.has_role('scout_lead') or public.has_role('strategy')) then raise exception 'Only scout lead, strategy and admin logins can save lists'; end if;
  if p_key is null then raise exception 'Missing save key'; end if;
  perform pg_advisory_xact_lock(hashtext('pick note ' || p_event));
  select * into r from public.pick_notes where save_key = p_key and event_key = p_event;
  if r.id is null and p_id is not null then
    select * into r from public.pick_notes where id = p_id and event_key = p_event for update;
    if r.id is null then
      if not p_copy then return jsonb_build_object('did', 'deleted'); end if;
    elsif r.updated_at is not distinct from p_base then
      update public.pick_notes set title = p_title, body = p_body, save_key = p_key where id = r.id returning * into r;
    elsif r.title = p_title and r.body = p_body then
      null;                                                          -- already the same
    elsif not p_copy then
      did := 'conflict';
    else
      did := 'copied'; tail := ' (' || left(coalesce(nullif(btrim(p_who), ''), 'copy'), 30) || ')';
      ttl := left(p_title, 80 - length(tail)) || tail; r := null;
    end if;
  end if;
  if r.id is null then
    insert into public.pick_notes (event_key, title, body, save_key) values (p_event, ttl, p_body, p_key) returning * into r;
  end if;
  return jsonb_build_object('did', did, 'row', jsonb_build_object('id', r.id, 'title', r.title, 'body', r.body, 'updated_at', r.updated_at));
end $$;

-- ---------- Email the app sends itself (User Admin page) ----------
-- The "accounts" Edge Function sends these through the team's own mail server. This checks that an admin is asking, holds
-- the limits, and records each one in the audit log before it goes out. Safe to re-run.
create or replace function public.log_app_email(p_to text, p_kind text)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare e text := lower(btrim(coalesce(p_to, '')));
begin
  if auth.uid() is null or not public.has_role('admin') then raise exception 'Only admins can send email from the app' using errcode = '42501'; end if;
  if e !~ '^[^\s@<>",;]+@[^\s@<>",;]+\.[^\s@<>",;]+$' or length(e) > 200 then raise exception 'Enter one full email address.'; end if;
  perform pg_advisory_xact_lock(1712002);          -- one at a time, so the limits hold
  if (select count(*) from public.audit_log where table_name = 'emails' and at > now() - interval '1 hour') >= 40 then
    raise exception 'The app has sent 40 emails in the last hour, which is its limit. Try again later.';
  end if;
  if (select count(*) from public.audit_log where table_name = 'emails' and at > now() - interval '1 hour' and new_data ->> 'to' = e) >= 3 then
    raise exception '% has been sent 3 emails in the last hour. Ask them to check their junk folder.', e;
  end if;
  insert into public.audit_log (user_id, user_email, table_name, action, new_data)
  values (auth.uid(), auth.jwt() ->> 'email', 'emails', 'SEND', jsonb_build_object('to', e, 'kind', left(p_kind, 40)));
  return (select jsonb_build_object('team', s.team_number, 'name', coalesce(t.nickname, s.team_name))
            from public.team_settings s left join public.teams t on t.team_number = s.team_number where s.id = 1);
end $$;

-- For the "someone signed up" email to the admins. Used by the Edge Function only
create or replace function public.signup_notice(p_team int)
returns jsonb language sql stable security definer set search_path = ''
as $$
  select jsonb_build_object('name', (select nickname from public.teams where team_number = p_team),
                            'waiting', (select count(*) from public.signups where status = 'pending'));
$$;
revoke all on function public.log_app_email(text, text), public.signup_notice(int) from public, anon, authenticated;
grant execute on function public.log_app_email(text, text) to authenticated;
grant execute on function public.signup_notice(int) to service_role;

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
