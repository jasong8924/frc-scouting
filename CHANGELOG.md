# Changelog

## Scan Station page revisions

The revision number shows at the bottom of every page (start, Scan Station, log, Statistics,
Team Overview), and all pages always carry the same number. Changes are
grouped: a new number is assigned only when a batch of changes is released, and the footer
is updated to match.

| Rev | Date | Change |
|---|---|---|
| Not yet numbered | 2027-01-02 | **2027 Scan Station**: the **Check a QR Code** tab lists the field names, in order, before you scan. Values fill in when you scan a code. |
| Not yet numbered | 2027-01-02 | **2027 Scan Station**: **Check a QR Code** is a third tab here instead of a button on the main page. It shows every field in a code and saves nothing. After a reload the page opens on a tab that saves. |
| Not yet numbered | 2027-01-02 | **Main page**: the **Duplicate Scans** button is below **User Admin**. |
| Not yet numbered | 2027-01-01 | **Database**: scanner, scout lead and admin logins can write a scan's code, event, station and time, and nothing else. The values read from the code, and whether it's suspect, accepted or replaced, change only through the app's own buttons. An existing database needs `sql/upgrade-scan-checks.sql`. |
| Not yet numbered | 2027-01-01 | **Scan Station** and **Check a QR Code**: a number of 10 digits or more makes a scan suspect, and it is left empty so it can't stop the Statistics page. |
| Not yet numbered | 2027-01-01 | **Database**: a scanner or scout lead login with no region can't add scans at all until an admin sets its team or event, and every scan they add needs an event. |
| Not yet numbered | 2027-01-01 | **All pages**: data saved for offline use belongs to the login that saved it, and is cleared when another login signs in on any page. |
| Not yet numbered | 2027-01-01 | **Duplicate Scans**: the remove and undo messages give the scan number, scout, match and team. |
| Not yet numbered | 2027-01-01 | **Duplicate Scans**: each match shows the robot's alliance in color, Red or Blue, with its position on the 2027 side. If the scouts disagree, it says so and shows the color each one picked. Differences are marked in yellow. |
| 2.86 | 2027-01-01 | **Duplicate Scans**: a new page for admins, opened from the main page. It lists every robot with more than one counted scan in the same match, with the scans side by side and the differences marked. Remove takes one out of the stats, and Undo puts it back. |
| 2.86 | 2027-01-01 | **User Admin**: **Email the Sign-Up Link** sends the maroon message straight from the app, with no copying and pasting. Admins only, with a limit, and each one is in the audit log. Needs the mail settings in the setup guide (step 4) and `sql/upgrade-app-email.sql`; without them it opens your own email app. |
| 2.86 | 2027-01-01 | **Sign-ups**: when someone asks for a login, the app emails the admins. |
| 2.86 | 2027-01-01 | **Database**: a Region Admin can reset passwords for other logins in its own region. |
| 2.86 | 2027-01-01 | **User Admin**: the sign-up email calls the app the WatchDawg Scouting App, made by Dawgma, with a new header and sign-off. |
| 2.85 | 2027-01-01 | **User Admin**: admins get a **Regions** box: each region with its teams, events and logins, a way to add one, and buttons to turn one on or off. Only FMA is on, so everyone else sees the same app as before. |
| 2.85 | 2027-01-01 | **Events** and **Teams**: admins can set an event's or a team's region on its edit form. An event with no region is for the world championship: only admins, and logins tied to it, can scan there. Teams with no region say so. |
| 2.85 | 2027-01-01 | **Database**: events have a region, and a login's region is its team's. Scanner and scout lead logins can scan only in their own region, unless tied to an event elsewhere. Picklists and match plans still work at any event. Needs `sql/upgrade-regions.sql`. |
| 2.85 | 2027-01-01 | **Database**: a new **Region Admin** can manage one region's logins, events, team lists and teams, with 2FA required, but can't make admins, change settings or delete anything for good. Its screens aren't built yet, so nobody has it. |
| 2.85 | 2027-01-01 | `tests/regions/`: over 1,100 permission checks, run on a throwaway database on your own computer. |
| 2.84 | 2027-01-01 | **2027**: the tab, the tag on each page, page titles and footers say **2027** instead of **2027 (Test)**, and the note at the top is just "2027 App: Work in Progress". |
| 2.84 | 2027-01-01 | **2027 (Test)**: the **Scan Station** is locked to scanner, scout lead and admin logins again, the same as 2026. The database enforces it too: viewer and strategy logins can see 2027 scans but not add or change them. An existing database needs `sql/test-2027.sql` run again. |
| 2.84 | 2027-01-01 | **All pages**: a **Scan Station** button next to **Home** in the top row, for logins that can scan (scanner, scout lead, admin). It says **Scan** on a phone, where **Events & Teams** shortens to **Events** to make room, and opens the Scan Station for the season you're in. |
| 2.84 | 2027-01-01 | **User Admin**: **Add a login** and **Sign-up link for other teams** are one dropdown with two tabs, **I'll Set It Up** and **They Sign Up**. |
| 2.84 | 2027-01-01 | **User Admin**: **Email the Sign-Up Link** first shows a box saying the message is copied and has to be pasted into the email that opens. |
| 2.84 | 2027-01-01 | **User Admin**: the sign-up email's subject is "Sign up for the WatchDawg Scouting App", and its header and button stay readable when Outlook drops text colors on paste. |
| 2.84 | 2027-01-01 | **User Admin**: **Email that they're approved** is gone. **Email the app link** does both jobs, right after you approve someone or any time later: it's sent by the app in the team's design, with nothing to paste. Needs the new **Magic link** template (setup guide, step 4b). |
| 2.84 | 2027-01-01 | **User Admin**: **Email the Sign-Up Link** copies a formatted maroon message with the logo and a **Sign Up** button, to paste into the email that opens. If the browser can't copy it, the plain message opens as before. |
| 2.84 | 2027-01-01 | **2027 (Test)**: on the main page, the sign-in box is one slim line with **Sign In** and **Sign Up** buttons. The form opens when you tap one. The **Sign in** link on the public pages goes straight to the form. |
| 2.84 | 2027-01-01 | **2027 (Test)**: Events, Teams, Team Overview, Statistics, Charts and Match Results say **Practice data** at the top. `PRACTICE` in `app/season.js` turns it off when real scans go in. |
| 2.83 | 2027-01-01 | **2027 (Test)**: **stats with no login**. Events, Teams, Team Overview, Statistics, Charts and Match Results open for anyone on the 2027 side, live. Scout names, comments, Match Planning and the Picklist still need a login, and the database gives the public nothing else. `publicStats` in `app/config.js` turns it on or off. Database: `sql/test-2027-public.sql` |
| 2.83 | 2027-01-01 | **2027 (Test)**: **saved match plans**. Match Planning has a match number, notes and **Save Plan**, and a list of your team's saved plans. Scout lead, strategy and admin save them; viewer and scanner read them. If someone else changed the plan first, it asks before replacing theirs. Each team sees only its own. Database: `sql/test-2027-plans.sql` |
| 2.83 | 2027-01-01 | **Picklist**: **scout lead** logins can change their own team's Picklist and Our Lists, not just look. Database: `sql/upgrade-scout-lead-picks.sql` |
| 2.83 | 2027-01-01 | **Match Planning** is open to **scanner** logins too, so every role has it. |
| 2.83 | 2027-01-01 | **Statistics** and **Charts** stop refreshing while their tab is hidden. **Team Overview** shows **Fix this team's scans** only to logins that can fix them. |
| 2.83 | 2027-01-01 | **User Admin**: **Delete account** says "forever", and that the login's scans and their team's picklists stay. |
| 2.83 | 2027-01-01 | **Two-Factor Sign-In**: **Add Another Phone** is now **Add Another Authenticator**. |
| 2.82 | 2027-01-01 | **User Admin**: **Add a note** opens its box under the login's links, which all stay in place, and the cursor stays in the note instead of jumping to the Find box. |
| 2.82 | 2027-01-01 | **User Admin**: new wording for **Email that they're approved**. It is the same for every role. |
| 2.82 | 2027-01-01 | **User Admin**: making, adding or removing an admin shows a warning sign and a stronger warning. The boxes for disabling, enabling and deleting a login say "they" instead of "it". |
| 2.82 | 2027-01-01 | **Advanced Settings**: on our website, **Copy Setup Link**, **Share** and **Email It** give the short app address instead of the long link with the database details. Copies at other addresses still get the long one, since they need it. |
| 2.81 | 2026-12-31 | **2027 (Test)**: Scout a Match 2027 no longer has the **Check the code** box at the bottom. **Check a QR Code** on the main page still reads codes. |
| 2.81 | 2026-12-31 | **Log File Editing**, **Fix a Scan**: the edit form uses the full width again. It could squeeze into one narrow column when the list had loaded before its tab was opened. Notes now have their own row at the bottom. |
| 2.81 | 2026-12-31 | **All pages**: the Supabase library is kept in the app instead of loading from jsDelivr. Same version (2.120.0), still checked by its hash. |
| 2.80 | 2026-12-31 | **Roles**: **viewer** logins no longer see the Picklist, only the stats and Match Planning. Scout leads can still see their own team's, and strategy and admin can change it. Database: `sql/upgrade-viewer-no-picks.sql` |
| 2.80 | 2026-12-31 | **User Admin**: the team number in **Add a login** starts blank, and approving a sign-up starts on **viewer** too. |
| 2.80 | 2026-12-31 | **User Admin**: **Add a login** starts on **viewer** instead of scanner, and goes back to viewer after each login is added. |
| 2.79 | 2026-12-31 | **2027 (Test)**: the 2027 side now has everything the 2026 side does: sign-in, sign-up and your event on the main page, Events & Teams, Team Stats, Match Results, Strategy, Fix a Scan, exports and offline saving. They are the same pages, reading the 2027 tables, with a **2027 (Test)** tag at the top. New: **Dead bot %** and **Time dead %** (the share of its match time a robot was dead). The eight game variables are placeholders until kickoff. Files: `app/season.js`, `sql/test-2027-stats.sql` |
| 2.79 | 2026-12-31 | **2027 (Test)**: **User Admin** and **Advanced Settings** are on the 2027 main page too, for the same logins as on the 2026 one. Their Home button goes back to the main page you came from. |
| 2.79 | 2026-12-31 | **2027 (Test)**: a **Dark mode** switch on the 2027 main page. It is the same setting as on the 2026 one. |
| 2.79 | 2026-12-31 | **2027 (Test)**: a working 2027 Scan Station, the same as the 2026 one but with its own table, so 2027 and 2026 scans never mix. Any signed-in login with a role can use it for now. **Check a QR Code** shows every field with the camera or a scanner, and needs no login. Database: `sql/test-2027.sql` |
| 2.79 | 2026-12-31 | **2027 (Test)**: a 2026 / 2027 switch on the main page. The 2027 side has its own main page with Scout a Match 2027 (20-field QR codes, Red or Blue with a position, and a dead bot timer) and a test Scan Station that saves nothing. The 2026 pages are unchanged |
| 2.79 | 2026-12-31 | **Scout a Match**: the name box asks for a first name and last initial, and phones no longer offer to fill in a full name, since other teams can see scouts' names |
| 2.78 | 2026-12-31 | **User Admin**: a login with no team number now belongs to no team, so it can't see any picklist, lists or team notes until an admin sets one. Before, it counted as the database's own team. Logins that already had none were given our number, and admins still count as ours. Database: `sql/upgrade-no-team-default.sql` |
| 2.78 | 2026-12-31 | **Permissions**: only an admin can permanently delete scans (the app never had a button for it). A scout lead tied to one event can archive only that event. App logins no longer hold the right to empty whole tables. Database: `sql/upgrade-lockdown.sql` |
| 2.78 | 2026-12-30 | **Scan Station**: the station name is locked. It shows as text, and **Change** opens a box to edit it, so it can't be typed over by accident. |
| 2.78 | 2026-12-30 | **Scan Station**: the Online and Sound buttons no longer stretch tall on a wide screen. |
| 2.78 | 2026-12-30 | **Log File Editing**: **Station** is now the last column, right after the scan date. |
| 2.78 | 2026-12-30 | **Log File Editing**: the event's dates show next to its name. |
| 2.78 | 2026-12-30 | **Docs**: the README now explains the two ways to use the app, Scout with Us (shared database, FMA region first) and Run Your Own (private copy). New page: `docs/SCOUT-WITH-US.md`. |
| 2.78 | 2026-12-30 | **User Admin**: after you approve a sign-up, **Email Them They're Approved** opens your email app with the message written. The button stays on their login too. |
| 2.77 | 2026-12-30 | **Events**: Add an event is folded up at the bottom of the page. Tap it to open it. |
| 2.77 | 2026-12-30 | **Team Overview**: the rank no longer follows a Matches sort on Statistics, which could put every team at #1. It uses median teleop fuel instead, also when Statistics is sorted by a column where high is bad. Ties are marked. |
| 2.77 | 2026-12-30 | **Scan Station**: the camera button says **Scan With Device Camera**, since it works on phones, tablets and computers. It is no longer the full width of the page. |
| 2.77 | 2026-12-30 | **Scan Station**: the event's dates show under its name. |
| 2.77 | 2026-12-30 | **Scan Station**: the station name is a plain box on the page, not inside a fold-out. Enter saves it. |
| 2.77 | 2026-12-30 | **Log File Editing**: a **Station** column shows which Scan Station each scan came from. Sort by it, or type a station name in the search box. |
| 2.76 | 2026-12-30 | **Team Stats** and **Strategy**: one **Event** list above the tabs, for every page in the group. Opening Team Overview no longer switches Statistics and Charts off **All competitions**. |
| 2.76 | 2026-12-30 | **Scan Station**: the phone camera is no longer marked "test". |
| 2.76 | 2026-12-30 | **Team Overview**: the team list shows only teams at the picked event: those on its posted team list, plus any scanned there |
| 2.76 | 2026-12-30 | **Scan Station**: shows the event's full name with its code, instead of only the code. So does **Move to event** when editing a scan |
| 2.76 | 2026-12-30 | **Team Stats**: Team Overview is the first tab, and the page the Team Stats button opens |
| 2.76 | 2026-12-30 | Start page: even spacing between the buttons, with one wider gap above User Admin and Advanced Settings |
| 2.76 | 2026-12-30 | **User Admin**: **Sign-up link for other teams** has a box for their email address. **Email the Sign-Up Link** opens your email app with the message written, ready to send. The link shows below it |
| 2.76 | 2026-12-30 | **Team number beside the account type** (Team 5895 - scout_lead), on the start page and in the "Signed in" line of every page that has one. All of those lines now show the role too |
| 2.76 | 2026-12-30 | **User Admin**: **Add Login and Email the Link** does both in one tap. **Add Without Emailing** is beside it, for shared logins with no real mailbox. If the email fails, the login is still added and a button offers to try again |
| 2.76 | 2026-12-30 | **User Admin**: making or removing an admin takes two steps: type the login's email, then a last yes. The same goes for adding a login as admin, and for disabling, enabling or deleting an admin. Every other role change asks once first (before, one tap changed it) |
| 2.76 | 2026-12-30 | **User Admin**: **Delete account** on every login but your own, after a warning. The login, its roles and its note are gone for good; its scans stay, and its email can sign up again (**Disable** stops that). The audit log records who deleted it. Database: `sql/upgrade-delete-login.sql`; Edge Function `accounts` updated |
| 2.76 | 2026-12-30 | **User Admin**: the search box finds logins by team number too, both the login's team and the team its owner signed up with |
| 2.75 | 2026-12-29 | **User Admin**: after you add a login, a button offers to email its owner the link to the app. The email never has the password. It's the same email as **Email the app link** under each login. |
| 2.75 | 2026-12-29 | **iPhone and iPad, from the Home Screen**: every page starts about 0.1" lower, clear of the hazy strip iOS puts under its status bar. **Camera on an iPhone**: switching between the Scan Station's two tabs no longer changes the page's address, which makes iPhones take the camera away from Home Screen apps. |
| 2.74 | 2026-12-29 | **Home is a button** in the row at the top of every page, instead of a text link. On a phone it shows as a house. **Dark mode is a switch** at the bottom of the start page. **Scout a Match** has the light, outlined look of the admin buttons, to set it apart from the rest. **Events and Teams** have maroon names and a maroon edge on each item; completed events stay gray. A long event name no longer pushes the event picker off the side of a phone (Teams, Statistics, Charts, Team Overview, Match Results and Match Planning). |
| 2.73 | 2026-12-29 | **Dark mode is black**, with maroon buttons and outlines, on every page. **Log File Editing shows the event's full name** along with its code. **Picklist**: "Total fuel" now says "Median fuel per match", which is what it always was (median auto plus median teleop). The number is the same. |
| 2.72 | 2026-12-29 | **The Scan Station has two tabs**: Scanner, and Log File Editing with every scan at the event. The scanner works on both. **Team colors and fonts**: every page uses the maroons and grays from the 2026 Dawgma style guide, with Norwester for page titles and Saira for everything else. The fonts are saved for offline use. The cream background and the bulldog stay. **Dark mode is maroon** instead of brown, with Dark Gray boxes to type in. **Look up a team by typing**: the team lists on Team Overview, Statistics and Match Planning open a search box; type part of a number or a name. **Plainer titles**: Statistics, Charts and the Scan Station no longer put the team's number and name in their titles, and the start page is titled **WatchDawg FRC Scouting App**. **Fewer buttons**: the start page groups Events and Teams under **Events & Teams**; Statistics, Charts and Team Overview under **Team Stats**; Match Planning and Picklist under **Strategy**. Tabs at the top of each page switch between the pages in its group, and every page has buttons for the four groups. **Teams page for everyone**: Edit Teams is now **Teams**, open to every login from the start page and tabs, and saved for offline use. Tap a team for the events it attended or has coming up, and the matches scouted at each, with links. Filter by event. Only admins can edit, and only they see notes. Database: `sql/upgrade-team-events.sql` |
| 2.71 | 2026-12-29 | **2FA is required for admins**: the database gives an admin login no access until it has signed in with a code. An admin who hasn't set it up is taken to the setup page. The last phone on a login can't be removed; add the new one first. Other roles are unchanged. Database: `sql/upgrade-require-admin-2fa.sql` (`sql/undo-require-admin-2fa.sql` reverses it); Edge Function `accounts` updated |
| 2.70 | 2026-12-29 | **One event for every page**: the start page asks which event you're at when you sign in and shows it as **Your event**, with **Change**. Statistics, Charts, Team Overview, Match Results, Match Planning, Picklist, Fix a Scan, Advanced Settings and the Scan Station all open on it. Before, most pages each remembered their own. Picking another event on a page carries to the other pages, but never changes where scans are saved; the start page goes back to your event |
| 2.69 | 2026-12-29 | **Two-factor sign-in for admins** (optional for now): **Set Up 2FA** on the start page adds a 6-digit code from an authenticator app, asked at sign-in and when changing the password. User Admin shows which admins have it and can reset it after a lost phone. Other roles are unchanged. Database: `sql/upgrade-admin-2fa.sql`; Edge Function `accounts` updated (both applied to the live project) |
| 2.68 | 2026-12-28 | Dark mode: dropdowns, text boxes and plain buttons now match, the red and blue alliance dots keep their color, and going back to a page opened before the switch shows it in the right colors |
| 2.68 | 2026-12-28 | Scan Station event list: when no event is on this weekend, it lists the coming events instead of the test event. Test events moved under **Show other events**. A device set to an event that has been removed asks for a new one |
| 2.67 | 2026-12-28 | **Quick Tour**: a short how-to for each job, from the bottom of the start page |
| 2.67 | 2026-12-28 | **Dark mode**: turn it on or off at the bottom of the start page. Each device keeps its own choice |
| 2.67 | 2026-12-28 | Moving a scan to another event is now for admins only, on the Scan Station and Fix a Scan, because it changes the stats at both events. The database refuses it from any other login too. Existing databases: run `sql/upgrade-move-admin.sql` |
| 2.67 | 2026-12-28 | The **Server** box is gone from the start page on this website, which already knows its database. Advanced Settings still shows the server, but it can't be changed there (no **Save Server** button). Both still work as before on a copy with no server in `app/config.js`, and on a device a setup link pointed at a different database |
| 2.67 | 2026-12-28 | Fix a Scan button removed from the start page and the tabs, now that the Scan Station shows and edits every scan. The page is still there: Team Overview's "Fix this team's scans" link opens it |
| 2.66 | 2026-12-28 | Scan Station: every scan pops up its team number in large type, wherever the page is scrolled, with a sound: a high beep when it is saved, two rising beeps for a pit scan, a low buzz when it is a duplicate or not saved, and a falling tone when a question needs an answer. The **Sound** button at the top turns the sound off and on for that device |
| 2.66 | 2026-12-28 | Scan Station: shows every scan at the event from every device, match and pit, in the same tables as Fix a Scan. Tap a scan to edit its values, remove, restore, count or move it. Scans not uploaded yet are listed as **Waiting** and can be edited too. Offline it shows the last list the device had. Replaces the "Scans entered at this event (this device)" table |
| 2.66 | 2026-12-28 | Fix a Scan: opening it no longer spoils the QR layout the Scan Station keeps on the same device for telling match and pit scans apart offline |
| 2.66 | 2026-12-27 | Start page: a save for offline use that was cut short (page closed, reloaded or connection lost) carries on the next time the start page opens. Before, it waited 10 minutes, and the page said "Saved for offline" after only the first few items. It now says so only when every page was saved, and otherwise "Not finished saving for offline use" |
| 2.66 | 2026-12-27 | Offline: a page whose data was never saved says "No Data Available (Offline)" right away, instead of staying blank and then blaming the login's role |
| 2.65 | 2026-12-28 | The website knows its database (`app/config.js`), so a new device needs only the web address: open it and sign in, or tap **Sign Up**. Setup links still work. Copies of the app at another address ignore it and need their own details. The sign-up link on User Admin is now short |
| 2.65 | 2026-12-28 | User Admin: **Add a note** on every login, waiting sign-up and disabled login, with who wrote it and when. Only admins see notes, and Find a login searches them. Database: `sql/upgrade-login-notes.sql` |
| 2.65 | 2026-12-28 | Camera scans are now ordinary Scan Station scans: they show in its history, counts, log and backup, use its event and station name, and get the same questions (team not on the list, already scanned, cut off). Camera scans made earlier on a device are added to its history |
| 2.65 | 2026-12-28 | scout_lead logins can open the Scan Station, and the camera page from it, to fill in when the scanner isn't available |
| 2.64 | 2026-12-28 | Camera Scan (test): opens from a button on the Scan Station instead of the start page, and closes back to it. No longer sticks on "Starting camera": it tries again by itself with simpler settings, says what to do, and Stop or a second tap starts over |
| 2.64 | 2026-12-28 | New test page, Camera Scan: reads scouting QR codes with a phone's rear camera and saves them to the test event unless another is picked. For scanner, scout_lead and admin logins, from the start page. The Scan Station is unchanged |
| 2.64 | 2026-12-28 | User Admin: roles are listed viewer, scanner, scout_lead, strategy, admin |
| 2.64 | 2026-12-27 | User Admin: Cancel button (or Esc) on the new password box |
| 2.64 | 2026-12-27 | User Admin: Disable sits to the right of the roles, outlined in red, so each login takes less room |
| 2.64 | 2026-12-27 | User Admin: **Disable** on every login and sign-up. A disabled login can't sign in or see any data, even where it is already signed in, and its email can't sign up again; its scans stay, and **Enable** puts it back as it was. Each login shows when it was created. Database: `sql/upgrade-disable-login.sql`; Edge Function `accounts` updated (both applied to the live project) |
| 2.64 | 2026-12-27 | Sign-up form: a problem such as an invalid email shows under the box it is about, instead of in a browser pop-up |
| 2.63 | 2026-12-27 | Each team has its own Picklist and Our Lists: a login sees and changes only those of its team number, and team notes stay with the database's own team. Existing lists belong to the database's own team. User Admin warns when a sign-up claims your own team number. Database: `sql/upgrade-team-picks.sql` (applied to the live database) |
| 2.62 | 2026-12-27 | Picklist works offline: Taken, Rejected, notes, adding and removing teams, and Save List are kept on the device and upload when the connection is back, with a count of what's waiting. For each team the most recent change wins; a typed list someone else changed is saved as a second copy. Database: `sql/upgrade-pick-offline.sql` (applied to the live database) |
| 2.62 | 2026-12-27 | Saving for offline use is about three times faster: the start page saves four pages at a time, and what the pages share (team names, events, settings) is downloaded once per save instead of for every page |
| 2.62 | 2026-12-27 | User Admin: **Email the app link** on every login sends the app's address with the server filled in, without changing the password. Needs the Magic link email template replaced in Supabase (setup guide, step 4b) |
| 2.62 | 2026-12-26 | Password page: shows which login the emailed link is for, before and after saving. Needs `&email={{ .Email }}` added to the end of the links in the Supabase email templates (setup guide, step 4b); older links still work without the name |
| 2.62 | 2026-12-26 | User Admin: **Resend email** is now **Email a password link** and is on every login, not just ones that have never signed in |
| 2.61 | 2026-12-26 | User Admin: **Resend email** on any login that has never signed in. It emails a link to choose a password, which also confirms the address |
| 2.61 | 2026-12-26 | Scan Station: a station name is required. It asks once per device, starting with the login's team number. Without a name nothing is saved, and a scan gets a clear "Enter a station name first" message. The name can be changed under Station but not left blank |
| 2.60 | 2026-12-26 | "Us" now follows the login: a partner team sees its own team marked on Match Plan, Match Results, Team Overview, Statistics, Charts and Picklist, instead of the database's team. It uses the team number from sign-up; User Admin has a team number box for each login and on Add a login. Database: `sql/upgrade-login-teams.sql` (applied to the live database) |
| 2.60 | 2026-12-26 | Fix a Scan: scans are listed in a table like Statistics, one row each. Tap a column to sort, or a scan to open its buttons (edit, remove, restore, count, move) and full notes. Match and pit scans get their own tables, removed and replaced scans are grayed out, and up to 1,000 show at once (was 300). The event picker no longer runs off the edge on phones |
| 2.60 | 2026-12-26 | New Edit Teams page (`app/teams.html`, start-page button, admins only): change a team's name, school or affiliation, town and notes, and name numbers that were scanned or posted to an event but have no name. Team numbers can't be changed. Notes show only on this page. Database: `sql/upgrade-edit-teams.sql` (applied to the live database) |
| 2.59 | 2026-12-26 | New Password page (`app/password.html`): choose a password from an invite email, reset a forgotten one by email (**Forgot password?** on the sign-in box), or change your own (**Change Password** on the start page). Changing a password signs that login out on every other device. Needs email set up in Supabase (setup guide, step 4b) |
| 2.59 | 2026-12-26 | Picklist: **Download Picklist** saves the event's teams (order, status, notes, overall numbers) and every saved typed list as one CSV file. Strategy and admin logins |
| 2.58 | 2026-12-26 | Picklist: smaller team rows showing only total fuel and matches scouted. A checkbox adds or removes the team on the list open in Our Lists. **Hide Not Selected** shows only the checked teams. Status is now stacked buttons: Avail, Taken, Rejected (Do Not Pick is gone; any older ones show as Rejected) |
| 2.57 | 2026-12-26 | No more single "current event", since two or more can be on the same weekend. The Scan Station asks which event it is at (first open each day, or a new login) with this weekend's events first, and **Change** switches it; a login tied to one event on the User Admin page still always uses that one. Events are marked **This weekend** by their dates, and pages open to the event last viewed or one that is on now. "Make current" is gone from the Events page. Approving a sign-up now asks which event it scans at |
| 2.57 | 2026-12-26 | Charts: team numbers show on the dots chart with more than 40 teams too (before, all were hidden). Every dot with clear space gets its number, and zooming in shows more; teams on exactly the same spot share one number, and tapping the dot lists them all |
| 2.56 | 2026-12-26 | Statistics and Charts: **All competitions** in the event picker, one row per team over every event it was scouted at (test events left out), also saved for offline use. Charts: slightly bigger text. Scout a Match: on the Auto tab, fuel scored comes before climbed (the QR code is unchanged). Database: `sql/upgrade-all-events.sql` (applied to the live database) |
| 2.56 | 2026-12-26 | Charts: zoom on both charts (plus, minus, and a magnifying glass that zooms in on the spot you tap; drag to move around the dots chart). Phones always show the charts one above the other, even held sideways; laptops and tablets show them side by side |
| 2.55 | 2026-12-26 | Charts: smaller text, and both charts fill the screen so the page fits without scrolling on tablets and computers (phones still scroll); they refit when the window is resized or the device is turned |
| 2.55 | 2026-12-26 | Picklist: a typed list at the side (**Our Lists**: New List, Save List, Delete List), saved per event and seen only by strategy and admin logins. The arrows and tap-to-move rank numbers are gone; teams keep their order. Database: `sql/upgrade-pick-notes.sql` |
| 2.54 | 2026-12-26 | Charts: the two charts sit side by side and are smaller (they stack on phones held upright); team numbers on the dots chart no longer overlap or get cut off (a thin line ties a moved number to its dot) |
| 2.54 | 2026-12-26 | Sign-up form: required fields are marked, and the person must confirm they are a mentor or coach for the team, at least 18, and authorized to ask for the login. The wording and time are saved with each request. Database: `sql/upgrade-signups.sql` (updated); Edge Function `accounts` updated (both applied to the live project) |
| 2.53 | 2026-12-26 | Start page: Show / Hide button on the sign-in and sign-up password boxes |
| 2.52 | 2026-12-26 | Self-service logins. Other teams can ask for a login from the start page (**Sign Up**, opened with the sign-up link an admin copies from User Admin); it sees no team data until an admin approves it. User Admin: approve or decline sign-ups with a role and event, add a login, set a new password; the start page shows how many are waiting. Database: `sql/upgrade-signups.sql`; new Edge Function: `supabase/functions/accounts` (both applied to the live project) |
| 2.51 | 2026-12-26 | Two or more events at once: an admin can tie a login to one event on the User Admin page. Its Scan Station uses that event instead of the current one, and the database only lets it add or change scans there. Scanner-only logins can no longer read the Picklist or team notes from the database. Database: `sql/upgrade-login-events.sql` (applied to the live database) |
| 2.50 | 2026-12-26 | Match Plan restyled like Match Results (equal columns, Red/Blue banners with expected score, readable team headers). Match Results gets the middle alliance columns (fuel added up, other rows count robots). Our own pages now always revalidate with the server, so a tab click no longer shows an old copy. |
| 2.49 | 2026-12-25 | Fixed: match numbers on Team Overview are links to Match Results for the scanner login too. Match Results shows its Match Plan link only to logins that can open Match Plan |
| 2.49 | 2026-12-25 | Offline: devices stay signed in with no connection (before, about an hour after the last connection pages went blank and the Scan Station held scans as "Not signed in"). The start page now saves Statistics, Charts, Team Overview, Match Results, Match Plan, Picklist and Events for the current event, the events last viewed and past events with scans, plus the Scan Station's team lists and QR layouts. If Wi-Fi is connected but nothing answers, pages switch to saved data after a few seconds. Pages no longer reload on a brief connection flicker. Signing out while offline really signs out |
| 2.48 | 2026-12-25 | Match Results is its own tab and start-page button, for every team login (Match Plan is unchanged). It opens on the match scanned most recently at the current event, and no longer changes the event Match Plan uses. Fixed: the scanner login couldn't open Match Results from Team Overview. Any team login can open it now |
| 2.47 | 2026-12-25 | Team list for each event: admins post it on the Events page (paste numbers, or FIRST's team list). The Scan Station warns when a scan's team isn't on the event's list or isn't a number, and offers Rescan, the likely correct team, or a box to type it; Save Anyway keeps the scan out of the stats until accepted. The database makes the same check. Database: `sql/upgrade-event-teams.sql` (applied to the live database) |
| 2.47 | 2026-12-25 | The current event is set only on the Events page, by an admin (with a confirmation). The event picker is gone from the Scan Station: every station follows the current event within about 30 seconds. Scans keep the event they were made at |
| 2.46 | 2026-12-25 | New Events page (chronological, completed events greyed and locked, links to Teams/Scoring/Charts) and Match Results page (strictly one match's scans, reached from the match numbers on Team Overview). Tabs reordered: Events, Teams, Statistics, Charts, Scan Station, Fix a Scan. Statistics team picker is now a dropdown of numbers and names. Bensalem 2026 data cleaned up: 19 valid scans restored, 5 hidden test scans fixed, a blank-match scan corrected. |
| 2.45 | 2026-12-25 | Team names now load (the teams table was missing read access, fixed). Added the 10 FMA 2027 district events to the events list (with a location column) and set 2027PAHAT as the current event. New Events page (tab and start-page button, any login can view; admins set the current event, edit and add events), with links from each event to its Teams, Scoring, Charts, Match plan and Picklist. Statistics, Charts and Picklist now open on the event in the link. Database: `sql/upgrade-events-location.sql` (applied live) |
| 2.44 | 2026-12-25 | Team names from the new `teams` table (143 FIRST Mid-Atlantic teams, admin-editable) show on Statistics, Charts, Team Overview, Match Plan and Picklist, and Statistics search matches names. Database: `sql/upgrade-teams-table.sql` (applied to the live database) |
| 2.43 | 2026-12-19 | Start page: Sign Out on the left, signed-in email and role stacked on the right; page height stays steady during the offline save (fixes the iPhone Home Screen app bouncing back instead of scrolling to the bottom). Scout a Match: Clear earlier QR codes button |
| 2.42 | 2026-12-18 | Docs: SETUP.md describes the scan tablet as Android (Chrome, Add to Home screen) with iPad steps kept as an option; scan stations use the `scanner` login (was scout_lead); the scanner login can fix and accept scans in Fix a Scan. New team docs in the DAWGMA Robotics Team project: Executive Summary and User and Admin Manual. No app code changes |
| 2.41 | 2026-12-18 | Start page: bulldog logo at the top right. Scout a Match: small Home button at the top left; the top bar shows the team and match in bold, centered (for example "1712 · Match 12") once a team is entered |
| 2.40 | 2026-12-18 | New User Admin page (`app/users.html`, admin logins only, button on the start page): every login with its roles and last sign-in; tap a role to give or remove it; warns before removing your own admin. Database upgrade: `sql/upgrade-2.40-user-admin.sql` (applied to the live database): `list_users()` for admins, and the last admin can't be removed. Every page uses the WatchDawg bulldog as its browser tab and Home Screen icon |
| 2.39 | 2026-12-18 | Start page when signed out shows only Scout a Match and the sign-in box (no Scan Station button, no saved-data line). After sign-in, buttons show by role as before |
| 2.38 | 2026-12-18 | New Scout a Match page (`app/scout.html`, button on the start page): makes WatchDawg 2026 match and pit QR codes on any phone or tablet, no login, works offline; won't make a code until name, match, team and alliance are entered; keeps the last 30 codes to show again. WatchDawg Android app added in `android/` with fixes (commas in notes, required fields, CSV save, Teleop -5, full reset between matches). Hosted on GitHub Pages at https://jasong8924.github.io/frc-scouting/. Database upgrade: `sql/upgrade-2.38-auto-events.sql` (a scan for a new event creates the event) |
| 2.37 | 2026-12-18 | New Charts page (tab and start-page button, any team login): team ranking bars for any stat and a scatter plot of every team (for example auto vs teleop fuel). The scanner login can now fix scans as it scans: Fix a Scan tab, editing values (also from the Scan Station), remove, restore, accept and move. It still can't archive an event or delete scans. Database upgrade: `sql/upgrade-2.37-scanner-fix.sql` (applied to the live database) |
| 2.36 | 2026-12-17 | Advanced Settings is opened from the start page only (no longer a tab on any page). The Advanced Settings page has reversed colors: cream on deep maroon |
| 2.35 | 2026-12-17 | Advanced Settings tab is solid maroon on every page and sits with the other tabs at the right; the Advanced Settings page is wider so the tabs fit on one row; database exports fetch pages in parallel (faster) |
| 2.34 | 2026-12-17 | Light look on every page: cream background with maroon buttons and tabs (the other pages were dark); blue alliance dots, purple pit tags and the offline indicators keep their own colors |
| 2.33 | 2026-12-17 | New `scanner` login role (the scanning device: can add scans, nothing else; database upgrade in `sql/upgrade-2.33-scanner-role.sql`). Tabs and start-page buttons now show only what the login can use: scanner sees Scan Station, Statistics, Team Overview; scout lead sees Statistics, Team Overview, Match Plan, Picklist, Fix a Scan and Advanced Settings (no Scan Station); admin sees all. New `roles.js` |
| 2.33 | 2026-12-17 | Sign in and out on the start page (Settings page removed; old links forward to the start page). Server details and setup links moved into Advanced Settings (was Data & Backups), which scout leads and admins see; the scanning login gets only its device backup there |
| 2.33 | 2026-12-17 | Fix a Scan: scout leads can edit a scan's values (Edit values) |
| 2.33 | 2026-12-17 | New look: maroon buttons on a warm cream start page; the other pages use a warm dark background with maroon active tabs and gold links |
| 2.32 | 2026-12-17 | Security: signing out clears the scan history, log and counters saved on the device (scans still waiting to upload are kept); Download Backup and Download log need a saved sign-in |
| 2.32 | 2026-12-17 | Fix a Scan: each scan shows its field names over the values, like the Scan Station (notes keep their commas) |
| 2.31 | 2026-12-17 | Scan Station: the version with the scan table is now the main Scan Station page; the separate test page and its start-page button are removed |
| 2.30 | 2026-12-17 | Scan Station: tables at the bottom list every scan entered for the event on this device, one row per scan (newest first) and one column per field with its name; match and pit scans in separate tables; rows that look wrong are shaded amber |
| 2.30 | 2026-12-17 | Scan Station: tap a scan in Recent activity to see every field with its name (label over value: Team, Match, Auto fuel, Notes...). Scout leads and admins get an Edit button: values are checked (whole numbers, 1/0), and Save Changes fixes a scan still waiting on the device before it uploads, or, for an uploaded scan, saves the edited version as a new scan that counts in the stats while the original stays on record, marked replaced (Fix a Scan can restore it). New `edit_scan(id, raw)` function and `scans_raw.edited_from` column |
| 2.29 | 2026-12-16 | Match Planning: the six team boxes are now drop-down lists of every team scouted at the event (lowest number first, yours marked "(us)"). A team with no scans, from a shared link, is added to its list as "(no scans)" |
| 2.29 | 2026-12-16 | Start page: background save for offline runs at most every 10 minutes (was 5), counted from when it starts, so leaving the start page partway no longer makes it run again on every visit. Save now still runs any time |
| 2.29 | 2026-12-16 | Start page: progress bar while saving data for offline use, showing which page is being saved ("Saving Statistics (1 of 4)") |
| 2.29 | 2026-12-16 | Start page: white background with black buttons (Data & Backups and Settings are white with a black outline) |
| 2.29 | 2026-12-16 | Offline data fix for Safari (iPad): saved copies no longer keep the server's compression and size headers, which made Safari reject them ("Could not load stats: TypeError: Load failed" on Match Planning). Old saved copies are discarded; each device saves fresh ones the next time it is online |
| 2.28 | 2026-12-16 | Offline use: every page is kept on the device (new `sw.js` service worker), so the app opens with no connection once it has been loaded online |
| 2.28 | 2026-12-16 | Offline data: Statistics, Team Overview, Match Planning and Picklist save what they read. Offline (no connection, or Wi-Fi that can't reach the database) they show the saved copy under an amber line "Offline: showing data saved <time>"; changes can't be saved until the connection is back. The "updated" time shows when the data was saved. Pages reload with fresh data when the connection returns |
| 2.28 | 2026-12-16 | Start page: when online and signed in, saves data for offline use in the background (at most every 5 minutes) and shows "Saved for offline: <time> · Save now"; offline it shows what time the saved data is from. Statistics, Team Overview, Match Planning and Picklist buttons stay usable offline; Fix a Scan still needs a connection |
| 2.28 | 2026-12-16 | Team Overview reads the whole event once (stats, matches, pit, excluded scans) instead of one team at a time, so one saved copy covers every team |
| 2.28 | 2026-12-16 | Signing out (or signing in as someone else) in Settings clears the device's saved data |
| 2.27 | 2026-12-14 | New Match Planning page (`plan.html`): pick a scanned match or type six teams for an upcoming one; both alliances side by side with every stat, best/worst of the six marked, alliance totals for medians, chance at least one robot does each rate stat, an expected total (sum of medians), and pit facts. Shareable address (`?event=...&red=...&blue=...`) |
| 2.27 | 2026-12-14 | Match Planning remembers the six teams (and the picked match) on the device, so they are still filled in after switching tabs or pages |
| 2.27 | 2026-12-14 | New Picklist page (`picks.html`), using the existing `pick_list` table: shared pick order for an event, Add All Scouted Teams (in Rankings order), add/remove a team, move with arrows or by typing a spot, status (Available, Picked, Declined, Do Not Pick), notes, Hide picked. Strategy and admin logins edit; everyone else views. Other devices pick up changes within 20 seconds |
| 2.27 | 2026-12-14 | Match Plan and Picklist added to the page tabs and the start page |
| 2.27 | 2026-12-14 | Start page: same small "Signed in:" line at the top as the other pages, with the role (red "Not signed in" when signed out); tap it to open Settings |
| 2.26 | 2026-12-14 | Scan Station: a viewer login can still scan; the status box turns amber and reads "Scan allowed: stored on this device for review", and each scan flashes amber "Stored for review" (held until a scout lead or admin signs in on that device) |
| 2.26 | 2026-12-14 | Event archive: new `scan_history` table and `archive_event(event)` function copy an event's approved scans into permanent history (re-running refreshes that event); `events` gains `archived_at` and `archived_count`. Data & Backups gets an Event Archive section: Archive This Event (scout lead or admin) and Export Archive (All Events). Archiving refuses to replace an existing archive when the event has no scans left |
| 2.25 | 2026-12-13 | Team Overview: pit scouting shown as a compact grid (label over value, several per row; notes on their own row; scan time small at the bottom) |
| 2.24 | 2026-12-13 | Scan Station: Event & Station moved up under the status line; the device and database counts are centered below it with more space. Station name now above Event. Device counts split into two lines: where scans went, then skipped duplicates, discarded and backup |
| 2.23 | 2026-12-13 | Scan Station buttons and section names in Title Case (e.g. Keep Both, Export This Event, Sign In & Server). Start page shows the team number and name (from the database when signed in; remembered on the device otherwise). New Settings page (`settings.html`, button on the start page, not in the tabs): sign in/out, server, and setup link with an address field (for a PC's network address) plus Email It / Share. Sign-in and server removed from Scan Station; setup links now open Settings. New Data & Backups page (`data.html`, start page only): export this event / all events, device backup, held scans, full log, start fresh; removed from Scan Station. Scan Station shows the last 25 log lines (was 10); its sign-in box is gone (the small sign-in line under the tabs opens Settings) |
| 2.22 | 2026-12-13 | Same page tabs at the top of Scan Station, Statistics, Team Overview and Fix a Scan (current page highlighted), with ‹ Home on the left. Old › links removed; "View full log" and "Fix this team's scans" kept. Scan Station's sign-in pill replaced by the same small "Signed in:" line as the other pages (red "Not signed in", amber for a login that can't upload). Statistics and Team Overview now show the role in the sign-in line too |
| 2.21 | 2026-12-13 | New Fix a Scan page (`fix.html`) for scout leads: find scans by event, team, match, type, status or text; Remove from stats (kept for the record), Restore, Count it (suspect), Move to event. Each scan shows its event; "All events" searches everywhere. When offline (no connection, or the database can't be reached), Statistics, Team Overview, Fix a Scan and the start page show "No Data Available (Offline)" and reload when the connection is back (new shared `offline.js`). Linked from the start page, Scan Station and Team Overview. New `remove_scan(id)` function |
| 2.20 | 2026-12-13 | New Team Overview page (`team.html`): pick an event, then a team from a dropdown of every team in the database (teams at that event first, with match counts and pit; then teams seen only at other events), for a summary (with rank), the latest pit scouting, and every match scanned for that team; tap a team on Rankings to open it; shareable address (`?event=...&team=...`). Uses the views the preset names (`team_settings.matches_view`, `pit_view`) |
| 2.20 | 2026-12-13 | Scan Station: "‹ Home" link at the top, back to the start page |
| 2.20 | 2026-12-13 | New Statistics page (`stats.html`): team rankings for an event, tap a column to sort, rates as percentages, your team highlighted, team search, phone-friendly (rank and team columns stay put), own sign-in, refreshes every minute. Linked from the start page and the Scan Station. Shows whatever summary view the preset names (`team_settings.stats_view`) |
| 2.20 | 2026-12-13 | Signed-in role is checked: a login that can't upload (viewer, or no role) shows red with the reason, its scans are held for the next scout lead to Upload / Discard, and a refused upload says so in plain words; the top label shows the role |
| 2.20 | 2026-12-13 | Fix: setup links (`?connect=...`) crashed the page instead of filling in the server details (a name clash introduced in 2.0) |
| 2.19 | 2026-12-13 | Manual offline mode: tap Online in the top bar to switch to Offline (manual); scans stay on the device, no uploads or database checks, until switched back. Shows No connection when there's no signal |
| 2.18 | 2026-12-13 | Status box: steady green when online and ready, blue when offline and ready, red when signed out or there's a problem; a saved match scan flashes bright solid green so it stands out from ready |
| 2.17 | 2026-12-13 | Activity list shows the last 10 items, without routine "Uploaded" messages (those are on the full log page); revision number added to the bottom of the pages |
| 2.16 | 2026-12-13 | Device stats show the total scans first, then a breakdown that always adds up to it |
| 2.15 | 2026-12-13 | Full log page (`log.html`): filters, search, download, clear |
| 2.14 | 2026-12-13 | Activity list in columns: time, colored label, what it is, reason, raw text |
| 2.13 | 2026-12-13 | Upload stats for this device and for the database; "Saved" counts only rows actually added |
| 2.12 | 2026-12-13 | Short and garbled scans flagged as suspect too, with Save anyway / Discard |
| 2.11 | 2026-12-13 | Scans are received even while settings sections are open |
| 2.10 | 2026-12-13 | Scans that look like two codes run together are stopped before saving |
| 2.9  | 2026-12-13 | Settings split into Event & station, Sign in & server, Data & backups |
| 2.8  | 2026-12-13 | Scans made while signed out are held; Upload / Discard choice at next sign-in |
| 2.7  | 2026-12-13 | Signed-in / NOT SIGNED IN shown at the top; red status while signed out |
| 2.6  | 2026-12-13 | Start fresh on this device |
| 2.5  | 2026-12-13 | Event list from the database; Export this event / all events |
| 2.4  | 2026-12-13 | Duplicates checked per event, including against the database |
| 2.3  | 2026-12-13 | Second scan of the same robot: auto-replace for the same scout, Replace / Keep both / Discard for a different scout |
| 2.2  | 2026-12-13 | Match vs pit detected automatically (switch removed) |
| 2.1  | 2026-12-13 | Pasting several lines makes one scan per line |
| 2.0  | 2026-12-13 | Match/Pit support, team and match in confirmations, short-scan warning, Download backup |

## Version 2 (schema version 2): full details

Re-run `sql/install.sql` to upgrade. Existing data is kept. Deploy the new `app/` at the
same time: the Scan Station now sends a `kind` field that older databases don't have.

- **Match and pit scouting, detected automatically.** Each kind can use its own field map
  (`team_settings.pit_format`). The database decides whether each scan is a match or pit
  scan from its content (`detect_kind`), so there's no switch to forget. Pit scans flash
  purple on the Scan Station, match scans green.
- **Notes with commas.** A field can be marked `greedy` to absorb extra commas, so
  free-text comments no longer shift the columns after them.
- **`null` text** sent by Java apps for blank notes is stored as empty.
- **Duplicates are per event.** The same line scanned at two different events is saved
  twice (a pit sheet often doesn't change between events). Upgrading rebuilds the
  duplicate fingerprint once; existing data is kept.
- **Second scans of the same robot.** Same scout: the new scan replaces the old one
  automatically (a correction). Different scout: the Scan Station asks Replace / Keep
  both / Discard. Pit: newest wins. Replaced scans are kept (`replaced_by`) but left out
  of stats; `restore_scan(id)` brings one back. Late uploads from offline devices never
  replace newer scans. New `scan_conflicts` view lists robots with more than one active
  scan in a match; WatchDawg stats average them so the match counts once.
- **WatchDawg 2026 preset** (`sql/presets/watchdawg-2026.sql`): field maps for both QR
  codes, plus `watchdawg_matches`, `watchdawg_team_summary` and `watchdawg_pit` views.
- **Scan Station:**
  - Confirmations show "Team 1712 · Match 4" instead of the first two fields.
  - Warns when a scan has fewer fields than expected.
  - **Download backup** button: every scan made on the device, as CSV.
  - Pasting several lines at once makes one scan per line (handy for testing).
  - **Start fresh on this device** button clears the device's scan memory after testing.
  - **Upload stats** under the status bar. This device (since Start fresh): total scans, broken
    down into added to database, already in database, waiting to upload, skipped as duplicates
    and discarded (these always add up to the total), plus how many of them replaced an
    earlier scan, were kept alongside another scout, or were saved as suspect. In the database for the current event (all devices): match scans
    and teams, pit scans, suspect, replaced, conflicts. "Saved" now counts only rows the
    database actually added.
  - **Easier-to-read log.** Each scan line shows the time, a colored label (OK, PIT, UPDATED,
    DUP, DISCARDED, SUSPECT), what it is ("Match 1 · Team 1712"), the reason if any, and then
    the raw scan text in gray.
  - **Full log page** (`log.html`), opened from "View full log" on the Scan Station or under
    Data & backups. Keeps up to 3,000 entries on the device with date and time, event and
    station; filter by type, search, download as CSV, or clear. Start fresh keeps the log.
  - Settings split into three sections: **Event & station** (applies right away), **Sign in &
    server**, and **Data & backups**. Each section's heading shows its current state.
  - Sign-in state is impossible to miss: green "Signed in: email" or red "NOT SIGNED IN"
    at the top, a red status box and crossed-out event while signed out. Scans made while
    signed out are **held**: at the next sign-in a box shows how many, which event and
    when, and asks **Upload them** or **Discard them** (discard saves a backup file first).
    Data & backups > Review held scans brings the question back. Scans saved while signed in but
    offline still upload on their own.
  - Checks the database for an exact copy before saving, so a code scanned on another
    device (or an older, replaced version) shows "Already scanned" instead of "Updated".
  - Asks the browser to keep saved scans, and supports Add to Home Screen on iPad.
- **Event list.** The Scan Station offers the events from the `events` table instead of a
  free-text box, defaults to the one marked current, and shows the event in use at the top
  of the screen. New `set_active_event(key)`; only one event can be current.
- **Export.** Data & backups > Export this event / Export all events downloads everything in the
  database as CSV (one column per field), for keeping a copy after each event.
- **Bad scans caught.** A line that is short, looks like two codes run together (plain
  numbers piled into a free-text field, or far too many fields), or has extra pieces ending
  in an empty field is flagged `suspect` (`scan_suspect`). The Scan Station asks
  Save anyway / Discard before saving. Suspect scans never replace a good scan and are left
  out of stats until a scout lead runs `accept_scan(id)`.
- New functions: `detect_kind(raw)`, `redetect_kinds()`, `set_scan_format(kind, format)`,
  `restore_scan(id)`.

## Version 1

First release: roles, audit log, configurable QR field map, offline Scan Station.
