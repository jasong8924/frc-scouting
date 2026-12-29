-- Only admins can move a scan to another event. Run once in the SQL Editor (safe to re-run).
-- New databases already have this from install.sql.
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
  -- Moving a scan changes the stats at two events, so only an admin may (auth.uid() is null in the SQL Editor)
  if tg_op = 'UPDATE' and new.event_key is distinct from old.event_key
     and auth.uid() is not null and not public.has_role('admin') then
    raise exception 'Only an admin can move a scan to another event' using errcode = '42501';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end $$;
