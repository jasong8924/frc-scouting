# Scout with Us

Help us scout at your events, and use the scouting data every team in the group collects. There's nothing to install and
no cost. Dawgma, FRC Team 1712, runs the website and the database.

**Who can join:** we're starting with teams in the FIRST Mid-Atlantic (FMA) region. We want to test it and perfect it here
first, then open it to more regions. In another region now? You can [run your own copy](SETUP.md).

## How it works

**It's a web app (PWA), so there's nothing to download from the app store.** Open the link in the browser on any phone,
tablet or computer. Add it to the Home Screen and it opens like any other app, even with no signal once it has been
loaded one time.

1. Your scouts watch matches and record each robot on their phones.
2. Each phone shows a QR code when the match is complete. Your Scout Lead uses the **Scan Station** page, on a phone, tablet
   or computer, to scan the codes and upload the data.
3. The scans go into the shared online database.
4. Your team opens the website to load the latest data and see stats for every team scouted, at every event in the
   database.

It keeps working with no signal: scans wait on the device and upload when it's back online.

## What you share, and what stays private

| Stored data | Who can see it |
|---|---|
| Rankings, charts, match results and pit facts about the robot | Anyone, live, with no login (on the 2027 side of the app) |
| Scouts' names and comments | Every team with an approved login. Never shown to the public |
| Your saved Picklists | Only your team's logins whose role has access to the Picklist |
| Your saved match plans and their notes | Only your team's logins |
| Dawgma's Picklists | Only Dawgma |

- **We share the stats with everyone.** That's the spirit of FIRST, and it means your students can follow along without
  logins of their own. Open the app, pick **2027 (Test)**, then **Team Stats**.
- **Use a first name and last initial, or a nickname, for scouts.** Other teams can see the name on each scan. Please don't
  enter full names or any other personal information.
- **Keep comments about the robot.** Every team in the group can read them.
- **Your scans stay** in the shared data, even if your login is later removed.
- To be honest, Dawgma runs the database, so the mentors who manage it could technically see anything stored in it,
  picklists and match plans included. We respect each team's privacy and don't look at them. If you need complete privacy,
  [run your own copy](SETUP.md).

## Join

A mentor or coach signs up, not a student.

1. Open **https://jasong8924.github.io/frc-scouting/** and tap **Sign Up**.
2. Enter your team number, name and email, and choose a password. In the note, say **which events you'll be at**.
3. Confirm that you're an adult mentor or coach for the team, and tap **Send Request**.
4. A Dawgma mentor checks the request and approves it. We review these by hand, so sign up well before your event.
   We'll email you when you're approved.

### Your team's logins

Most teams need one or two. Say what you'd like in the note when you sign up.

| Login | For | Can |
|---|---|---|
| **viewer** | Team members who don't run the scouting or the drive team, but want to see the data | See all the stats, comments and Match Planning, and read your team's saved plans, without changing anything. No Picklist |
| **scanner** | The device at your Scan Station | Scan, fix scans, and see everything a viewer can |
| **scout_lead** | The student or mentor running your scouting | Everything above, plus make your team's Picklist and match plans |
| **strategy** | Your drive team | See all the stats, and make your team's Picklist and match plans |

We usually tie a scanner login to the event you're scouting, so your scans always save to the event you're at.

## Before your event

1. **Scouts:** open **https://jasong8924.github.io/frc-scouting/app/scout.html** on each phone while online, then add it
   to the Home Screen. Scouts don't need a login.
2. **Scan Station:** sign in with the scanner login, open **Scan Station**, and give it a name such as "Team 1234 iPad".
3. Check that the right event shows at the top.
4. On the start page, tap **Save now**, so everything opens with no signal.
5. **Practice:** scan one code to be sure it works, then remove that scan on the **Log File Editing** tab.

Everyone has to use this same scouting page, so the QR codes and the data match.

## At the event

- **Scouts:** record the robot, open the **QR** tab, and hold the code up to the Scan Station.
- **Scan Station (Scout Lead):** scan with the device's camera, or with a Bluetooth or USB scanner. The team number pops up each time.
- **Two scouts watched the same robot?** The Scan Station asks whether to replace the earlier scan, keep both or discard
  the new one.
- **Made a mistake?** Tap the scan on the **Log File Editing** tab to fix it.
- **Before you leave,** make sure **Pending** is 0.

The [Quick Tour](https://jasong8924.github.io/frc-scouting/app/help.html) covers each page.

## Questions

**Do we have to scout every match?** Yes and no. More scans make better stats, so scout as much as you can.

**Can we see events we aren't at?** Yes, you can see whatever has been scouted there, even at other events going on at the
same time.

**Can we switch to our own copy later?** Yes. It would start with an empty database, though.
