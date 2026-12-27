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
