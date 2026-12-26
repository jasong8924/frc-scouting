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
