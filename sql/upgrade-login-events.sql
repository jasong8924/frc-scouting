-- ---------- Tie a login to one event (two or more events on the same weekend) ----------
-- An admin sets it on the User Admin page. The Scan Station then uses that event instead of the
-- current one, and the login can only add or change scans at that event. It can still read every
-- event. A login with no event set follows the current event, as before. Safe to re-run.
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

-- The event this login is tied to (null = none: follow the current event). Admins are never tied.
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
    return p_email || ' now follows the current event';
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
