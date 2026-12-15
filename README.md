# <img src="docs/brand/openwhoop.svg" width="40" height="40" align="absmiddle" alt=""> OpenWhoop

**An open-source companion for WHOOP on Android and iPhone.** Sync over Bluetooth, see how you slept and plan your next workout. Your phone computes the metrics and stores the history locally.

[Get started](#get-started) · [Deutsch](README.de.md) · [Device compatibility](#whoop-firmware-compatibility) · [Privacy](PRIVACY.md) · [Contribute](#help-improve-openwhoop)

![Today, Activity, Nutrition and Statistics in OpenWhoop with demo data](docs/brand/dashboard-en.png)

> [!IMPORTANT]
> **Check your firmware before pairing.** Users report missing history or live readings on some WHOOP 5.0 and MG bands running 50.43.1.0 or 50.43.2.0. The official app can install updates automatically. [Read the evidence and limitations](#whoop-firmware-compatibility).

## What you can do

- **Review a night.** Explore sleep stages, resting heart rate and HRV. Recovery needs a personal baseline, so a new installation can show “Calibrating”.
- **Plan a strength session.** Review six weeks of training, preview suggested exercise or set changes and decide which to keep.
- **Record a workout.** Follow heart-rate zones, log sets or record an outdoor route and export it as GPX.
- **Keep control of your data.** Core tracking works without an OpenWhoop account. Export a backup or use optional integrations described in the [privacy policy](PRIVACY.md).

OpenWhoop is maintained by [Tomadm21](https://github.com/Tomadm21) and builds on [OpenStrap Edge](https://github.com/OpenStrap/edge). This version focuses on German localization, strength planning and local coaching. The preview shows actual Flutter screens rendered with demo data.

## Get started

Build from source with **Flutter 3.41.6** and a physical phone. Android needs the Android SDK. iOS needs macOS, Xcode, CocoaPods and [your own signing configuration](guides/IOS_INSTALLATION.md).

```sh
git clone https://github.com/Tomadm21/openwhoop.git
cd openwhoop
flutter doctor
flutter pub get --enforce-lockfile
flutter devices
flutter run --release
```

OpenWhoop uses the app ID `de.tomadm.openwhoop` by default. Back up your existing app before switching. Separate installations do not share their databases automatically.

**Devices.** WHOOP 4.0, 5.0 and MG are the primary targets. Support for other wearables varies. See [features and experimental devices](docs/FEATURES.md).

**Developers.** The app pins [protocol](https://github.com/Tomadm21/openwhoop/tree/protocol) and [analytics](https://github.com/Tomadm21/analytics) to exact Git commits. See the [build guide](docs/DEVELOPMENT.md) and [test workflow](https://github.com/Tomadm21/openwhoop/actions/workflows/test.yml).

## Help improve OpenWhoop

If OpenWhoop is useful to you, **star this repository** to help others find it. Here are three ways to contribute.

1. [Report compatibility](https://github.com/Tomadm21/openwhoop/issues/new?template=compatibility.yml) with your band model, firmware, phone OS and which sync features worked.
2. [Report a bug](https://github.com/Tomadm21/openwhoop/issues/new?template=bug_report.yml) or [a questionable metric](https://github.com/Tomadm21/openwhoop/issues/new?template=wrong_number.yml).
3. [Contribute a fix or translation](CONTRIBUTING.md). Include a small regression test for behavior changes.

**Keep personal data private.** Never upload a diagnostic ZIP, a backup, a device identifier or health records to a public issue. See [security reporting](SECURITY.md) for sensitive problems.

## Guides

- [Development: build and run from source](docs/DEVELOPMENT.md)
- [Features](docs/FEATURES.md)
- [iOS installation](guides/IOS_INSTALLATION.md)
- [iOS sideload](guides/IOS_SIDELOAD.md)
- [iOS Shortcuts](guides/IOS_SHORTCUTS.md)
- [Apple Watch setup](guides/WATCH_SETUP.md)
- [AI coach](guides/AI_COACH.md)
- [Tasker integration](guides/TASKER_INTEGRATION.md)
- [Buzz meanings](guides/BUZZ_MEANINGS.md)
- [Writing a device adapter](docs/ADAPTERS.md)

## WHOOP firmware compatibility

Research checked on **November 9, 2026**. These are community observations, not a
complete list of affected firmware versions.

| Device / firmware | Evidence |
|---|---|
| WHOOP 5.0, **50.43.1.0** | A [November 7 OpenStrap report](https://github.com/OpenStrap/edge/issues/673) describes successful Bluetooth connections and command replies, but no history or live HR. Data resumed after the official app installed a WHOOP-signed membership token. |
| WHOOP 5.0 / MG, **50.43.2.0** | A [November 3 NOOP report](https://github.com/ryanbr/noop/issues/2890#issuecomment-6614654919) describes history stopping after the update while live HR and beat timing still worked. This is a reported sync failure; its token-related cause has not been established. |
| WHOOP MG, **50.42.1.0** | A [November 1 report](https://github.com/ryanbr/noop/issues/2890) records certificate commands and a 45-day certificate counter. It does not establish when enforcement began. |
| WHOOP 4.0 | These reports do not establish that the same signed-token restriction affects 4.0. Avoid reconnecting it to the official app too if you want to preserve open-source compatibility. |

The 50.43.1.0 report describes a device-bound token signed by WHOOP using ES256,
a public/private-key signature scheme. The band checks WHOOP's signature;
creating your own key pair cannot produce a token it will accept. The reported
failure occurs after Bluetooth connects, when the band withholds sensor data.
The reporter's token lasted about 45 days, but what happens at expiry or when
membership ends remains unverified. OpenWhoop cannot mint or renew these tokens.

**Release timing:** [users reported receiving 50.43.1.0 on October 19,
2026](https://www.reddit.com/r/whoop/comments/1xa1r58/firmware_update_available_504310/).
[WHOOP's release-notes page](https://support.whoop.com/s/article/WHOOP-5-0-MG-Firmware-Release-Notes?language=en_US)
is dated October 26, 2026 and lists 50.43.2.0 as current. WHOOP says updates are
automatic and phased, but provides no release date for each version or mention
of this restriction. **The exact rollout start and first enforcing version are
unknown.** October 19 establishes that 50.43.1.0 was available by then; October 26
is the page date, not a confirmed firmware release date.

If your band has already updated, the version alone does not prove it is locked.
If you plan to switch to OpenWhoop later, keep your band off the official WHOOP
app in the meantime. OpenWhoop cannot unlock affected firmware.
These reports do not establish a reliable downgrade.

## License and attribution

[AGPL-3.0](LICENSE) · [Third-party notices](NOTICE.md) · [Original project trademark policy](TRADEMARKS.md)

OpenWhoop is independent of OpenStrap, WHOOP and other device manufacturers. It is not an official WHOOP app. Product names belong to their respective owners.
