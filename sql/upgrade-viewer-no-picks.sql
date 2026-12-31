-- The viewer role no longer sees the Picklist: only scout_lead (see), strategy and admin (see and change), each for its own team.
-- Safe to re-run.
drop policy if exists "read" on public.pick_list;
create policy "read" on public.pick_list for select to authenticated
  using (for_team = (select public.pick_team()) and (public.has_role('scout_lead') or public.has_role('strategy')));
