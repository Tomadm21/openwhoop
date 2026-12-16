# Privacy Policy — Pulshain

_Last updated: December 16, 2026_

Pulshain ("the App") is an independent, open-source project. It is not affiliated
with, sponsored by, or endorsed by WHOOP, Inc.

## Dashboard tour and website

The in-app tour displays bundled example screenshots. Opening it does not
pair a band, create health records or send the example values to a server.

The [project website](https://tomadm21.github.io/pulshain/) serves static
files from GitHub Pages. It includes no analytics script or tracking pixels.
The interactive demo handles sets, meals and the sample calorie goal in page memory. It does not send
entries to a server or write them to browser storage. Reload to reset the demo. GitHub handles hosting requests under its
[privacy statement](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement).
External links open the linked services.

## Local imports and sharing in build 113

The Watch menu reads workouts from Apple Health or Health Connect after
permission. It filters the returned records on the phone by the writing app
or by Apple Watch hardware metadata. Only matching sessions are imported by
that action. On iPhone the separate route read is restricted to the requested
workout IDs. The general refresh and optional hourly import still process all
eligible sources. This selection makes no request to a manufacturer cloud.

Selecting a TCX file opens it on your device. The importer keeps a summary
of each workout including timestamps, sport, and available distance and energy
totals. It discards the track coordinates and heart-rate samples. These rows
are part of the local database and can be included in database backups and
optional full database contributions in builds that enable them. The original
file stays wherever you selected it. The system file provider may cache a copy.

The weekly card contains the seven weekday labels and available step counts.
Review it before opening the system share sheet. Sharing just the app link
sends the public website URL without the card. The destination you select
can keep what you share.

## What the iPhone preview includes

The [unsigned iPhone preview](guides/IOS_SIDELOAD.md) and a standard [source build](README.md#get-started) use local storage. The preview has no Firebase project, health database contribution or automatic update checks configured. The [build workflow](.github/workflows/iphone.yml) and [source](https://github.com/Tomadm21/pulshain) are public.

Optional network features such as barcode lookups, AI coaching and external integrations are described below. An export or diagnostic archive leaves the app only when you choose a destination. That destination can retain your data.

## Builds with health data contribution enabled

Health data contribution is **off by default**, and it is off unless you turn
it on yourself in Settings › Privacy › "Contribute my health data". When it is
on, and only then, the App uploads a compressed copy of its **entire local
database** — every derived day and every raw sensor row from the band — at most
once a day, and only while you are on Wi-Fi and charging. The operator of the configured server controls how long it keeps the data. Check its policy before enabling this feature.

You can switch it off at any time from the same row, and nothing further is
uploaded from that moment. The App will then tell you the date of the last
upload that did happen, because switching a thing off does not un-send what was
already sent.

Pulshain is open source, and this feature sits behind a compile-time flag
(`kHealthDataContributionEnabled`, see `lib/telemetry/health_uploader.dart`).
An independent developer can enable it in their *own*, separately-built copy
pointed at a backend of their own choosing. That is their software and their
responsibility; it is not covered by this policy.

## Diagnostics and optional services

**Firebase diagnostics**

A build with Firebase configured can send crash reports and performance information to Google via Crashlytics, Performance Monitoring and Analytics. Collection is **off by default**. You can opt in or out in Settings › Privacy › Crash reports. Reports can include device information, the app version, battery levels, band connection status and performance timing. See [Firebase privacy and security](https://firebase.google.com/support/privacy).

**Issue reports**
Settings › Privacy › "Report an issue" builds an **unencrypted ZIP** locally.
The archive includes your description, device and app details, install ID,
paired sensors, recent logs and any screenshot you add. The last 14 days of
health data with daily scores and settings or the entire database can be
included explicitly. Both switches start off. Pulshain does not upload this
file. The system share sheet lets you select a destination, which may upload
or retain it. Never attach the archive to a public issue.

**Project links**
Opening project links launches GitHub in your browser or another external app.
GitHub receives ordinary connection information such as your IP address.
No diagnostic files are attached. GitHub Issues are public.

**Update checks**
Standard builds have automatic update checks disabled. A build explicitly
configured for sideload updates with a companion URL can request the version
and announcements on startup and foregrounding. This reveals the IP address
and request time to that server. These builds include a switch under Privacy.

**Optional WHOOP screenshot entry on iOS**

When you tap “Read WHOOP screenshot”, the iOS photo picker gives Pulshain access to the single image you select. Apple Vision reads text and its position on the device. Pulshain does not request access to the whole library, upload the image, or retain the image or raw recognition output. Check that the selected day or workout matches the screenshot. Recognized values are editable suggestions. Saving the form records only the confirmed values in the same journal, stress log or workout as manual entry. The normal backup settings for those records apply.

**Optional food camera and keyboard dictation on iOS**

When you choose the food camera, the app requests camera access. Apple Vision processes the picture in memory on your iPhone. The app shows possible food names and packaging text for review. It does not save or upload the picture or any unused suggestions. The form can receive your selected text and a portion you confirm. On a plate photo, you can count pieces or mark two areas of the same food and enter the known weight of one portion. Pulshain estimates the other weight by area only after you confirm comparable thickness and perspective. The image, outlines and reference weight stay in memory. The diary stores the accepted quantity and marks area estimates. When you review amounts written in the text, the app can match foods and units to your own local recipes and foods. You confirm the portions before the app saves them. The app does not infer nutrients from the image. Keyboard dictation follows your keyboard and iOS settings. The app receives the entered text and has no access to the audio.

**Barcode lookup for food logging**
The food log can read a barcode with the camera and fill in the nutrition
figures for you. Doing that means asking a database, so it is **on by
default**: what leaves is a number the manufacturer printed on the packet, and
nothing about you goes with it. Turn it off and the scan stops asking anybody
anything.

- **What is sent is the barcode.** It goes to openfoodfacts.org, the free and
  open food database. Nothing about you, your meals, your health or your device
  goes with it. Like any network request it discloses your IP address to them.
- **Only when you scan.** There is no background lookup, no batch and no
  pre-fetch. One barcode, one request, and only because you pointed the camera
  at a packet.
- **A barcode you have scanned before is answered from your own phone.** The
  App keeps a local copy of what it has fetched, so re-scanning the same packet
  asks nobody anything.
- **The barcode scanner reads digits only.** No photo is taken, stored or
  sent. Declining camera access leaves the rest of the food log working.
- **Everything still works with it off.** Typing the numbers off the pack was
  always the way in and still is.

You can turn it off at any time in Settings › Privacy › "Look barcodes up
online", and the App then makes no food-related network request at all.

Their data is contributed by the public, is licensed under the Open Database
License, and their own terms say it must not be used for medical purposes. So a
scanned figure is treated as something you typed rather than something the App
measured: anything that fails a basic plausibility check is left blank instead
of filled in, and every filled box is yours to edit before you save.

**Weather and air (optional)**
If you turn on "Weather and air" in Profile › Connected apps, the AI Coach can
look up the weather, air quality and pollen around your days, to check whether
something outside might explain a rough night or a low HRV.

- **Off by default**, and it needs location permission.
- **Only two things start a lookup.** The AI Coach, during a conversation you
  are having with it, deciding it needs the weather; and opening the summary of
  an outdoor workout that has a route and is less than 92 days old, which adds a
  line when it was hot or high. There is no background lookup and no schedule.
- **What is sent is a rounded location.** The App takes one coarse location
  reading on your phone, rounds it to one decimal place (about 11 km) and sends
  only that and a number of past days to Open-Meteo (open-meteo.com), a free
  weather service that needs no account or key. Nothing about you, your health
  or your device goes with it. Like any network request it discloses your IP
  address to them. For the workout line it is the route's start point, rounded
  the same way, and how many days ago the workout was. The route itself, the
  heart rate and everything else stay on the phone.
- **The answer goes to your AI Coach provider.** The daily weather figures are
  handed to the coach, so they reach the AI provider you configured, like any
  other coach reply. Your coordinates are not included.
- **For the coach, they stay in that conversation.** The figures become part of
  the chat, so they are saved with it on your phone and sent to your AI Coach
  provider again with later messages in the same conversation, like anything
  else said in it.
- **The workout line stays on the summary.** It is not given to the coach and
  not saved: opening that summary again looks it up again.

Turn it off in the same place and the App makes no weather request at all.
Weather data by Open-Meteo.com (CC BY 4.0).

**Location and workout routes**
If you record a run, ride or walk, the App uses your device's location to draw
that workout's route. This is the most sensitive permission the App asks for,
so to be specific about it:

- **Only during a workout, or for a weather lookup you switched on.** Location
  is read while a run, ride or walk is actively recording, and it stops the
  moment you finish. The one other read is the weather lookup described under
  "Weather and air" above: off by default, one coarse reading, only while you
  are using the AI Coach. The heat line on a workout summary reads no new
  location, it uses the start point already saved in that workout's route. The
  App never reads your location in the background at any other time.
- **We never ask for "always" access.** The App requests *while-in-use*
  location only. Recording does continue while your screen is locked or you
  switch apps — otherwise a workout would stop being recorded the moment you
  put your phone in your pocket — but that is scoped to the active workout, not
  a standing permission to follow you.
- **It is visible while it happens.** On iOS the system's blue location
  indicator is shown for the whole time the App is reading location in the
  background. On Android the workout runs as a foreground service with a
  visible, persistent notification.
- **The App never sends your routes anywhere.** A route is written to a local
  database table on your phone and nowhere else. The one thing taken from it is
  the start point, rounded to about 11 km, which goes to the weather service
  when you have turned on "Weather and air" and open that workout, and nothing
  else of the route leaves. We do not upload it, it is not
  included in anonymous diagnostics, and it is not sent to your AI Coach
  provider — the coach is technically prevented from reading route data, not
  merely asked not to.
- **No map tiles are fetched.** A route is drawn on your phone from your own
  points, against no basemap. The App does not contact a tile provider, so
  opening a route tells nobody which part of the world you are looking at.
- **The exceptions are the ones you start.** If you tap Share on a workout, the
  image you are shown includes a picture of your route, and whatever you send it
  to receives it. If you are signed in to intervals.icu and tap upload on a
  workout, the TCX file it sends includes the route. Either is your choice, you
  start it, and it goes where you send it — not to us.
- **You can delete it.** Deleting a workout deletes its route with it, and
  uninstalling the App removes all of it immediately.

You can decline or revoke location access at any time in your device settings.
The App still records the workout — heart rate, duration, strain and the rest —
it simply has no map for it.

**Optional, user-initiated integrations**
If you choose to enable them, the App can also send data to services *you*
configure:
- **AI Coach** — if you enable this feature and supply your own API key,
  summaries of your data are sent to the AI provider you configure (by
  default, OpenAI) to generate coaching responses. Off by default and
  requires your own API key, or signing in with ChatGPT (Plus or Pro), in
  which case the same data goes to OpenAI under your ChatGPT account and your
  ChatGPT data controls, including model-training settings, may apply to it.
  Check them in ChatGPT settings. The sign-in tokens are kept in the device
  keychain/keystore and sent only to OpenAI.
- **Health app integration** — if you enable it, the App can write derived
  daily metrics to Apple Health or Google Health Connect, which are controlled
  by your device's own OS-level health app, not by us. The App can also *read*
  from that same health app when you tap an import — your height, weight, date
  of birth and sex, your resting heart rate, blood pressure, blood glucose and
  body temperature readings, and your workouts and their routes. Every import
  is something you start by hand, never a background sync, and what it reads
  stays on your device: reading from your health app sends nothing anywhere.
- **OpenRouter sign-in** — you can sign in at openrouter.ai instead of pasting
  an AI Coach key. The sign-in happens in your browser; OpenRouter hands the App
  a key for your own OpenRouter account, which is kept in the device
  keychain/keystore and sent only to OpenRouter. Coach requests then go to
  OpenRouter like any other provider you configure.
- **intervals.icu** — if you sign in (with an API key or the intervals.icu
  sign-in), the App sends your daily resting heart rate, HRV, sleep duration,
  readiness, SpO2, respiration and steps for the last two days to your
  intervals.icu account, after an analysis, about once an hour at most while the App stays open
  (closing and reopening it can send sooner). A figure a
  day doesn't have is left out. This runs on its own once you are signed in;
  "Stop sending automatically" in Profile › Connected apps turns it off, and
  signing out removes the credential from the device. A single workout is sent
  only when you tap upload on it, as a TCX file with its times, heart rate and,
  if it has one, its route. The credential is kept in the device
  keychain/keystore and sent only to intervals.icu.
- **Philips Hue** — the App talks to your Hue bridge over your local network to
  set wake-up light schedules, with the bridge's certificate pinned the first
  time. No cloud account. To find the bridge the App can ask Philips' discovery
  service (discovery.meethue.com), which sees your IP address and answers with
  the bridge addresses on your network; you can type the bridge address in
  instead.
- **Calendar** — if you switch it on, the AI Coach can read event titles,
  times and the name of the calendar each one is in from the calendars already on your phone, to weigh tomorrow's plans
  against your recovery, and add an event you approve. Those details reach your
  AI Coach provider like any other coach input. The App asks for calendar
  access when you turn it on.
- **Strava** — there is no Strava connection. Sharing a workout to Strava saves
  a GPX file and opens Strava's own upload page in your browser, where you pick
  the file. The App sends nothing to Strava.

- **WHOOP account** — only when you tap the account link, the system browser
  opens https://app.whoop.com/. WHOOP receives the browser request, including
  your IP address and any cookies for its site. Pulshain never sees your credentials.
- **WHOOP export instructions** — tapping the help link opens
  https://support.whoop.com/s/article/How-to-Export-Your-Data?language=en_US
  in your browser. The browser sends the usual request information to WHOOP.
  Neither link includes your health records. ZIP and CSV files you select
  for import are processed on your device.

**What we don't do**
We do not sell your data. We do not send your health data to WHOOP, Inc. or
any advertising network. We do not require a WHOOP account or credentials to
use the App. Issue reports are created locally. You choose where to share them.

**Your controls**
Settings › Privacy shows the controls available for your build.

- **Crash reports** — off by default.
- **Contribute my health data** — available in builds configured for contribution. Disabling it stops future uploads.
- **Check for updates** — controls update requests in supported Android builds.
- **Look barcodes up online** — on by default; turning it off stops any
  further lookup immediately, and the food log keeps working by hand.

You can also disable AI Coach or Health app integration at any time in Settings
if you'd previously turned them on.

**Getting your data out, and deleting it**
Settings › Your data exports everything the App holds: your derived days,
workouts, sleep, journal, lab results, meals, medication, habits, breathing
sessions and logged sets as spreadsheets, and the complete database as a single
file. The same screen can take a scheduled local copy, and restore one.

Settings › "Reset all data" deletes everything on the device: every table in
the database, every preference, any AI key you stored, the home-screen widget's
copy of your numbers, and every scheduled reminder. The dialog lists what it
covers. It is not reversible and the band cannot re-send history it has already
handed over, so export first if you want a copy.

Uninstalling the app does not erase exported files, device backups or data already sent to other services. Manage those copies separately.

- Anonymous diagnostics already sent to Firebase are retained and governed by
  Firebase's own practices (linked above), not by us.
- Data already sent to your configured AI Coach provider (e.g. OpenAI) is
  retained and governed by that provider's own policies, not by us.
- Metrics already written to Apple Health or Google Health Connect are
  retained and governed by that platform's own data controls, not by us —
  manage or delete them from that app directly.

**Children**
This App is not directed to children under 13 (or the relevant age of digital
consent in your jurisdiction) and we do not knowingly collect data from them.

**Changes**
We may update this policy; material changes will be reflected here with an
updated date.

**Contact**
For general questions, use [GitHub Issues](https://github.com/Tomadm21/pulshain/issues). Do not post personal data.
