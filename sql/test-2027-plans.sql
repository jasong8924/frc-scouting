-- Saved match plans (Match Planning page, 2027 side): the six teams and the team's notes for one match.
-- One plan per match for each team. Every role can read its own team's plans; scout_lead, strategy and admin save them. Safe to re-run.
-- Saving goes through save_match_plan(), so a plan someone else changed meanwhile is never overwritten without asking.
create table if not exists public.match_plans (
  id           bigint generated always as identity primary key,
  for_team     int not null,                                          -- whose plan this is: the login's team (pick_team())
  event_key    text not null references public.events(event_key) on update cascade on delete cascade,
  match_number int not null check (match_number between 1 and 999),
  red          int[] not null check (cardinality(red) = 3),           -- a place with no team yet is null
  blue         int[] not null check (cardinality(blue) = 3),
  notes        text not null default '' check (length(notes) <= 5000),
  saved_by     text,                                                  -- the part of the login's email before the @
  created_by uuid, created_at timestamptz not null default now(), updated_by uuid, updated_at timestamptz not null default now(),
  unique (for_team, event_key, match_number)
);
alter table public.match_plans enable row level security;
drop policy if exists "read" on public.match_plans;
create policy "read" on public.match_plans for select to authenticated
  using (for_team = (select public.pick_team()) and (select public.has_any_role()));
drop policy if exists "delete" on public.match_plans;
create policy "delete" on public.match_plans for delete to authenticated
  using (for_team = (select public.pick_team()) and (public.has_role('scout_lead') or public.has_role('strategy')));
revoke all on public.match_plans from anon, authenticated;
grant select, delete on public.match_plans to authenticated;
drop trigger if exists audit on public.match_plans;
create trigger audit after insert or update or delete on public.match_plans
  for each row execute function public.audit();

-- p_base: when the plan on screen was last saved (null: a new one). Answers {did: saved, conflict, row}
create or replace function public.save_match_plan(p_event text, p_match int, p_red int[], p_blue int[], p_notes text, p_base timestamptz)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare r public.match_plans; f int := public.pick_team(); did text := 'saved';
  who text := split_part(coalesce(auth.jwt() ->> 'email', ''), '@', 1);
begin
  if not (public.has_role('scout_lead') or public.has_role('strategy')) then
    raise exception 'Only scout lead, strategy and admin logins can save match plans';
  end if;
  if f is null then raise exception 'This login has no team number yet. Ask an admin to set it on User Admin'; end if;
  if not exists (select 1 from public.events where event_key = p_event) then raise exception 'There is no event %', p_event; end if;
  if p_match is null or p_match not between 1 and 999 then raise exception 'Enter a match number from 1 to 999'; end if;
  if cardinality(p_red) is distinct from 3 or cardinality(p_blue) is distinct from 3 then raise exception 'A plan has three teams on each side'; end if;
  if exists (select 1 from unnest(p_red || p_blue) t where t not between 1 and 99999) then raise exception 'That isn''t a team number'; end if;
  p_notes := btrim(coalesce(p_notes, ''));
  if length(p_notes) > 5000 then raise exception 'Notes can be up to 5,000 characters'; end if;
  perform pg_advisory_xact_lock(hashtext('match plan ' || f || ' ' || p_event));           -- one save at a time
  select * into r from public.match_plans where for_team = f and event_key = p_event and match_number = p_match;
  if r.id is null then
    insert into public.match_plans (for_team, event_key, match_number, red, blue, notes, saved_by, created_by, updated_by, updated_at)
    values (f, p_event, p_match, p_red, p_blue, p_notes, who, auth.uid(), auth.uid(), clock_timestamp()) returning * into r;
  elsif r.red is not distinct from p_red and r.blue is not distinct from p_blue and r.notes = p_notes then
    null;                                                                                  -- already the same
  elsif r.updated_at is not distinct from p_base then
    update public.match_plans set red = p_red, blue = p_blue, notes = p_notes, saved_by = who, updated_by = auth.uid(), updated_at = clock_timestamp()
     where id = r.id returning * into r;
  else
    did := 'conflict';
  end if;
  return jsonb_build_object('did', did, 'row', to_jsonb(r) - 'for_team' - 'created_by' - 'created_at' - 'updated_by');
end $$;
revoke all on function public.save_match_plan(text, int, int[], int[], text, timestamptz) from public, anon;
grant execute on function public.save_match_plan(text, int, int[], int[], text, timestamptz) to authenticated;
