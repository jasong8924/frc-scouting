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
