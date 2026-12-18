-- Upgrade for an existing database (rev 2.37): the scanner role can now fix scans.
-- A scanner login can accept, remove, restore, edit and move scans (everything on the Fix a Scan page).
-- It still cannot archive an event or delete scans; those stay with scout leads and admins.
drop policy if exists "update" on public.scans_raw;
create policy "update" on public.scans_raw for update to authenticated
  using (public.has_role('scout_lead') or public.has_role('scanner'))
  with check (public.has_role('scout_lead') or public.has_role('scanner'));

create or replace function public.accept_scan(p_id bigint)
returns text language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is not null and not (public.has_role('scout_lead') or public.has_role('scanner')) then
    raise exception 'Only scout leads and scanners can accept scans';
  end if;
  update public.scans_raw set accepted = true, suspect = null where id = p_id;
  return 'Scan ' || p_id || ' accepted';
end $$;

create or replace function public.remove_scan(p_id bigint)
returns text language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is not null and not (public.has_role('scout_lead') or public.has_role('scanner')) then
    raise exception 'Only scout leads and scanners can remove scans';
  end if;
  update public.scans_raw set replaced_by = p_id where id = p_id;
  return 'Scan ' || p_id || ' removed from stats';
end $$;

create or replace function public.restore_scan(p_id bigint)
returns text language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is not null and not (public.has_role('scout_lead') or public.has_role('scanner')) then
    raise exception 'Only scout leads and scanners can restore scans';
  end if;
  update public.scans_raw set replaced_by = null where id = p_id;
  return 'Scan ' || p_id || ' restored';
end $$;

create or replace function public.edit_scan(p_id bigint, p_raw text)
returns bigint language plpgsql security definer set search_path = ''
as $$
declare
  o public.scans_raw;
  new_id bigint;
begin
  if auth.uid() is not null and not (public.has_role('scout_lead') or public.has_role('scanner')) then
    raise exception 'Only scout leads and scanners can edit scans';
  end if;
  select * into o from public.scans_raw where id = p_id;
  if not found then raise exception 'Scan % not found', p_id; end if;
  p_raw := btrim(coalesce(p_raw, ''));
  if p_raw = '' then raise exception 'The edited scan is empty'; end if;
  if p_raw = o.raw then raise exception 'Nothing changed'; end if;
  begin
    insert into public.scans_raw (raw, event_key, station, client_ts, kind, format, edited_from)
    values (p_raw, o.event_key, o.station, o.client_ts, o.kind, o.format, o.id)
    returning id into new_id;
  exception when unique_violation then
    raise exception 'A scan with exactly these values is already saved for this event';
  end;
  update public.scans_raw set replaced_by = new_id where id = o.id;
  return new_id;
end $$;
