# WatchDawg Android scouting app

Team 1712's match and pit scouting app for Android, copied from
[Dawgma-1712/Watchdawg-2026](https://github.com/Dawgma-1712/Watchdawg-2026) (MIT, see `LICENSE.md`).
After each match it shows a QR code that the Scan Station reads.

Open this `android` folder in Android Studio to build it. The original README is in
`README-original.md`.

## QR formats

The field order matches the WatchDawg preset in `sql/presets/`. Don't change it without
updating `scan_fields` (see `docs/QR-FORMAT.md`).

- **Match** (`watchdawg-2026`, 16 fields): team, match, auto climb, auto fuel, played defense,
  was defended, passed fuel, teleop fuel, climb L1, L2, L3, penalized, dead bot,
  alliance (0 red, 1 blue), notes, scout name
- **Pit** (`watchdawg-2026-pit`, 14 fields): team, weight, capacity, motor, drive, length, width,
  climb, trench/bump, intake, aim location, auto start, extra notes, robot name

## Changes from the Dawgma copy

- Commas and line breaks in text boxes are replaced, so notes can't shift fields
- A match QR code needs team #, match # and Red/Blue picked first (before, no pick meant red)
- Save File now writes the CSV, and it holds the same line as the QR code
- Teleop -5 button fixed (any count under 10 went to 0)
- New Match clears everything, including defense, alliance and notes
- Pit scouting: pressing Save twice no longer doubles the climb and auto-start text; team # required
- The "Leave" checkbox id renamed to AutoClimbCheckBox (it records auto climb)

Not yet built or tested on a device after these changes.
