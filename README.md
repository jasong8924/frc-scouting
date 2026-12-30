# FRC Scouting

Free, open-source scouting backend for FIRST Robotics Competition teams, from
Dawgma, FRC Team 1712.

Keep your existing scouting app. Scouts' devices show a QR code after each match; a
scout lead scans it with a QR scanner into the **Scan Station**, which uploads it
live over cellular to your team's own database.

- **Your data stays yours.** Each team uses its own free [Supabase](https://supabase.com)
  account. The app itself holds no data.
- **Works with bad venue signal.** Scans queue on the device and upload when the
  connection returns. Duplicate scans are ignored.
- **Roles and an audit log.** Scanners, viewers, scout leads, strategy and admins. Every edit and
  delete is recorded with who made it.
- **Any QR format.** You describe your CSV fields in a table; no code changes.
  Match and pit scouting can each have their own format (the database tells them
  apart on its own), and free-text notes with commas in them don't break anything.
- **Ready-made presets.** Using WatchDawg (Team 1712's app)? One paste and you're done.
- **Works offline.** Every page opens with no connection once it has been loaded online.
  Events, Statistics, Charts, Team Overview, Match Results, Match Planning and Picklist show the data last saved on the
  device, with an amber "Offline" line so nobody mistakes it for live data.
- **Strategy tools.** Match Planning lines up both alliances for any match; the Picklist
  is each team's own pick order for alliance selection, which only its strategy and admin logins can change.
- **Runs on any device.** The Scan Station works on a phone, tablet, PC or Mac with a QR code
  reader (a Bluetooth or USB scanner). Use cellular data so you don't depend on venue Wi-Fi.

## Get started

Follow [docs/SETUP.md](docs/SETUP.md) (about 30 minutes).

Your team needs its own free copy of the app: setup step 8 shows how to put one up on GitHub. The one at
**https://jasong8924.github.io/frc-scouting/** always connects to Dawgma's database. It's for Dawgma and the teams
that scout with us.

Scouts open `app/scout.html` at your copy's address on their phones to make QR codes.

## What's in here

| Path | What |
|---|---|
| `sql/install.sql` | Installs or upgrades the database. Safe to re-run. |
| `sql/presets/` | Ready-made field maps and stats views for known scouting apps |
| `app/index.html` | Start page: buttons to every page, who's signed in, saving data for offline use |
| `app/scout.html` | Scout a Match: makes WatchDawg 2026 match and pit QR codes on any phone or tablet (no login, works offline) |
| `app/qrcode.js` | QR code generator used by the Scout page (Kazuhiko Arase, MIT) |
| `app/scan.html` | Scan Station page |
| `app/stats.html` | Statistics: team rankings for an event (any team login, phone-friendly) |
| `app/charts.html` | Charts: team ranking bars and a scatter plot comparing all teams (any team login) |
| `app/events.html` | Events: dates, location and links to each event's teams and scoring (any login; admins edit) |
| `app/team.html` | Team Overview: one team's summary, pit scouting and every match |
| `app/match.html` | Match Results: what the scouts recorded in one match, six robots (any login) |
| `app/plan.html` | Match Planning: both alliances side by side, expected totals and pit facts |
| `app/picks.html` | Picklist: each team's own pick order for alliance selection (strategy and admin edit) |
| `app/picksync.js` | Keeps Picklist changes on the device and sends them when there's a connection |
| `app/teampick.js` | Type to find a team, in place of the long team lists on Team Overview, Statistics and Match Planning |
| `app/brand.css`, `app/fonts/` | The team's fonts, Norwester and Saira (both free under the SIL Open Font License), and the page title color. Other colors are set in each page; the dark mode ones are at the top of `theme.js` |
| `app/offline.js` | Shared by the data pages: saves what they read so they work offline (amber "showing data saved" line), or "No Data Available (Offline)" if nothing is saved |
| `app/sw.js` | Service worker: keeps every page on the device so the app opens with no connection |
| `app/teams.html` | Teams: every team, its events and the matches scouted at each (any login; admins edit names, schools, towns and notes) |
| `app/users.html` | User Admin: approve sign-ups, add logins, set passwords, give or remove roles (admin only) |
| `app/twofactor.html` | Two-factor sign-in for admins: set it up, enter the code, add or remove a phone |
| `app/password.html` | Password: choose one from an invite or reset email, or change your own (any login) |
| `app/data.html` | Advanced Settings: database exports, archive, device backup, server details, setup links |
| `app/roles.js` | Which tabs and pages each role sees (the database still enforces what each login can do) |
| `app/settings.html` | Old address: forwards to the start page (sign-in lives there now) |
| `app/fix.html` | Fix a Scan: scout leads remove, restore, count or move scans |
| `app/scantable.js` | The match and pit scan tables, with editing, shared by the Scan Station and Fix a Scan |
| `app/camera.js` | The Scan Station's camera: reads QR codes with the camera on a phone, tablet or computer; scanner, scout_lead and admin only |
| `app/camera.html` | Old address: forwards to the Scan Station |
| `app/jsqr.js` | QR code reader used by the camera where the device has none built in (jsQR, Apache 2.0) |
| `app/log.html` | Full activity log for a Scan Station device (filter, search, download) |
| `app/icons/`, `app/manifest.webmanifest` | Browser tab and Home Screen icon (WatchDawg bulldog) |
| `app/config.js` | Which database the website uses, so devices need no setup link. Counts only at the address written in it |
| `supabase/functions/accounts/` | Login service: sign-ups, new logins and passwords (setup step 4) |
| `android/` | WatchDawg, Team 1712's Android scouting app that makes the QR codes (open in Android Studio) |
| `docs/SETUP.md` | Team setup checklist |
| `docs/QR-FORMAT.md` | Mapping your QR fields |
| `CHANGELOG.md` | What changed in each version |

## Hosting your own copy

The app is static files. Deploy the `app/` folder to Netlify, GitHub Pages, or any web
host, and put your address, Supabase URL and publishable key in `app/config.js` so nobody
needs a setup link.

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
