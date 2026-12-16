# Install an iPhone preview

The preview is an **unsigned IPA**. You sign it for your device using a Mac or Windows PC. For the Watch companion or full App Group support, [build with Xcode](IOS_INSTALLATION.md).

## Download

Download the unsigned iPhone ZIP from [Releases](https://github.com/Tomadm21/pulshain/releases). You can download public releases without a GitHub account. Extract the archive and check the IPA as described in step 3 below. For an unreleased test build, follow all four steps.

1. Sign in to GitHub and open [iPhone preview builds](https://github.com/Tomadm21/pulshain/actions/workflows/iphone.yml?query=branch%3Amain+is%3Asuccess).
2. Open a successful run on `main`. Under **Artifacts**, download the `Pulshain-…-unsigned` ZIP. If the artifact has expired, use a newer successful run or build from source.
3. Extract the ZIP. It contains the IPA and its SHA-256 checksum. On macOS, run `shasum -a 256 -c *.sha256` in the extracted folder.
4. Back up any existing Pulshain data. Use the same Apple account, signing tool and app identifier when updating. Keep your existing installation until you have verified your backup.

Use a USB cable and your Apple account for the signing step. Keep account credentials private.

## Option A — Sideloadly (simplest, works anywhere)

[Sideloadly](https://sideloadly.io) is a free desktop tool, no region restrictions, works
with just an Apple ID.

1. Download Sideloadly for [Windows or
   Mac](https://sideloadly.io/#download) and install it.
2. Plug your iPhone into the computer with a cable, and open Sideloadly.
3. Drag the `.ipa` file you downloaded into the Sideloadly window.

   | macOS | Windows |
   |:--:|:--:|
   | <img src="images/ios-sideload/sideloadly-macos.png" width="380"> | <img src="images/ios-sideload/sideloadly-windows.png" width="380"> |

4. Follow the tool's prompts to sign the IPA for your device.
5. Start the installation.

## Option B — AltStore Classic

[AltStore Classic](https://faq.altstore.io/altstore-classic/altserver) is the other
well-known option. It needs a small companion app (AltServer) running on your computer,
and in exchange it can re-sign the app automatically over Wi-Fi every week instead of you
having to reconnect a cable — worth it if you don't want to think about this again for a
while. Install AltServer on your computer, install AltStore on your phone through it, then
open the `.ipa` from AltStore's "My Apps" tab. Their own install walkthrough (linked above)
covers the exact clicks for Windows and Mac.

## Trust the app on your phone

If iOS asks you to trust a developer, verify that it shows your own signing identity before continuing.

| The warning you'll see | Where to fix it |
|:--:|:--:|
| <img src="images/ios-sideload/untrusted-warning.png" width="260"> | <img src="images/ios-sideload/trust-developer-settings.png" width="260"> |

Go to **Settings → General → VPN & Device Management**, find your Apple ID under
"Developer App," tap it, and tap **Trust**. Open the app again and it'll launch normally
from here on.

## Updating a preview

- Keep your signing setup consistent and renew the signature before it expires. Your signing tool shows its validity.
- Widgets and Live Activities depend on App Group access. If signing changes the group, the widget may stop receiving updates.
- The [Xcode build](IOS_INSTALLATION.md) lets you configure those entitlements and install the [Watch companion](WATCH_SETUP.md).

---
Screenshots: Sideloadly's own site, and Apple's official support documentation.
