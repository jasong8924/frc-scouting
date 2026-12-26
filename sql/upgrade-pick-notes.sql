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
