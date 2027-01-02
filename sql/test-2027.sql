-- 2027 test tables: the 2027 Scan Station saves here, so the 2026 scans and functions are not touched. Safe to re-run.
-- Scanner, scout_lead and admin add and fix scans, the same as 2026; every role can read them. To empty it:  truncate public.scans27_raw restart identity;
-- To remove it all:  drop table public.scans27_raw cascade;  (then the functions whose names end in 27)

-- ---------- The 2027 codes, field by field (the same order as app/fields27.js). The active format is not changed ----------
delete from public.scan_fields where format in ('watchdawg-2027', 'watchdawg-2027-pit');
insert into public.scan_fields (format, position, name, data_type, label, greedy) values
  ('watchdawg-2027',  1, 'code_type', 'text', 'Code type', false),
  ('watchdawg-2027',  2, 'team_number', 'int', 'Team', false),
  ('watchdawg-2027',  3, 'match_number', 'int', 'Match', false),
  ('watchdawg-2027',  4, 'alliance', 'text', 'Alliance', false),
  ('watchdawg-2027',  5, 'robot_position', 'int', 'Position', false),
  ('watchdawg-2027',  6, 'played_defense', 'bool', 'Played defense', false),
  ('watchdawg-2027',  7, 'was_defended', 'bool', 'Was defended', false),
  ('watchdawg-2027',  8, 'penalized', 'bool', 'Penalized', false),
  ('watchdawg-2027',  9, 'dead_bot', 'bool', 'Dead bot', false),
  ('watchdawg-2027', 10, 'dead_seconds', 'int', 'Dead time (sec)', false),
  ('watchdawg-2027', 11, 'game_1', 'int', 'Game variable 1', false),
  ('watchdawg-2027', 12, 'game_2', 'int', 'Game variable 2', false),
  ('watchdawg-2027', 13, 'game_3', 'int', 'Game variable 3', false),
  ('watchdawg-2027', 14, 'game_4', 'int', 'Game variable 4', false),
  ('watchdawg-2027', 15, 'game_5', 'int', 'Game variable 5', false),
  ('watchdawg-2027', 16, 'game_6', 'int', 'Game variable 6', false),
  ('watchdawg-2027', 17, 'game_7', 'int', 'Game variable 7', false),
  ('watchdawg-2027', 18, 'game_8', 'int', 'Game variable 8', false),
  ('watchdawg-2027', 19, 'notes', 'text', 'Notes', true),
  ('watchdawg-2027', 20, 'scout_name', 'text', 'Scout', false),
  ('watchdawg-2027-pit',  1, 'code_type', 'text', 'Code type', false),
  ('watchdawg-2027-pit',  2, 'team_number', 'int', 'Team', false),
  ('watchdawg-2027-pit',  3, 'weight_lbs', 'number', 'Weight (lb)', false),
  ('watchdawg-2027-pit',  4, 'capacity', 'int', 'Capacity', false),
  ('watchdawg-2027-pit',  5, 'motor_type', 'text', 'Motor type', false),
  ('watchdawg-2027-pit',  6, 'drive_type', 'text', 'Drive type', false),
  ('watchdawg-2027-pit',  7, 'frame_length_in', 'number', 'Frame length (in)', false),
  ('watchdawg-2027-pit',  8, 'frame_width_in', 'number', 'Frame width (in)', false),
  ('watchdawg-2027-pit',  9, 'climb_locations', 'text', 'Climb', false),
  ('watchdawg-2027-pit', 10, 'movement', 'text', 'Trench/bump', false),
  ('watchdawg-2027-pit', 11, 'intake_method', 'text', 'Intake', false),
  ('watchdawg-2027-pit', 12, 'aim_location', 'text', 'Aim location', false),
  ('watchdawg-2027-pit', 13, 'auto_start', 'text', 'Auto start', false),
  ('watchdawg-2027-pit', 14, 'extra_notes', 'text', 'Extra notes', true),
  ('watchdawg-2027-pit', 15, 'robot_name', 'text', 'Robot name', false);

create table if not exists public.scans27_raw (
  id          bigint generated always as identity primary key,
  raw         text not null,
  event_key   text,
  station     text,
  client_ts   timestamptz,
  scanned_at  timestamptz not null default now(),
  raw_hash    text generated always as (md5(coalesce(event_key, '') || chr(31) || raw)) stored unique,
  kind        text not null default 'auto' check (kind in ('match', 'pit')),
  format      text,
  parsed      jsonb,
  suspect     text,
  accepted    boolean not null default false,
  dup_action  text check (dup_action in ('replace', 'keep')),
  replaced_by bigint references public.scans27_raw(id) on delete set null,
  edited_from bigint references public.scans27_raw(id) on delete set null,
  created_by uuid, updated_by uuid, updated_at timestamptz
);
create index if not exists scans27_robot on public.scans27_raw
  (event_key, kind, (parsed ->> 'team_number'), (parsed ->> 'match_number')) where replaced_by is null;

-- What's wrong with a 2027 code (null if it looks fine): the code type, alliance and position, then the usual checks
create or replace function public.scan27_problem(p_raw text, p_kind text, p_parsed jsonb)
returns text language sql stable set search_path = ''
as $$
  select case
    when coalesce(p_parsed ->> 'code_type', '') <> case p_kind when 'pit' then 'P27' else 'M27' end
      then 'has the wrong code type ("' || coalesce(p_parsed ->> 'code_type', '') || '")'
    when p_kind = 'match' and coalesce(p_parsed ->> 'alliance', '') not in ('Red', 'Blue')
      then 'has the wrong alliance ("' || coalesce(p_parsed ->> 'alliance', '') || '")'
    when p_kind = 'match' and coalesce(p_parsed ->> 'robot_position', '') not in ('1', '2', '3')
      then 'has the wrong position ("' || coalesce(p_parsed ->> 'robot_position', '') || '")'
    else public.scan_suspect(p_raw, case p_kind when 'pit' then 'watchdawg-2027-pit' else 'watchdawg-2027' end) end;
$$;

create or replace function public.scan27_parse_trigger()
returns trigger language plpgsql set search_path = ''
as $$
begin
  new.kind := case when btrim(split_part(new.raw, ',', 1)) = 'P27' then 'pit' else 'match' end;      -- the first field says which
  new.format := case new.kind when 'pit' then 'watchdawg-2027-pit' else 'watchdawg-2027' end;
  new.parsed := public.parse_scan(new.raw, new.format);
  new.suspect := case when new.accepted then null
                      else coalesce(public.scan27_problem(new.raw, new.kind, new.parsed), public.scan_team_problem(new.event_key, new.parsed)) end;
  return new;
end $$;

-- Second scans of the same robot: the same rules as scan_replace_trigger()
create or replace function public.scan27_replace_trigger()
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

  update public.scans27_raw o set replaced_by = new.id
   where o.id <> new.id and o.replaced_by is null and o.kind = new.kind
     and o.event_key is not distinct from new.event_key
     and o.parsed ->> 'team_number' = team
     and (new.kind = 'pit' or o.parsed ->> 'match_number' = m)
     and coalesce(o.client_ts, o.scanned_at) <= t_new
     and (new.kind = 'pit' or new.dup_action = 'replace'
          or public.scan_scout(o.parsed) = public.scan_scout(new.parsed));

  select o.id into newer from public.scans27_raw o
   where o.id <> new.id and o.replaced_by is null and o.kind = new.kind
     and o.event_key is not distinct from new.event_key
     and o.parsed ->> 'team_number' = team
     and (new.kind = 'pit' or o.parsed ->> 'match_number' = m)
     and coalesce(o.client_ts, o.scanned_at) > t_new and o.suspect is null
     and (new.kind = 'pit' or public.scan_scout(o.parsed) = public.scan_scout(new.parsed))
   order by coalesce(o.client_ts, o.scanned_at) desc limit 1;
  if newer is not null then
    update public.scans27_raw set replaced_by = newer where id = new.id;
  end if;
  return null;
end $$;

-- The event lock, team check, who-did-it stamps and audit log are the ones the 2026 table uses
do $$
declare t record;
begin
  for t in select * from (values
    ('a_event_lock',  'before insert or update or delete', 'scan_event_lock'),
    ('ensure_event',  'before insert', 'ensure_event'),
    ('parse_scan',    'before insert or update of raw, kind, accepted, event_key', 'scan27_parse_trigger'),
    ('stamp_user',    'before insert or update', 'stamp_user'),
    ('replace_older', 'after insert', 'scan27_replace_trigger'),
    ('audit',         'after update or delete', 'audit')) v(name, ev, fn) loop
    execute format('drop trigger if exists %I on public.scans27_raw', t.name);
    execute format('create trigger %I %s on public.scans27_raw for each row execute function public.%I()', t.name, t.ev, t.fn);
  end loop;
end $$;

create or replace view public.scans27 with (security_invoker = true) as
select id, event_key, (parsed ->> 'match_number')::bigint as match_number, (parsed ->> 'team_number')::bigint as team_number, parsed as data,
       station, format, client_ts, scanned_at, created_by, raw, kind, replaced_by, dup_action, suspect, accepted
  from public.scans27_raw;
create or replace view public.scan27_conflicts with (security_invoker = true) as
select event_key, team_number, match_number, count(*) as scans, array_agg(id order by id) as scan_ids, array_agg(data ->> 'scout_name' order by id) as scouts
  from public.scans27
 where kind = 'match' and replaced_by is null and suspect is null and team_number is not null and match_number is not null
 group by event_key, team_number, match_number having count(*) > 1;

create or replace function public.accept_scan27(p_id bigint)
returns text language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is not null and not (public.has_role('scout_lead') or public.has_role('scanner')) then
    raise exception 'Only scout leads and scanners can change scans';
  end if;
  update public.scans27_raw set accepted = true, suspect = null where id = p_id;
  return 'Scan ' || p_id || ' accepted';
end $$;

create or replace function public.remove_scan27(p_id bigint)
returns text language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is not null and not (public.has_role('scout_lead') or public.has_role('scanner')) then
    raise exception 'Only scout leads and scanners can change scans';
  end if;
  update public.scans27_raw set replaced_by = p_id where id = p_id;
  return 'Scan ' || p_id || ' removed from stats';
end $$;

create or replace function public.restore_scan27(p_id bigint)
returns text language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is not null and not (public.has_role('scout_lead') or public.has_role('scanner')) then
    raise exception 'Only scout leads and scanners can change scans';
  end if;
  update public.scans27_raw set replaced_by = null where id = p_id;
  return 'Scan ' || p_id || ' restored';
end $$;

create or replace function public.edit_scan27(p_id bigint, p_raw text)
returns bigint language plpgsql security definer set search_path = ''
as $$
declare o public.scans27_raw; new_id bigint;
begin
  if auth.uid() is not null and not (public.has_role('scout_lead') or public.has_role('scanner')) then
    raise exception 'Only scout leads and scanners can change scans';
  end if;
  select * into o from public.scans27_raw where id = p_id;
  if not found then raise exception 'Scan % not found', p_id; end if;
  p_raw := btrim(coalesce(p_raw, ''));
  if p_raw = '' then raise exception 'The edited scan is empty'; end if;
  if p_raw = o.raw then raise exception 'Nothing changed'; end if;
  begin
    insert into public.scans27_raw (raw, event_key, station, client_ts, edited_from)
    values (p_raw, o.event_key, o.station, o.client_ts, o.id) returning id into new_id;
  exception when unique_violation then
    raise exception 'A scan with exactly these values is already saved for this event';
  end;
  update public.scans27_raw set replaced_by = new_id where id = o.id;
  return new_id;
end $$;

alter table public.scans27_raw enable row level security;
drop policy if exists "read" on public.scans27_raw;
drop policy if exists "insert" on public.scans27_raw;
drop policy if exists "update" on public.scans27_raw;
drop policy if exists "delete" on public.scans27_raw;
create policy "read"   on public.scans27_raw for select to authenticated using (public.has_any_role());
create policy "insert" on public.scans27_raw for insert to authenticated with check (public.has_role('scout_lead') or public.has_role('scanner'));
create policy "update" on public.scans27_raw for update to authenticated using (public.has_role('scout_lead') or public.has_role('scanner')) with check (public.has_role('scout_lead') or public.has_role('scanner'));
create policy "delete" on public.scans27_raw for delete to authenticated using (public.has_role('admin'));
revoke all on public.scans27_raw, public.scans27, public.scan27_conflicts from anon, authenticated;
grant select, delete on public.scans27_raw to authenticated;      -- who may: the policies above
-- a login writes the code, and where and when it was scanned. The database fills in the rest (see "Scan checks" in install.sql)
grant insert (raw, kind, event_key, station, client_ts, dup_action), update (event_key) on public.scans27_raw to authenticated;
grant select on public.scans27, public.scan27_conflicts to authenticated;
revoke all on function public.scan27_parse_trigger(), public.scan27_replace_trigger() from public, anon, authenticated;
revoke all on function public.scan27_problem(text, text, jsonb), public.accept_scan27(bigint), public.remove_scan27(bigint), public.restore_scan27(bigint),
  public.edit_scan27(bigint, text) from public, anon;
grant execute on function public.scan27_problem(text, text, jsonb), public.accept_scan27(bigint), public.remove_scan27(bigint), public.restore_scan27(bigint),
  public.edit_scan27(bigint, text) to authenticated;
