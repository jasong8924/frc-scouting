# FRC Scouting

Free, open-source scouting backend for FIRST Robotics Competition teams, from
Dawgma, FRC Team 1712.

Keep your existing scouting app. Scouts' devices show a QR code after each match; a
scout lead scans it with a Bluetooth scanner into the **Scan Station**, which uploads it
live over cellular to your team's own database.

- **Your data stays yours.** Each team uses its own free [Supabase](https://supabase.com)
  account. The hosted app holds no data.
- **Works with bad venue signal.** Scans queue on the device and upload when the
  connection returns. Duplicate scans are ignored.
- **Roles and an audit log.** Viewers, scout leads, strategy and admins. Every edit and
  delete is recorded with who made it.
- **Any QR format.** You describe your CSV fields in a table; no code changes.
  Match and pit scouting can each have their own format (the database tells them
  apart on its own), and free-text notes with commas in them don't break anything.
- **Ready-made presets.** Using WatchDawg (Team 1712's app)? One paste and you're done.
- **Built for an iPad.** Add the Scan Station to the Home Screen, pair a Bluetooth
  scanner, and use a cellular iPad so you don't depend on venue Wi-Fi.

## Get started

Follow [docs/SETUP.md](docs/SETUP.md) (about 20 minutes).

Use the hosted app at **APP_URL_TBD**, or host your own copy (below).

## What's in here

| Path | What |
|---|---|
| `sql/install.sql` | Installs or upgrades the database. Safe to re-run. |
| `sql/presets/` | Ready-made field maps and stats views for known scouting apps |
| `app/scan.html` | Scan Station page |
| `app/stats.html` | Statistics: team rankings for an event (any team login, phone-friendly) |
| `app/team.html` | Team Overview: one team's summary, pit scouting and every match |
| `app/offline.js` | Shared by the data pages: saves what they read so they work offline (amber "showing data saved" line), or "No Data Available (Offline)" if nothing is saved |
| `app/sw.js` | Service worker: keeps every page on the device so the app opens with no connection |
| `app/data.html` | Data & Backups: database exports, device backup, start fresh |
| `app/settings.html` | Settings: sign in or out, server details, setup links for other devices |
| `app/fix.html` | Fix a Scan: scout leads remove, restore, count or move scans |
| `app/log.html` | Full activity log for a Scan Station device (filter, search, download) |
| `app/config.js` | Optional server details for self-hosted copies |
| `docs/SETUP.md` | Team setup checklist |
| `docs/QR-FORMAT.md` | Mapping your QR fields |
| `CHANGELOG.md` | What changed in each version |

## Hosting your own copy

The app is static files. Deploy the `app/` folder to Netlify, GitHub Pages, or any web
host, and optionally fill in `app/config.js`.

## Security

- Only ever put the **publishable/anon** key in the app. Never the `secret` or
  `service_role` key.
- Turn off public sign-ups in Supabase (setup step 3).
- Access is enforced by row-level security in the database, not by the app.
- The Supabase library is pinned to an exact version with an integrity hash.

**Maintainers of the hosted copy:** everyone with access to this repo or the hosting
account must use two-factor authentication. Protect the `main` branch and require a
review before merging, because code merged here runs in every team's browser.

## License

MIT. Provided as-is, with no warranty. Each team is responsible for its own Supabase
account and data.
