-- Upgrade for an existing database: add the 'scanner' role (rev 2.33).
-- A scanner login can add scans and read the stats, but cannot edit, remove or archive scans.
-- Run STEP 1 on its own first and let it finish, then run STEP 2 (a new enum value can't be used in the same run).

-- STEP 1
alter type public.app_role add value if not exists 'scanner';

-- STEP 2
drop policy if exists "insert" on public.scans_raw;
create policy "insert" on public.scans_raw for insert to authenticated
  with check (public.has_role('scout_lead') or public.has_role('scanner'));

-- STEP 3 (after the app is on rev 2.33): give the scanning tablet's login the scanner role,
-- and the team lead's login scout_lead. Example (replace the emails):
--   select public.grant_role('scanstation@example.com', 'scanner');
--   select public.revoke_role('scanstation@example.com', 'scout_lead');
--   select public.grant_role('lead@example.com', 'scout_lead');
--   select public.revoke_role('lead@example.com', 'viewer');
