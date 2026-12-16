# Pulshain beta handoff

The public release is preview 112. Build 113 is a candidate for device testing. No store listing, public invitation or approval is implied.

## Before signing

- Use the reviewed commit with all six test groups and the aggregate test job green. Run `bash tool/store_build.sh check` from a clean checkout. Use Flutter 3.41.6. Verify build numbers against previous uploads in both consoles. Increase all targets together if a build number has already been used.
- Keep production identifiers, existing signing identity and App Groups consistent for updates. Back up test data. Exercise a clean install and a same-identity upgrade from 112 on physical phones.
- Start in demo mode with Bluetooth off. Deny health access and confirm the diary still works. Grant workout access on demand with hourly import off. Import the same TCX twice, delete the row, refresh the health store, then check History. Test the weekly card and cancel the system share sheet. Check [device-specific limitations](WEARABLES.md) and run a real overnight sync before describing a device as supported.
- Review the [privacy notice](../PRIVACY.md) against the actual signed binary and its SDKs. Audit permissions, health reads and writes, location, user-selected files, AI and barcode requests, crash reporting and any configured contribution endpoint. List collection, purpose, retention, sharing and deletion for each enabled flow. Remove unused permissions. No blanket “no data collected” declaration. Use the full notice at https://github.com/Tomadm21/pulshain/blob/main/PRIVACY.md only after the release text lands.
- Capture localized screenshots from the candidate using sample data. Start with Activity, Today, Nutrition and Statistics. Verify device sizes in each console. Never publish personal routes or identifiers.

## TestFlight

Follow the [Apple signing guide](IOS_INSTALLATION.md) with the registered production team. Confirm the Runner, Widget and Watch identifiers, HealthKit, entitlements and profiles. Run `bash tool/store_build.sh testflight` on macOS. Validate the archive in Xcode before uploading to App Store Connect. Do not upload the unsigned sideload ZIP. Complete [App Privacy](https://developer.apple.com/app-store/app-privacy-details/), export questions, support and beta review contact details. Test with the internal group before requesting [external TestFlight testing](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/).

## Google Play

Use a clean checkout and a local Android SDK. Supply ANDROID_KEYSTORE_PATH, ANDROID_KEYSTORE_PASSWORD, ANDROID_KEY_ALIAS and ANDROID_KEY_PASSWORD through a local secret manager. Set UPLOAD_CERT_SHA256 to the independently verified upload fingerprint without separators. Run `bash tool/store_build.sh play`. The command checks the AAB signer and never uploads. Keep the offline preview key private. Verify Play App Signing continuity separately from the upload certificate. Never upload the debug-signed APK from the preview workflow.

Start with an [internal test](https://support.google.com/googleplay/android-developer/answer/9845334?hl=en). Complete Data safety, [Health apps declaration](https://support.google.com/googleplay/android-developer/answer/14738291?hl=en), health permission justifications, content rating, app access and the privacy URL before wider testing. Check any account-specific testing requirements in the console.

## Listing copy

**Pulshain** · Health & Fitness

**EN** · Training, nutrition and recovery in a local-first fitness diary.

Log sets and reps at the gym. Check your last session before the next one. Add meals and follow your week in one place. Import workouts from your phone’s health store or a compatible TCX file. Sleep and recovery require suitable sensor data. Try the sample dashboards without a Pulshain account. Open source and experimental. Estimates are for fitness use only.

**DE** · Training, Ernährung und Erholung in einem lokalen Fitnesstagebuch.

Halte Sätze und Wiederholungen fest. Schau vor dem Training nach, was du zuletzt geschafft hast. Ergänze Mahlzeiten und behalte deine Woche im Blick. Übernimm Trainings aus der Gesundheits-App deines Smartphones oder einer passenden TCX-Datei. Schlaf und Erholung brauchen geeignete Sensordaten. Teste die Beispielansichten ohne Pulshain-Konto. Die App ist quelloffen und experimentell. Schätzwerte dienen nur Fitnesszwecken.

**Reviewer path** · No Pulshain credentials needed. Select “Explore without a band” on the welcome screen to view sample dashboards. For an import test, use a test phone with a workout in Apple Health or Health Connect. Go to Activity → History → refresh. For file testing use [the synthetic TCX fixture](../test/fixtures/pulshain-demo.tcx) with timestamps adjusted to the current week.
