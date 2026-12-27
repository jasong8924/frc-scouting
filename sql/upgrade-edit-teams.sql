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
