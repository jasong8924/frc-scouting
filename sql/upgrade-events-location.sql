-- Events: where the event is held (shown on the Events page)
alter table public.events add column if not exists location text;
