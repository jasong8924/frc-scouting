-- DRAFT preset: WatchDawg 2027 (Scout a Match page). Run after install.sql. game_1 to game_8 get real names after kickoff.
-- The field order must match app/scout.html: change both together. The 2027 stats views are not written yet.
delete from public.scan_fields where format in ('watchdawg-2027', 'watchdawg-2027-pit');
insert into public.scan_fields (format, position, name, data_type, label, greedy, pattern) values
  ('watchdawg-2027',  1, 'code_type', 'text', 'Code type', false, '^M27$'),
  ('watchdawg-2027',  2, 'team_number', 'int', 'Team', false, null),
  ('watchdawg-2027',  3, 'match_number', 'int', 'Match', false, null),
  ('watchdawg-2027',  4, 'alliance', 'text', 'Alliance', false, '^(Red|Blue)$'),
  ('watchdawg-2027',  5, 'robot_position', 'int', 'Position', false, '^[123]$'),
  ('watchdawg-2027',  6, 'played_defense', 'bool', 'Played defense', false, null),
  ('watchdawg-2027',  7, 'was_defended', 'bool', 'Was defended', false, null),
  ('watchdawg-2027',  8, 'penalized', 'bool', 'Penalized', false, null),
  ('watchdawg-2027',  9, 'dead_bot', 'bool', 'Dead bot', false, null),
  ('watchdawg-2027', 10, 'dead_seconds', 'int', 'Dead time (sec)', false, null),
  ('watchdawg-2027', 11, 'game_1', 'int', 'Game field 1', false, null),
  ('watchdawg-2027', 12, 'game_2', 'int', 'Game field 2', false, null),
  ('watchdawg-2027', 13, 'game_3', 'int', 'Game field 3', false, null),
  ('watchdawg-2027', 14, 'game_4', 'int', 'Game field 4', false, null),
  ('watchdawg-2027', 15, 'game_5', 'int', 'Game field 5', false, null),
  ('watchdawg-2027', 16, 'game_6', 'int', 'Game field 6', false, null),
  ('watchdawg-2027', 17, 'game_7', 'int', 'Game field 7', false, null),
  ('watchdawg-2027', 18, 'game_8', 'int', 'Game field 8', false, null),
  ('watchdawg-2027', 19, 'notes', 'text', 'Notes', true, null),
  ('watchdawg-2027', 20, 'scout_name', 'text', 'Scout', false, null)
on conflict (format, position) do update set name = excluded.name, data_type = excluded.data_type,
  label = excluded.label, greedy = excluded.greedy, pattern = excluded.pattern;

insert into public.scan_fields (format, position, name, data_type, label, greedy, pattern) values
  ('watchdawg-2027-pit',  1, 'code_type', 'text', 'Code type', false, '^P27$'),
  ('watchdawg-2027-pit',  2, 'team_number', 'int', 'Team', false, null),
  ('watchdawg-2027-pit',  3, 'weight_lbs', 'number', 'Weight (lb)', false, null),
  ('watchdawg-2027-pit',  4, 'capacity', 'int', 'Capacity', false, null),
  ('watchdawg-2027-pit',  5, 'motor_type', 'text', 'Motor type', false, null),
  ('watchdawg-2027-pit',  6, 'drive_type', 'text', 'Drive type', false, null),
  ('watchdawg-2027-pit',  7, 'frame_length_in', 'number', 'Frame length (in)', false, null),
  ('watchdawg-2027-pit',  8, 'frame_width_in', 'number', 'Frame width (in)', false, null),
  ('watchdawg-2027-pit',  9, 'climb_locations', 'text', 'Climb', false, null),
  ('watchdawg-2027-pit', 10, 'movement', 'text', 'Trench/bump', false, null),
  ('watchdawg-2027-pit', 11, 'intake_method', 'text', 'Intake', false, null),
  ('watchdawg-2027-pit', 12, 'aim_location', 'text', 'Aim location', false, null),
  ('watchdawg-2027-pit', 13, 'auto_start', 'text', 'Auto start', false, null),
  ('watchdawg-2027-pit', 14, 'extra_notes', 'text', 'Extra notes', true, null),
  ('watchdawg-2027-pit', 15, 'robot_name', 'text', 'Robot name', false, null)
on conflict (format, position) do update set name = excluded.name, data_type = excluded.data_type,
  label = excluded.label, greedy = excluded.greedy, pattern = excluded.pattern;

update public.team_settings set active_format = 'watchdawg-2027', pit_format = 'watchdawg-2027-pit' where id = 1;
