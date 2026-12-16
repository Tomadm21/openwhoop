# Development

How to build and run OpenWhoop from source, and how the pieces fit together.
For which repo a change belongs in, and tests, see
[CONTRIBUTING.md](../CONTRIBUTING.md).

## Build and run

Needs Flutter **3.41.6** (the version CI builds with; newer 3.x releases aren't
supported yet). The `protocol` and `analytics` packages are pulled from git, pinned
to exact commits in `pubspec.yaml`, so `pub get` fetches them for you.

```bash
git clone https://github.com/Tomadm21/openwhoop.git
cd openwhoop
flutter pub get --enforce-lockfile
flutter run
```

Close the device maker's own app before you pair. Bluetooth only lets one app own a
device at a time.

iOS signing and the App Group setup for the widget and Live Activity take a few more
steps. See the [iOS signing guide](../guides/IOS_INSTALLATION.md).

The protocol package lives on the separate [protocol branch](https://github.com/Tomadm21/openwhoop/tree/protocol).
Keep this branch available. The app fetches its exact commit through Git.
The Dart package name `openstrap_edge` remains internal. Both platforms use
`de.tomadm.openwhoop` by default, with local signing overrides on iOS.

## How it works

```
wearable -> Bluetooth -> protocol decoder -> local storage -> analytics -> UI
```

- [`openstrap_protocol`](https://github.com/Tomadm21/openwhoop/tree/protocol) turns bytes from the
  device into records.
- [`openstrap_analytics`](https://github.com/Tomadm21/analytics) turns those records
  into metrics, each with its own confidence score. Nothing gets filled in when the
  data isn't there.
- This repo is the glue: Bluetooth reliability, local storage (versioned, so an
  algorithm update never silently overwrites old results), background sync, and the UI.
- Everything that matters stays on the phone.

A few rules the sync path depends on: the device clock is set on connect, history
arrives in batches that each need an acknowledgement, and every batch is saved locally
before it is acknowledged, so a crash mid-sync can't lose data. The protocol repo's
README has the details.

## Background sync

The device drains without you opening the app.

- **Android:** a foreground service with a 15-minute watchdog worker, re-attached via
  CompanionDeviceManager.
- **iOS:** a background processing task plus a light refresh task, and a separate
  restore Bluetooth central that relaunches the app when the device reconnects. Apple
  decides when those tasks run, so iOS background sync is best-effort.

## Repo layout

See [CONTRIBUTING.md](../CONTRIBUTING.md#repo-layout) and `AGENTS.md` §2.
