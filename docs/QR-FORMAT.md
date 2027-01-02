# Describing your QR format

> **Using our Scout a Match page?** Skip this page: run `sql/presets/watchdawg-2026.sql` instead.

The scan station stores every QR scan exactly as read. To turn it into columns, tell the
database what each comma-separated field means. You do this once per season, or whenever
your scouting app changes.

## Example

If your scouting app's QR code looks like:

```
12,1712,Amy,8,3,yes
```

Run this in the SQL Editor:

```sql
insert into scan_fields (format, position, name, data_type, label) values
  ('default', 1, 'match_number', 'int',    'Match'),
  ('default', 2, 'team_number',  'int',    'Team'),
  ('default', 3, 'scouter',      'text',   'Scouter'),
  ('default', 4, 'auto_points',  'number', 'Auto points'),
  ('default', 5, 'teleop_cycles','int',    'Teleop cycles'),
  ('default', 6, 'climbed',      'bool',   'Climbed');

select reparse_scans();   -- applies it to scans already uploaded
```

Rules:
- Always map `match_number` and `team_number`. The app relies on those two names.
- Map the scout's name as `scout_name` (or `scouter`). It's how the Scan Station tells a
  scout correcting their own sheet from a second scout watching the same robot.
- Names: lowercase letters, numbers and underscores, starting with a letter.
- Types: `int`, `number` (decimals), `bool` (accepts yes/no, true/false, 1/0, y/n), `text`.
- Values that don't fit the type become empty instead of breaking anything.
- `int` and `number` hold up to 9 digits before the decimal point. A longer one is left empty and the scan is marked
  suspect, because it usually means two numbers were read as one. Use `text` for something longer, like an ID.
- Fields you don't list are ignored but still kept in the raw scan.

## Checking it

```sql
select match_number, team_number, data from scans order by id desc limit 10;
```

`data` holds every field. To pull one out: `(data->>'auto_points')::numeric`.

## When your app changes next season

Keep last season's data intact by adding a new format instead of editing the old one:

```sql
insert into scan_fields (format, position, name, data_type) values
  ('2028', 1, 'match_number', 'int'),
  ('2028', 2, 'team_number',  'int');
  -- ...

update team_settings set active_format = '2028';   -- new scans use this from now on
```

## Free-text notes with commas

Fields are split on commas, so a comment like `fast, accurate` would normally shift
every field after it. Mark the comment field as **greedy** and the extra pieces are
joined back into it:

```sql
update scan_fields set greedy = true where format = 'default' and name = 'notes';
select reparse_scans();
```

Only one field per format can be greedy. This works as long as the rest of the line
has a fixed number of fields, which is true for almost every scouting app.

A greedy field won't swallow a second QR code: if the extra pieces include four or more
plain numbers, or there are eight or more extra pieces, the scan is flagged as `suspect`
("looks like two codes run together"), left out of stats, and never replaces another scan.

Empty fields and the text `null` (what Java apps often send for a blank note) are
stored as empty.

## Pit scouting

If your pit scouting QR code has a different layout, give it its own format. The
database then works out whether each scan is a match or pit scan on its own, by
checking which format the line fits: number and yes/no fields in the right places,
and the right number of fields. The more `int`, `number` and `bool` fields you map,
the more reliable this is.

```sql
insert into scan_fields (format, position, name, data_type, label) values
  ('pit', 1, 'team_number', 'int',    'Team'),
  ('pit', 2, 'weight_lbs',  'number', 'Weight'),
  ('pit', 3, 'drive_type',  'text',   'Drive');
  -- ...

update team_settings set pit_format = 'pit';
select redetect_kinds();   -- re-checks scans already uploaded
```

To check how a line would be classified: `select detect_kind('your,line,here');`

If you don't set `pit_format`, pit scans use the same format as match scans.

## Sharing your format

If you map a scouting app other teams use, consider adding it to `sql/presets/` so
they can install it with one paste.
