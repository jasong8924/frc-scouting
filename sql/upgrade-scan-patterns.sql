-- A field can say what it must look like, as a pattern. A code type (M27, P27) tells match, pit and last year's codes
-- apart for certain. Formats with no patterns work exactly as before. Safe to re-run.
alter table public.scan_fields add column if not exists pattern text;

create or replace function public.scan_fit(p_raw text, p_format text)
returns int language plpgsql stable set search_path = ''
as $$
declare
  parts  text[] := string_to_array(p_raw, ',');
  n      int    := coalesce(array_length(parts, 1), 0);
  maxpos int; gpos int; extra int := 0; score int := 0;
  f record; v text;
begin
  select max(position), max(position) filter (where greedy)
    into maxpos, gpos from public.scan_fields where format = p_format;
  if maxpos is null then return -1000; end if;                       -- format not set up
  if n < maxpos then score := score - 20; end if;                     -- too short (flat, so content decides)
  if n > maxpos then
    if gpos is null then score := score - 5 * (n - maxpos);           -- too long
    else extra := n - maxpos; end if;
  end if;
  for f in select position, data_type from public.scan_fields
           where format = p_format and data_type <> 'text' loop
    v := btrim(parts[f.position + case when gpos is not null and f.position > gpos then extra else 0 end]);
    continue when v is null or v = '';
    if (f.data_type = 'int'    and v ~ '^-?\d+$')
    or (f.data_type = 'number' and v ~ '^-?(\d+\.?\d*|\.\d+)$')
    or (f.data_type = 'bool'   and lower(v) in ('1','0','true','false','t','f','yes','no','y','n')) then
      score := score + 1;
    else
      score := score - 10;
    end if;
  end loop;
  -- a field that must look a certain way, such as the code type
  for f in select position, pattern from public.scan_fields where format = p_format and pattern is not null loop
    if coalesce(btrim(parts[f.position + case when gpos is not null and f.position > gpos then extra else 0 end]), '') !~ f.pattern then
      score := score - 50;
    end if;
  end loop;
  return score;
end $$;

create or replace function public.scan_suspect(p_raw text, p_format text)
returns text language plpgsql stable set search_path = ''
as $$
declare
  parts  text[] := string_to_array(p_raw, ',');
  n      int    := coalesce(array_length(parts, 1), 0);
  maxpos int; gpos int; extra int; nums int := 0; i int;
  f record; v text;
begin
  select max(position), max(position) filter (where greedy)
    into maxpos, gpos from public.scan_fields where format = p_format;
  if maxpos is null then return null; end if;
  for f in select position, pattern, coalesce(label, name) as label from public.scan_fields
            where format = p_format and pattern is not null order by position loop
    v := coalesce(btrim(parts[f.position + case when gpos is not null and f.position > gpos then greatest(n - maxpos, 0) else 0 end]), '');
    if v !~ f.pattern then return 'has the wrong ' || lower(f.label) || ' ("' || v || '")'; end if;
  end loop;
  if n = maxpos then return null; end if;
  if n < maxpos then
    return 'is short (' || n || ' of ' || maxpos || ' fields)';
  end if;
  extra := n - maxpos;
  if gpos is null then
    return 'has ' || n || ' fields, expected ' || maxpos;
  end if;
  if btrim(parts[n]) = '' then                     -- extra text, then a trailing comma
    return 'has extra pieces and an empty last field (' || n || ' fields, expected ' || maxpos || ')';
  end if;
  for i in gpos + 1 .. gpos + extra loop        -- the pieces the free-text field absorbed
    if btrim(parts[i]) ~ '^-?\d+(\.\d+)?$' then nums := nums + 1; end if;
  end loop;
  if nums >= 4 or extra >= 8 then
    return 'looks like two codes run together (' || n || ' fields, expected ' || maxpos || ')';
  end if;
  return null;
end $$;
