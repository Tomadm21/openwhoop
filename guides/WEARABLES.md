# Bring your workouts to Pulshain

Start with the data you need. A watch can support one path without supporting the others. The manufacturer, firmware, region, phone permissions and export settings all matter.

| What you have | What to do | What you get |
| --- | --- | --- |
| A watch or ring whose app writes workouts to Apple Health or Health Connect | Enable workout export in the manufacturer app. Check for the session in the phone's health store. In Pulshain open Activity → History, enable import in preview 112 and tap refresh. In build 113 the refresh action also works with hourly import off. | Workouts with times and source. Distance, steps and calories depend on what was recorded. Routes may be available on iPhone. |
| A TCX export from a watch, cycling computer or training service | In build 113, open Activity → History → Import TCX file. Choose an activity file up to 6 MiB and confirm. | Session summaries only. No GPS, heart rate, strain or sleep. Use one import path per workout to avoid duplicates. |
| A Bluetooth pulse sensor or watch with HR broadcast mode | Enable broadcasting on the device. In Devices, add a heart rate sensor and keep the app open. Look for Bluetooth Heart Rate Service 180D and Heart Rate Measurement 2A37 in the device documentation. | Live heart rate. Beat intervals only if transmitted. On iOS keep Pulshain in the foreground for this path. |
| A compatible WHOOP 4.0, 5.0 or MG | Check [firmware limitations](../README.md#whoop-firmware-compatibility) before pairing in Devices. | Direct sync. History, overnight data and derived metrics depend on available readings and firmware. |
| An Apple Watch | For imported workouts use Apple Health. For the companion see [Watch setup](WATCH_SETUP.md). | The unsigned iPhone preview omits the companion. |

For a Garmin, Polar, Fitbit, Samsung, Amazfit or similar device, check the exact model and companion app for the options above. A brand name alone does not establish support. A Bluetooth connection to the vendor app does not guarantee open broadcasting.

## Choose one source in build 113

In Activity → History, tap **Watch** (German **Uhr**). Select an app for a single import. This does not change automatic import. Turn off the hourly check mark if you want to use only manual imports. Refresh and hourly import still cover all writers.

- **Apple Watch** uses HealthKit on iPhone. Only workouts carrying a Watch product type qualify. Manually entered sessions and copies rewritten by a phone app may be absent. The Watch app itself is optional for this path.
- **Garmin Connect**, **Google Health (Fitbit)** and **Samsung Health** match the original app identifier in Health Connect or Apple Health. First confirm that a workout is actually visible there under that source. Support varies by app, platform and region. A bridge writing under its own name requires the general refresh.
- **Garmin via Bluetooth** opens the existing sensor picker. Select Garmin and follow the pairing instructions. This experimental connection reads supported monitoring files and is separate from the Garmin Connect workout import. Hardware validation is pending.

These selections do not sign in to a manufacturer account. Use TCX for an exportable workout when the app cannot share it with the phone's health store.

## Check a new device

1. Record a short walk. Note the local start and end time. Use only one import path.
2. Check Activity → History for one entry from the expected source. Repeat the import. Check that the same entry is updated.
3. For TCX use UTF-8 XML containing Activities, a sport of Running, Biking or Other, a first Lap StartTime and a final trackpoint Time with UTC or offset. The summary spans the two timestamps including pauses. Totals require values from every lap. Reimport uses sport and UTC start second as identity. Deleting a row blocks repeat imports of that identity. History shows the latest 31 days.
4. If something fails, [report compatibility](https://github.com/Tomadm21/pulshain/issues/new?template=compatibility.yml) with model, firmware, OS, build, path and which fields appeared. Keep raw exports, serial numbers, routes and health records private.

Developers adding a direct connection should read the [adapter guide](../docs/ADAPTERS.md).
