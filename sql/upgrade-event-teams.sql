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
