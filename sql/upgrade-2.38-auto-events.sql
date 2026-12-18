-- Upgrade for an existing database (rev 2.38): a scan for a new event creates that event.
-- Before this, scans for an event typed on the Scan Station were saved, but the event was not
-- in the events table, so it never showed up in the event dropdowns.
create or replace function public.ensure_event()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if coalesce(btrim(new.event_key), '') <> '' then
    insert into public.events (event_key, name, start_date)
    values (new.event_key, new.event_key, current_date)
    on conflict (event_key) do nothing;
  end if;
  return new;
end $$;

drop trigger if exists ensure_event on public.scans_raw;
create trigger ensure_event before insert on public.scans_raw
  for each row execute function public.ensure_event();

-- Events that already have scans but no events row
insert into public.events (event_key, name, start_date)
select s.event_key, s.event_key, min(s.scanned_at)::date
from public.scans_raw s
where coalesce(btrim(s.event_key), '') <> ''
  and not exists (select 1 from public.events e where e.event_key = s.event_key)
group by s.event_key;
