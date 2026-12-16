<p align="center"><img src="docs/brand/tempo.png" width="88" height="88" alt=""></p>
<h1 align="center">OpenWhoop</h1>
<p align="center"><strong>An open-source WHOOP companion for iPhone and Android.</strong><br>
Track sleep, recovery and strength training. Your phone syncs over Bluetooth and computes your metrics locally. No OpenWhoop account required.</p>
<p align="center"><a href="guides/IOS_SIDELOAD.md">iPhone preview</a> &nbsp;·&nbsp; <a href="#build-from-source">Build from source</a> &nbsp;·&nbsp; <a href="#whoop-firmware-compatibility">Device compatibility</a> &nbsp;·&nbsp; <a href="PRIVACY.md">Privacy</a> &nbsp;·&nbsp; <a href="README.de.md">Deutsch</a></p>

![Today, Activity, Nutrition and Statistics in OpenWhoop with demo data](docs/brand/dashboard-en.png)

> [!IMPORTANT]
> **Check your firmware before pairing.** Users report missing history or live readings on some WHOOP 5.0 and MG bands running 50.43.1.0 or 50.43.2.0. The official app can install updates automatically. [Read the evidence and limitations](#whoop-firmware-compatibility).

## From last night to your next workout

| In the app | What you can do |
| --- | --- |
| **Today** | Review sleep stages, resting heart rate and HRV. Recovery shows “Calibrating” while your personal baseline builds. |
| **Activity** | Log sets and reps, follow heart-rate zones or export an outdoor route as GPX. Review six weeks of lifting before changing your plan. |
| **Nutrition** | Log meals and compare protein and energy intake with your training goals. |
| **Statistics** | Compare trends in sleep, recovery and training load across weeks. |

[Explore the features](docs/FEATURES.md) · [Full-size demo screens](docs/brand/dashboard) · [Report device compatibility](https://github.com/Tomadm21/openwhoop/issues/new?template=compatibility.yml)

## Get started

Back up existing data before switching apps or signing identities. The default app ID is `de.tomadm.openwhoop`. Separate installations have separate databases.

| Platform | Installation |
| --- | --- |
| **iPhone · preview** | [Download and sign an unsigned IPA](guides/IOS_SIDELOAD.md) with a Mac or Windows PC. Requires GitHub sign-in for the download. The preview omits the Watch app. |
| **iPhone + Apple Watch** | [Configure signing in Xcode](guides/IOS_INSTALLATION.md) on a Mac with CocoaPods, then [set up the Watch](guides/WATCH_SETUP.md). |
| **Android** | Install the Android SDK, enable USB debugging and connect your phone. Use the commands below. |

### Build from source

Use [Flutter 3.41.6](https://docs.flutter.dev/install/archive) and a physical phone for Bluetooth. For iOS, configure signing after cloning and before running the app.

```sh
git clone https://github.com/Tomadm21/openwhoop.git
cd openwhoop
flutter doctor
flutter pub get --enforce-lockfile
flutter devices
flutter run --release
```

**Devices.** WHOOP 4.0, 5.0 and MG are the primary targets. Support for other wearables varies. See [features and experimental devices](docs/FEATURES.md).

**Developers.** The app pins [protocol](https://github.com/Tomadm21/openwhoop/tree/protocol) and [analytics](https://github.com/Tomadm21/analytics) to exact Git commits. See the [build guide](docs/DEVELOPMENT.md) and [test workflow](https://github.com/Tomadm21/openwhoop/actions/workflows/test.yml).

## Help improve OpenWhoop

If OpenWhoop is useful to you, **star this repository** to help others find it. Here are three ways to contribute.

1. [Report compatibility](https://github.com/Tomadm21/openwhoop/issues/new?template=compatibility.yml) with your band model, firmware, phone OS and which sync features worked.
2. [Report a bug](https://github.com/Tomadm21/openwhoop/issues/new?template=bug_report.yml) or [a questionable metric](https://github.com/Tomadm21/openwhoop/issues/new?template=wrong_number.yml).
3. [Contribute a fix or translation](CONTRIBUTING.md). Include a small regression test for behavior changes.

**Keep personal data private.** Never upload a diagnostic ZIP, a backup, a device identifier or health records to a public issue. See [security reporting](SECURITY.md) for sensitive problems.

<details>
<summary><strong>All guides</strong></summary>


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

</details>

## WHOOP firmware compatibility

Research checked on **November 9, 2026**. These are community observations, not a
complete list of affected firmware versions.

| Device / firmware | Evidence |
|---|---|
| WHOOP 5.0, **50.43.1.0** | A [November 7 OpenStrap report](https://github.com/OpenStrap/edge/issues/673) describes successful Bluetooth connections and command replies, but no history or live HR. Data resumed after the official app installed a WHOOP-signed membership token. |
| WHOOP 5.0 / MG, **50.43.2.0** | A [November 3 NOOP report](https://github.com/ryanbr/noop/issues/2890#issuecomment-6614654919) describes history stopping after the update while live HR and beat timing still worked. This is a reported sync failure; its token-related cause has not been established. |
| WHOOP MG, **50.42.1.0** | A [November 1 report](https://github.com/ryanbr/noop/issues/2890) records certificate commands and a 45-day certificate counter. It does not establish when enforcement began. |
| WHOOP 4.0 | These reports do not establish that the same signed-token restriction affects 4.0. Avoid reconnecting it to the official app too if you want to preserve open-source compatibility. |

<details>
<summary>How the firmware restriction works and when it appeared</summary>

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

</details>

## License and attribution

[Tomadm21](https://github.com/Tomadm21) maintains OpenWhoop as an independent project based on [OpenStrap Edge](https://github.com/OpenStrap/edge). This version focuses on German localization, strength planning and local coaching.

[AGPL-3.0](LICENSE) · [Third-party notices](NOTICE.md) · [Original project trademark policy](TRADEMARKS.md)

OpenWhoop is independent of OpenStrap, WHOOP and other device manufacturers. It is not an official WHOOP app. Product names belong to their respective owners.
