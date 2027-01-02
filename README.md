# WatchDawg FRC Scouting App

The free scouting app for FIRST Robotics Competition teams, from Dawgma, FRC Team 1712, Lower Merion HS, Ardmore, PA.

Scouts record each robot's match on their phones, then show the QR codes to the team's Lead Scout at the end of each
match. One **Scan Station** scans the codes into the database, and the website turns them into rankings, charts, match
plans and more. The data can then be viewed inside the app on dedicated pages. On the 2027 side,
match results and statistics are open to everyone; the rest needs a login.

## Two ways to use it

| | **Scout with Us** | **Run Your Own** |
|---|---|---|
| **Best for** | Teams that want shared data with no setup | Teams that want a private database, or use their own scouting app |
| **Who** | Teams in the FIRST Mid-Atlantic (FMA) region to start. Logins are approved by Dawgma mentors | Any team, anywhere |
| **Setup** | A team mentor signs up | About 30 minutes, with free Supabase and GitHub accounts |
| **Database** | Dawgma's, shared by the group | Your own |
| **Who sees your scans** | Anyone can see the stats (2027 side). Scout names and comments: only the group's teams, with a login | Only your team, and anyone you invite |
| **Your picklist** | Only your team sees your picklists. To be honest, Dawgma's admins can get to all the data in the database, but we respect other teams' privacy and don't look at their picklists | Only your team |
| **QR codes** | Our Scout a Match page | Any format, editable when you set it up |
| **Cost** | Free | Free |
| **Start here** | **[Scout with Us](docs/SCOUT-WITH-US.md)** | **[Team setup guide](docs/SETUP.md)** |

**Where we're headed:** we're starting with the FIRST Mid-Atlantic region, so we can make it work well and test it on a
real season. We plan to scout all the events in FMA and then share all that data with other FIRST teams. We plan to open
Scout with Us to more regions in the future, but if you want to host your own version of the app, we're more than happy
to provide support.

## What it does

- **Works with bad venue signal.** Scans wait on the device and upload when the connection returns. Duplicate scans are
  ignored. You can still open the pages with no signal: each device keeps a copy of the last data it loaded. An amber
  "Offline" line at the top shows when that copy was saved, so you know you're not looking at live numbers.
- **Nothing to download.** It's a web app (PWA): open the link in a browser on any phone, tablet or computer, with no need
  for the app store. Add it to the Home Screen and it opens like any other app.
- **Scan with what you have.** Use the camera on a phone, tablet or computer, or a Bluetooth or USB 2D barcode scanner.
  Use cellular data on a phone or tablet if you can, so you don't depend on venue Wi-Fi.
- **Match and pit scouting.** The Scan Station tells the QR codes apart on its own.
- **Stats.** Rankings, charts, one-page team overviews, and all six robots from any match.
- **Open stats.** On the 2027 side, anyone can see the rankings, charts and match results with no login. Scout names and
  comments need one.
- **Strategy tools.** Match Planning lines up both alliances. The Picklist is each team's own pick order for alliance
  selection, and it's private to your team.
- **Roles and an audit log.** Each login sees and changes only what its role allows. Every edit and delete is recorded
  with who made it. Admins need two-factor authentication to sign in.

## Links

- **The website:** https://jasong8924.github.io/frc-scouting/ (which always uses Dawgma's database, for Dawgma and the teams
  that scout with us)
- **Make QR codes:** https://jasong8924.github.io/frc-scouting/app/scout.html (no login required)
- **How to use each page:** the [Quick Tour](https://jasong8924.github.io/frc-scouting/app/help.html), also linked at the bottom of the
  main page

## What's in the zip package

| Path | What |
|---|---|
| `sql/install.sql` | Installs or upgrades the database. Safe to re-run. |
| `tests/regions/` | Permission checks for every role and region, on a throwaway local database |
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
| `app/plan.html` | Match Planning: both alliances side by side, expected totals and pit facts. 2027 side: saved plans with notes |
| `app/picks.html` | Picklist: each team's own pick order for alliance selection (scout lead, strategy and admin edit) |
| `app/picksync.js` | Keeps Picklist changes on the device and sends them when there's a connection |
| `app/teampick.js` | Type to find a team, in place of the long team lists on Team Overview, Statistics and Match Planning |
| `app/brand.css`, `app/fonts/` | The team's fonts, Norwester and Saira (both free under the SIL Open Font License), and the page title color. Other colors are set in each page; the dark mode ones are at the top of `theme.js` |
| `app/offline.js` | Shared by the data pages: saves what they read so they work offline (amber "showing data saved" line), or "No Data Available (Offline)" if nothing is saved |
| `app/sw.js` | Service worker: keeps every page on the device so the app opens with no connection |
| `app/teams.html` | Teams: every team, its events and the matches scouted at each (any login; admins edit names, schools, towns and notes) |
| `app/users.html` | User Admin: approve sign-ups, add logins, set passwords, give or remove roles (admin only) |
| `app/twofactor.html` | Two-factor sign-in for admins: set it up, enter the code, add or remove an authenticator |
| `app/password.html` | Password: choose one from an invite or reset email, or change your own (any login) |
| `app/data.html` | Advanced Settings: database exports, archive, device backup, server details, setup links |
| `app/roles.js` | Which tabs and pages each role sees (the database still enforces what each login can do) |
| `app/settings.html` | Old address: forwards to the start page (sign-in lives there now) |
| `app/fix.html` | Fix a Scan: scout leads remove, restore, count or move scans |
| `app/duplicates.html` | Duplicate Scans: robots scanned more than once in a match, side by side, with a way to remove the wrong one (admin only) |
| `app/scantable.js` | The match and pit scan tables, with editing, shared by the Scan Station and Fix a Scan |
| `app/camera.js` | The Scan Station's camera: reads QR codes with the camera on a phone, tablet or computer; scanner, scout_lead and admin only |
| `app/camera.html` | Old address: forwards to the Scan Station |
| `app/supabase.js` | Connects the pages to the database: supabase-js 2.120.0, unmodified (Supabase, MIT; license in `app/supabase-LICENSE.txt`) |
| `app/jsqr.js` | QR code reader used by the camera where the device has none built in (jsQR, Apache 2.0) |
| `app/log.html` | Full activity log for a Scan Station device (filter, search, download) |
| `app/icons/`, `app/manifest.webmanifest` | Browser tab and Home Screen icon (WatchDawg bulldog) |
| `app/config.js` | Which database the website uses, so devices need no setup link. Counts only at the address written in it |
| `supabase/functions/accounts/` | Login service: sign-ups, new logins and passwords (setup step 4) |
| `docs/SCOUT-WITH-US.md` | Scout with Us: how a team joins and what it shares |
| `docs/SETUP.md` | Run Your Own: team setup guide |
| `docs/QR-FORMAT.md` | Mapping your QR fields |
| `CHANGELOG.md` | What changed in each version |

## Hosting your own copy

[Setup step 8](docs/SETUP.md) shows how to do this free on GitHub. The app is a set of static files, so any other web host
works too: deploy the `app/` folder and put your address, Supabase URL and publishable key in `app/config.js` so nobody
will need a setup link.

## Security is advised

- Only ever put the **publishable/anon** key in the app. Never the `secret` or
  `service_role` key.
- Turn off public sign-ups in Supabase (setup step 3).
- Access is enforced by row-level security in the database, not by the app.
- The Supabase library is kept in the app (`app/supabase.js`) at an exact version, with an integrity hash.

**Maintainers of the hosted copy:** everyone with access to this repo or the hosting
account must use two-factor authentication. Protect the `main` branch and require a
review before merging, because code merged here runs in the browser of everyone who uses our website.

## License for the use of this app

MIT: free to use, change and share. Provided as-is, with no warranty. A team that runs its own copy is responsible for
its own Supabase account and data.
