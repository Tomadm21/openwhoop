# Pulshain changelog

## 0.13.0 · build 113 · unreleased

- Choose a single workout source from Activity → History → Watch. Filter by Garmin Connect, Google Health (Fitbit), Samsung Health or Apple Watch on iPhone. The experimental Garmin Bluetooth picker is also available there.
- Refresh workouts from Apple Health or Health Connect with hourly import off.
- In Activity → History, select a TCX activity file up to 6 MiB. Confirm the summary import. Running, cycling and other activities require a lap start and a final trackpoint time with time zones. Duration spans the first lap start to the last recorded point including pauses. History shows the last 31 days. Reimporting the same sport and start second updates its row. Avoid importing the same workout through a health store and a file.
- Preview a seven-day step card from My week, then share it or just the app link. Missing days stay blank.
- See the [device guide](guides/WEARABLES.md) for what each integration can read.

## 0.13.0 · preview 112 · 2026-12-16

First public Pulshain preview, based on OpenStrap Edge. [Source for build 112](https://github.com/Tomadm21/pulshain/tree/6a13bb782e5742f1a7701965fdc5b860d4db908e).

- Explore Today, Activity, Nutrition and Statistics from the welcome screen without pairing. The sample captures support swipe and zoom. Captures are German or English, with navigation in eight languages.
- Review sleep and recovery, plan strength sessions, log food and compare trends.
- Use the independent Pulshain app identifier and runner icon. Existing installations with other identifiers have separate data.
- The preview builds have no configured Firebase project or health database contribution endpoint.

### Known limitations

This is an experimental fitness preview. The full automated suite has known failures, including navigation, localized content and small-screen layout checks. Physical-device validation is pending. Keep backups. Live readings or history can be unavailable on some firmware versions. The unsigned iPhone preview requires personal signing and omits the Watch companion.

[Compatibility](README.md#whoop-firmware-compatibility) · [Privacy](PRIVACY.md) · [Notices](NOTICE.md)
