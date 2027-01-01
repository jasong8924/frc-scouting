# Run Your Own: team setup guide

This sets up your own copy of the app with your own private database. If you'd rather share data and install nothing,
see [Scout with Us](SCOUT-WITH-US.md).

About 30 minutes. You need a computer, a mentor's email, a free GitHub account, and your scouting app's QR format.

Your team's data lives in **your own** free Supabase account. Dawgma and other teams can't see it, unless you give them a
login.

## 1. Create a Supabase project

1. Go to [supabase.com](https://supabase.com) and sign up with a team or mentor email
   (not a student's personal email).
2. Create an organization named after your team, on the **Free** plan.
3. Create a project. Pick the region closest to you. Save the database password in a
   password manager.

## 2. Install the database

1. Open **SQL Editor** > **New query**.
2. Paste all of [`sql/install.sql`](../sql/install.sql) and click **Run**.
3. It should end with `Install complete. Schema version 2`.

Re-running it later is safe. That's also how you install updates.

## 3. Turn off public sign-ups

**Authentication** > **Sign In / Providers** > turn off **Allow new users to sign up** > **Save**.

Do not skip this. Your app's publishable key is public, so with sign-ups on, anyone
could create an account. (The app's own **Sign Up** button still works: those logins can't see
anything until an admin approves them.)

## 4. Create your users

**Install the login service** (lets admins add logins, and other teams sign up, inside the app):

1. **Edge Functions** > **Deploy a new function** > **Via Editor**. Name it exactly `accounts`.
2. Replace the sample code with all of
   [`supabase/functions/accounts/index.ts`](../supabase/functions/accounts/index.ts) and deploy.
3. In the function's settings, turn **Verify JWT** off. (People signing up have no login yet; the
   function checks admins itself.)
4. **Optional: let the app send email.** It can then email the sign-up link for you, and tell you when someone signs up.
   Under **Edge Functions** > **Secrets**, add these for a mailbox made just for the app:

   | Name | Value |
   |---|---|
   | `SMTP_HOST` | Your mail server's name |
   | `SMTP_PORT` | `465`, or another port your server takes. Supabase blocks 25 and 587. The connection is always encrypted |
   | `SMTP_USER`, `SMTP_PASS` | The mailbox's login and password |
   | `SMTP_FROM` | The sender's address, if it's different from `SMTP_USER` |
   | `SMTP_NAME` | The sender's name (WatchDawg Scouting App if you leave it out) |
   | `ADMIN_EMAIL` | Who is told about new sign-ups, and gets the replies |
   | `APP_URL` | Your app's address, ending in `/app/` |

   An existing database also needs `sql/upgrade-app-email.sql`, and the `accounts` function deployed again.

**Create your own login:** **Authentication** > **Users** > **Add user** > **Create new user**.
Tick **Auto Confirm User**. This is the only login you make in Supabase. After step 6 makes it an
admin, add the rest in the app: start page > **User Admin** > **Add a login**. New passwords are
set there too.

Create:
- **Yourself** (and a second mentor). Your Supabase dashboard login is not an app user.
- **A shared team login** for viewing stats, e.g. `scouting@yourteam.org`.
- **Individual logins** for scout leads, so the audit log shows who did what.
- **A strategy login** for whoever runs alliance selection, e.g. `strategy@yourteam.org`.
  Don't give the strategy role to the shared login, or everyone with that password can
  change the Picklist.

## 4b. Email (optional): invites and password resets

Skip this if admins will set everyone's password on **User Admin**. Signed-in people can change their
own password (start page > **Change Password**) without it.

**The templates below are a manual step.** `install.sql` and app updates don't touch them, so paste them into
the Supabase dashboard yourself. You need the sign-up link for `CODE`, so finish steps 6 and 8 and sign in to the app first.

1. **Authentication** > **Emails** > **SMTP Settings**: enter your own mail server. Do this before the templates: on
   the Free plan, projects created since June 3, 2026 can't edit them while using Supabase's built-in email.
2. **Authentication** > **URL Configuration**: set **Site URL** to your app's address, ending in `/app/`.
3. **Authentication** > **Emails** > **Templates**: in **Invite user** and **Reset password**, replace the
   link `{{ .ConfirmationURL }}` with the ones below. Use your app's address, and for `CODE` the text after
   `connect=` in your sign-up link (**User Admin** > **Add a login** > **They Sign Up**). If your `app/config.js` is
   filled in, that link has no code: leave `connect=CODE&` (or `?connect=CODE`) out of the templates.

   - Invite user: `https://YOUR-APP/app/password.html#type=invite&connect=CODE&token_hash={{ .TokenHash }}&email={{ .Email }}`
   - Reset password: `https://YOUR-APP/app/password.html#type=recovery&connect=CODE&token_hash={{ .TokenHash }}&email={{ .Email }}`

   The email at the end lets the page show whose login it is. Say it in the message too, for example:
   `This is for the scouting login {{ .Email }}.`

Someone invited from Supabase has no role, so they see no data until an admin gives them one on **User Admin**.

If someone never got their email, open **User Admin** and click **Email a password link** under their login.
It sends the **Reset password** email, and using the link also confirms the address. It works for a forgotten
password too.

**Email the app link** (also on **User Admin**, and part of **Add Login and Email the Link** when you add one) tells someone their login is ready and sends
them the app's address, without changing their password. It's also how you tell someone who signed up that they're approved. It uses the **Magic link** email, so replace that template first:

- Subject: `Your scouting app login is ready`
- Body (`CODE` is the same as above):

```html
<h2>Your scouting app login is ready</h2>
<p>Open this link on the phone, tablet or computer you will use.</p>
<p><a href="https://YOUR-APP/app/index.html?connect=CODE">Open the scouting app</a></p>
<p>Then sign in as <strong>{{ .Email }}</strong> with your password. If you don't know it, tap <strong>Forgot password?</strong></p>
```

After this, **Send magic link** in the Supabase dashboard sends the same email.

## 4c. Two-factor sign-in for admins (2FA)

Admin logins need a 6-digit code from an authenticator app (Microsoft Authenticator, Google Authenticator, Apple
Passwords or any other) as well as a password. It's free. Other roles sign in with just a password. The database
enforces it: an admin's password alone opens nothing, even outside the app.

1. In Supabase, check that **Authentication** > **Multi-Factor** has the authenticator app (TOTP) option turned on.
   It is by default.
2. The first time an admin signs in, the app walks them through setting it up. Give each admin their own login.
   Someone who is given the admin role later is asked the next time they open the app.
3. Have at least two admins. If one loses their phone, the other opens **User Admin** and taps **Reset 2FA** on their
   login. Call them first, and have them set it up again right away. An admin can also add a backup phone.
4. Turn on 2FA for your Supabase dashboard account too (your account settings > **Security**). Anyone who gets into
   the dashboard can get past everything in the app.

**Every admin locked out?** In the Supabase **SQL Editor**, clear one login's phones, then sign in and set it up again:

```sql
delete from auth.mfa_factors where user_id = (select id from auth.users where email = 'mentor@yourteam.org');
```

An existing database needs `sql/upgrade-admin-2fa.sql`, then `sql/upgrade-require-admin-2fa.sql` once every admin has
set up 2FA, and the `accounts` login service deployed again. `sql/undo-require-admin-2fa.sql` makes it optional again.

## 5. Give everyone roles

| Role | Who | Can |
|---|---|---|
| `scanner` | The scanning device's login | Scan Station, everything a viewer sees, and **Fix a Scan**. Adds scans and cleans them up as it goes (edit, remove, restore). Cannot move a scan to another event, archive an event or delete scans |
| `viewer` | Shared read-only login | See Statistics, Team Overview, Match Results and Match Planning (read-only; no Picklist or Scan Station) |
| `scout_lead` | The scouting team lead | Statistics, Team Overview, Match Planning, Picklist (see and edit), **Fix a Scan** (remove, restore, edit values) and **Advanced Settings** (exports, archive, server, setup links). Can also run the **Scan Station** when the scanning person isn't available |
| `strategy` | Strategy team | Everything a viewer can, plus see and edit the Picklist |
| `admin` | Mentors | Everything, including events, users, setup and moving a scan to another event |

One person can hold several roles.

## 6. Set up your team

In a new SQL Editor query (change the values):

```sql
select setup_team(1712, 'Dawgma', 'mentor@yourteam.org');      -- makes this user admin
select * from list_roles();                                       -- check
```

Then put up your copy of the app (step 8), sign in, and add everyone else under **User Admin**. In SQL, roles can also be
changed with `select grant_role('email', 'scout_lead');` and `select revoke_role('email', 'scout_lead');`

## 7. Describe your QR format

**Using our Scout a Match page** (`app/scout.html`)**?** Paste all of [`sql/presets/watchdawg-2026.sql`](../sql/presets/watchdawg-2026.sql)
into a new SQL Editor query and click **Run**. It sets up both the match and pit QR
codes and adds these views:

| View | What |
|---|---|
| `watchdawg_matches` | Every match scan as columns |
| `watchdawg_team_summary` | Per-team medians, maxes and frequencies (replaces the Excel stats sheet) |
| `watchdawg_team_summary_all` | The same stats with one row per team over every event (test events left out), for **All competitions** |
| `watchdawg_pit` | Latest pit scan for each team |

**Any other app:** see [QR-FORMAT.md](QR-FORMAT.md).

## 7b. Add your events

Add each competition you'll attend, with its dates. Scan stations show these in a list, so nobody has to type the event key (typos split an
event in two). Use The Blue Alliance's event code as the key, e.g. `2027paphi`.

```sql
insert into events (event_key, name, start_date, end_date) values
  ('2027paphi', 'Hatboro-Horsham', '2027-03-05', '2027-03-07'),
  ('2027pawch', 'Westtown',        '2027-03-19', '2027-03-21');
```

**Post each event's team list ahead of time.** On the **Events** page an admin taps **Post team list**
and pastes the team numbers, or the whole team list from FIRST's event page. The Scan Station then warns when a
scan's team isn't at the event (for example 986 instead of 9986), so it can be fixed or rescanned
on the spot. An event with no list isn't checked. In SQL:
`select set_event_teams('2027paphi', array[103, 272, 1712]);`

There is no single "current" event, because two or more can be on the same weekend. The dates decide
which events are marked **This weekend**, and each scanning login has its own event:

- **It picks one** (the default). The start page asks which event you're at when you sign in, and every page,
  the Scan Station included, opens on it. The Scan Station asks again the first time it's opened each day, with this weekend's events first. **Change** at the top switches it. An
  event that isn't on this weekend asks to confirm. When none is on, it lists the coming events, so
  any of them can be used for practice. Clear those practice scans out before the season starts.
- **Or an admin ties it to one event** (User Admin page, **Scans at**). It can't pick another. Use
  this for partner teams.

### Letting other teams sign up

This lets other teams scout into your database, the way Dawgma's [Scout with Us](SCOUT-WITH-US.md) group works.

1. **User Admin** > **Add a login** > **They Sign Up**: enter their email and tap **Email the Sign-Up Link**.
   The app sends it for you once email is set up (step 4). Until then, your own email app opens with a plain message. Or use
   **Copy Link** and send it yourself.
2. They enter their team number, name, email and a password, and confirm they are an adult mentor or coach (the wording
   and time are saved with the request). Until you approve them they can't see
   or change anything.
3. The **User Admin** button on the start page shows how many are waiting. Open it, pick a role
   (it starts on `viewer`; a partner team that scans needs `scanner`) and which event they scan at, and tap **Approve**. Their page
   opens up on its own within about 20 seconds.
4. Tap **Email the App Link**. It emails them that their login is ready, with the link to the app (the **Magic link** email
   from step 4b). The same button stays on their login in the list, as **Email the app link**.

New sign-ups don't send you any email, so check **User Admin** now and then. Their email addresses aren't checked: approve
only people you recognize. **Decline** deletes the login, and that email can sign up again later.
**Disable** (on a sign-up, or on any login in the list) blocks it instead: it can't sign in or see any
data, and its email can't sign up again. Its scans stay, and **Enable** puts it back as it was.
**Delete account** (on any login but your own) removes it for good. Its scans stay, but that email can sign up again.

Changing a role asks first. Giving or taking away **admin** (or adding, disabling, enabling or deleting an admin)
takes two steps: type the login's email, then a last yes.

**Add a note** on any login or sign-up keeps a reminder about it, such as a team number that doesn't match
what they signed up with. Only admins see notes.

### Two events on the same weekend, or partner teams scanning for you

Your own Scan Stations pick their event on the page, so two of them can be at two events. For a
partner team, give the event its own login so it can't scan anywhere else:

1. Create a login for the event (step 4), for example `scan-2027njfla@yourteam.org`, and give it
   only the `scanner` role.
2. On the start page open **User Admin**, find the login, and set **Scans at** to that event.
3. Sign in with it on the device going to that event, while online.

That login always scans to its own event, and can only add or fix scans there. It can see scans and stats from every event, but not any Picklist or team notes. Partner
scouts must make their QR codes with the same scouting app and format as yours.

## 8. Put up your copy of the app and connect your devices

The app at `jasong8924.github.io/frc-scouting` always connects to Dawgma's database, so another team needs its own
copy. On GitHub it's free:

1. Open the [frc-scouting repo](https://github.com/jasong8924/frc-scouting) and click **Fork**.
2. In your fork, open **Settings** > **Pages**. Choose **Deploy from a branch**, branch **main**, folder **/ (root)**,
   and **Save**. After a minute or two it shows your address, such as `https://yourteam.github.io/frc-scouting/`.
3. In Supabase, open **Project Settings** > **API Keys** and copy the **Project URL** and the **publishable** key.
   Never use the `secret` or `service_role` key.
4. In your fork, edit `app/config.js`: set `SITE` to your address (keep the `/` at the end), and `url` and `key` to the
   two values from Supabase. Commit the change.

Devices then need only your address: open it and sign in. To update later, click **Sync fork** and keep your own
`app/config.js`.

**Without `app/config.js`** (it's empty, or `SITE` doesn't match your address), the start page shows a **Server** box
and each device has to be connected:

1. In Supabase: **Project Settings** > **API Keys**. Copy the **Project URL** and the
   **publishable** (or anon) key. Never use the `secret` or `service_role` key.
2. Open the app's start page, open **Server**, paste both and tap **Save Server**. (Once signed in as a scout lead or admin, they live under **Advanced Settings**.)
   Under **Setup Link**, check the address other devices will use (your web address, or a
   PC's network address like `http://192.168.1.31:8000/`, never `localhost`), then tap
   **Copy Setup Link** (or **Email It**). On a plain `http://` address the browser won't copy,
   so the link is shown on screen to copy by hand.
3. Send that link to your team. Opening it fills in the server details on any device.
   It contains no password.
4. Each person signs in with their own email and password.

### Setting up the scan station

The scan station can be a phone, tablet, PC or Mac, as long as it can read QR codes: with its own
camera (tap **Scan With Device Camera**), or with a Bluetooth or USB scanner that types into the page like a keyboard.

1. Open your app's address (or the setup link, if you use one) on the scan station and sign in with the scanning
   login (the `scanner` role).
2. On a phone or tablet, add the app to the Home Screen; on a PC or Mac, bookmark it.
   Always open the Scan Station from there. This keeps scans saved on the device if the
   connection drops.
   - **iPhone or iPad:** use **Safari** (not Chrome), tap **Share** > **Add to Home Screen**.
     This also stops iOS from clearing saved scans.
   - **Other phones and tablets:** use the browser menu > **Add to Home screen** (or **Install app**).
3. Using a scanner instead of the camera? Connect it by Bluetooth or USB. Most scanners act as a keyboard and need their
   "Enter after scan" (CR suffix) setting turned on; see the scanner's manual.
4. The first time it opens, the Scan Station asks for a **station name** (such as "Team 1712 iPad").
   It can't save scans without one. To change it later, tap **Change** next to it. The event being scanned always shows at the top
   of the screen (amber if none is set). Tap **Change** to pick another.
5. Use cellular data or a hotspot if you can: venue Wi-Fi is often unreliable or blocked.

### Using it at an event

- Just scan. The Scan Station tells match and pit codes apart on its own.
- **Green** = match scan saved. **Purple** = pit scan saved. **Orange** = updated an
  earlier scan. **Amber** = already scanned, discarded, or saved as suspect. **Red** = error.
- **Each scan pops up its team number** in large type, with a sound: a high beep = match saved, two rising
  beeps = pit saved, a low buzz = duplicate or not saved, a falling tone = a question is waiting on the screen.
  Browsers block sound until the page has been tapped or a key pressed, so tap the page once after opening it.
  Check the volume, and on an iPad or iPhone turn silent mode off. The **Sound** button at the top turns it off or on.
- Check the top of the screen: green **Signed in: (email)** means scans upload. Red
  **NOT SIGNED IN** means scans are kept on the device and held. At the next sign-in you're
  asked whether to upload or discard them (useful if they were test scans).
  Scan stations should use the **scanner** login. Scout leads and admins can scan too; **viewer** and
  **strategy** logins can't open the Scan Station.
- **Pending** counts scans waiting for a connection. They upload on their own.
- Tap **Online** in the top bar to switch to **Offline (manual)**, e.g. on a weak signal
  that keeps timing out. Scans stay on the device (status box turns blue) until you tap it
  again, then everything waiting uploads.
- The two lines under the status bar show what this device has done since the last
  **Start fresh**, and what the database holds for the event being scanned from all devices
  (refreshed after each upload and every minute).
- **Same robot scanned again** (same event, team and match):
  - **Same scout:** treated as a correction. The new scan replaces the old one
    automatically and the screen shows **Updated** in orange.
  - **Different scout:** a box asks **Replace**, **Keep Both** (their numbers are
    averaged, so the match still counts once) or **Discard New**. You can keep scanning
    while it's open; those scans wait their turn.
  - **Pit scans:** the newest always wins.
  - Replaced scans are never deleted, only left out of the stats.
- **Correcting a scan:** have the scout fix it in their app and scan the new QR code. Pit
  scans and same-scout match scans replace the old one automatically. If the **team or match
  number** itself was wrong, the corrected scan is added as new: tap the
  wrong one on the **Log File Editing** tab (or in **Fix a Scan**) and tap **Remove from stats**.
- **All scans at the event:** the Scan Station has two tabs, **Scanner** and **Log File Editing**.
  The scanner keeps working on both. The tables on **Log File Editing** list every match and
  pit scan from every device, the same as **Fix a Scan**. Filter by team, match, type, status or
  any text, and tap a column to sort. New scans from other devices appear within about 30 seconds.
  Scans not uploaded yet say **Waiting**. Offline, it shows the last list this device had.
- **See or edit a scan's fields:** tap a scan in the tables, tap **Edit values**, change the
  values and tap **Save changes**. The same place has **Remove from stats**, **Restore**,
  and **Count it**, plus **Move to event** for admins. A scan still waiting to upload is changed before
  it goes; an uploaded scan is saved again as the edited version, and the original stays on
  record, marked replaced (Fix a Scan can restore it). Editing an uploaded scan needs a connection.
- **A scan that looks wrong** (too few fields, two codes read as one, or extra pieces
  ending in an empty field): a box says why before anything is saved. **Discard** and scan
  the code again, or **Save Anyway** to keep it for the record. Either way it never replaces
  a good scan, and a saved one is left out of stats until it is accepted in **Fix a Scan**.
- **Activity log** (at the bottom of the **Log File Editing** tab) shows everything this device has done, with
  filters and search, and can download it.
- start page > **Advanced Settings** > **Download Backup** saves every scan made on the device as a CSV file.
  Do this at the end of each day.

## 9. Test before your first event

1. On the scan station, sign in with the scanning login.
2. Scan a real match QR code from your scouting app (it should flash green) and a pit
   QR code (it should flash purple). Each shows the team number.
3. In Supabase, run `select * from scans order by id desc limit 5;` and check the columns
   look right.
4. Delete test rows in **Table Editor** > `scans_raw` when you're done.

## Statistics and strategy pages

The start page groups these pages under one button each. Tabs at the top of the page switch between the ones in a group,
and every page has these four buttons at the top right. **Home**, the first button in that row (a house on a phone), goes back to the rest.
Logins that can scan (`scanner`, `scout_lead`, `admin`) also get a **Scan Station** button next to it (**Scan** on a phone, where **Events & Teams** shortens to **Events**):

| Button | Pages |
|---|---|
| **Events & Teams** | Events, Teams |
| **Team Stats** | Team Overview, Statistics, Charts |
| **Match Results** | (one page) |
| **Strategy** | Match Planning, Picklist |

After signing in, everyone picks the event they're at. The start page shows it as **Your event**, with a **Change** button.
Pick another event on any page and the others follow, so moving from Match Planning to Statistics stays on the same
event. That never changes where scans are saved, and going back to the start page returns to your event.

**Statistics** (under **Team Stats**) shows a
rankings table for your event: tap a column to sort, or tap **All teams** and type a number or name to find one.
Any team login can see it, including the shared viewer login, so send the app's address to the
drive team's phones. It refreshes every minute.

**Team Overview** (under **Team Stats**, or tap a team on the rankings) shows one team at an event:
its summary and rank, its latest pit scouting, and every match scanned for it. The address
(`team.html?event=...&team=...`) can be bookmarked or shared with the drive team.

The table shows the view your preset names in `team_settings.stats_view` (WatchDawg:
`watchdawg_team_summary`). Teams with their own app can point it at any view that has
`event_key` and `team_number` columns (the matches view also needs `match_number`):
`update team_settings set stats_view = 'my_summary', matches_view = 'my_matches', pit_view = 'my_pit';`
For **All competitions**, also make a view with the same name plus `_all`: one row per team, with an
optional `last_event` column (the event a tapped team opens at).

**Teams** (under **Events & Teams**, any login) lists every team with its school and town. Tap one to see each event it's on the team
list for or was scanned at, and the matches your scouts recorded there, with links to them. Pick an event at the top to see
only its teams. Admins get an **Edit** button for names, schools, towns and notes; only admins see the notes here.
An existing database needs `sql/upgrade-team-events.sql`.

**Regions** (admins only) let one database hold several FIRST districts. It starts with one, FMA, and while only one is on,
the app looks the same to everyone else. The **Regions** box on User Admin adds regions and turns them on or off. Set an
event's region on the Events page and a team's on the Teams page; a login's region is its team's. Scanner and scout lead
logins can scan only in their own region, unless an admin ties them to an event elsewhere. Give the world championship
**No region**: then only admins, and logins tied to it, can scan there. An existing database needs `sql/upgrade-regions.sql`.

**Match Results** (start page, any team login) shows what the scouts recorded in one match, all
six robots. For an event on this weekend it opens on the match scanned most recently.

**Match Planning** (under **Strategy**) puts both alliances side by side. Pick a scanned match to fill
in the six teams, or tap a slot and type a number or name (every team scouted at the event) for
an upcoming match. It shows an expected total for each alliance (each robot's medians added up),
every stat with the best and worst of the six marked, the chance at least one robot on each
alliance does each yes/no task, and pit facts. The address can be shared, so one person can set
up the next match and send it to the drive team. Use it before every match you play. Every role can open it.

On the 2027 side you can also **save plans**: type the match number and your notes, and tap **Save Plan**. It keeps
the six teams and the notes, one plan per match, and your team opens them from the list. Scout lead, strategy and admin
logins save and change them; viewer and scanner logins read them. Each team sees only its own. Saving needs a connection.
Database: `sql/test-2027-plans.sql`.

**Without a login** (optional, 2027 side): Events, Teams, Team Overview, Statistics, Charts and Match Results can be open to
everyone, without scout names or comments. Run `sql/test-2027-public.sql` and set `publicStats` to `true` in `app/config.js`.
Leave both alone to keep every page behind a login.

**Picklist** (under **Strategy**) is your team's pick order for alliance selection, shared by your team's scout lead,
strategy and admin logins, who can all change it. Viewer and scanner logins can't see it.
(An existing database needs `sql/upgrade-scout-lead-picks.sql` for scout leads to change it.)
Each team has its own: a login sees only the picklist of its team number (**User Admin**), so partner
teams can't see yours or each other's. A login with no team number sees no picklist until an admin gives it one.
Give a partner login the `strategy` role to let it make one.
**Add All Scouted Teams** starts it in Rankings order, and teams stay in that order; mark them
**Avail**, **Taken** or **Rejected**, and add notes. To write your own order, type it under
**Our Lists** at the side: **New List**, **Save List** and **Delete List**, as many lists per event as
you like. Checking the box next to a team adds its number to the open list; **Hide Not Selected**
shows only those teams. Changes reach other devices within 20 seconds. On selection day, have one
person mark picks as they happen and turn on **Hide Taken**.

## Using it offline

Venue Wi-Fi is often missing or blocked, so every page is kept on the device once it has been
opened online, and the app opens with no connection at all.

- **Before you go:** on each device, sign in, open the start page while online and tap
  **Save now**. A progress bar shows each page being saved; it takes about 20 seconds.
  After that, the start page saves again in the background at most every 10 minutes while
  online, and shows **Saved for offline: (time)** once every page is saved. Keep the start page
  open until then. If it says **Not finished saving for offline use**, leave it open: it carries on.
- **Before an event:** on each device, sign in, open the start page and tap **Save now**. Wait for
  "Saved for offline use".
- **When offline:** Events, Statistics, Charts, Team Overview, Match Results, Match Planning and Picklist show the saved copy
  under an amber line, **Offline: showing data saved (time)**. Picklist changes are kept on
  the device and upload when the connection is back. Other changes, and **Fix a Scan**, need a connection. Pages reload with
  fresh data on their own when the connection returns.
- The Scan Station always works offline: scans wait on the device and upload later.
- Open the app from the Home Screen icon (on an iPad, added from Safari). Signing out (or signing in as someone else)
  on the start page clears that device's saved data.

## After every event

On the start page, open **Advanced Settings** and tap **Export This Event**. It downloads every scan
from the database (all devices) as a CSV file with one column per field. Keep these files
somewhere safe: free Supabase projects don't come with automatic backups.
**Export All Events** downloads everything at once.

Exports hold scans only. To keep the picklist, open **Picklist**, choose the event and tap
**Download Picklist**. The file has every team's order, status, notes and overall
numbers, plus every saved list in Our Lists. Both also stay in the database unless the event is deleted.

### Archive the event

Fix any wrong scans first (**Fix a Scan**). Then, on **Advanced Settings**, pick the event and tap
**Archive This Event** (scout lead or admin; a login tied to one event can archive only that one). It copies every approved scan (counted in the
stats: not replaced, removed or suspect) into the permanent `scan_history` table, and records
when and how many. Archiving the same event again refreshes just that event, so a late fix can
be archived again. **Export Archive (All Events)** downloads the whole history as a CSV.
Safety: if an event's scans were ever deleted from `scans_raw`, archiving it again is refused,
so its existing archive can't be wiped by accident.

In SQL: `select archive_event('2027paphi');`

## Starting over after testing

1. In Supabase, run `truncate table scans_raw restart identity;` (deletes **all** scans).
2. On each Scan Station device: start page > **Advanced Settings** > **Start Fresh On This Device**.

## Before every event

Free Supabase projects **pause after about a week of no activity**. Open your dashboard a
day or two before each event and restore the project if it's paused.

## Troubleshooting

| Message | Fix |
|---|---|
| `permission denied for table` | Re-run `install.sql`. |
| `new row violates row-level security` | That user doesn't have the right role. See step 6. |
| `Invalid login credentials` | Wrong email or password, or the user wasn't created. |
| `Library failed to load` | No internet on first load. Scans are kept; reload once online. |
| `Offline: saving didn't finish on this device` | The start page was closed before the save finished. Connect, open it and wait for **Saved for offline**. |
| `Offline: no data saved on this device yet` | Connect, open the start page signed in, and tap **Save now**. |
| `Could not load stats: TypeError: Load failed` (iPad, offline) | Data saved by rev 2.28 that Safari can't read. Update to 2.29 or later, go online, open the start page and tap **Save now**. |
| A page still looks like the old version | The device kept the old copy. Reload once while online, or add `?v=` and any number to the address. |
| All columns empty in `scans` | Your field map is missing or wrong. See QR-FORMAT.md. |
| `column "kind" does not exist` (or `dup_action`, `replaced_by`) | The database is older than the app. Re-run `install.sql`. |
| Need to undo a replace | `select restore_scan(123);` puts scan 123 back into the stats. Or use **Fix a Scan**. |
| A scan has the wrong team or match number | On **Fix a Scan**, find it and tap **Remove from stats**, then scan the corrected QR code. |
| Scans went to the wrong event | Sign in as an admin. On **Fix a Scan**, pick the event they're under and use **Move to event** on each. |
| Check for robots scanned twice in a match | `select * from scan_conflicts;` |
| Find scans that look wrong (short, run together, garbled) | `select id, suspect, raw from scans where suspect is not null;` They're left out of stats. If one is actually fine: `select accept_scan(123);` |
| Pit scan saved as a match scan (or the reverse) | Rare: usually a badly damaged scan. Fix it with `update scans_raw set kind = 'pit', format = null where id = ...;` (it re-parses on its own). After changing a field map, `select redetect_kinds();` re-checks every scan. |
