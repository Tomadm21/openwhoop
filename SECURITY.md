# Security Policy

## Reporting a vulnerability

Please **don't** open a public issue for a security problem.

Use [private vulnerability reporting](https://github.com/Tomadm21/pulshain/security/advisories/new)
if available. If unavailable, request a private contact channel without
disclosing the vulnerability or personal information.

## What's in scope

- Anything that discloses a user's health data off their device.
- Anything that lets a third party read, write to, or hijack the Bluetooth
  session with someone's band.
- Local data-at-rest problems: the database, exports, the App Group container,
  widget snapshots.
- Anything that causes the app to send data anywhere the user did not agree to.

## What's out of scope

- The band's own firmware. We don't ship it, can't patch it, and won't publish
  attacks against it.
- WHOOP's own apps and services. Please report those to WHOOP.
- The fact that sideloaded builds are unsigned, or that a rooted/jailbroken
  device can read app storage. Both are known properties of the distribution
  model, documented in the README.
- Metric accuracy. Wrong numbers are bugs — open a normal issue.

## Data handling

Preview 112 stores health history locally. Its offline tour reads bundled sample
screens without importing records or requesting band permissions. The preview
has no Firebase project or health database contribution endpoint configured.

Some features contact external services. Barcode lookups send product codes.
If you enable AI coaching, the provider can receive messages and selected health
context. Calendar access can add event details. Other integrations and builds
have different data flows, including optional full database contribution.

Diagnostic ZIP files are unencrypted and may contain sensitive records. Keep
them out of public issues and discussions. Read [PRIVACY.md](PRIVACY.md) before
enabling integrations or sharing files.

## Preview downloads

Use [GitHub Releases](https://github.com/Tomadm21/pulshain/releases) and compare
SHA-256 hashes before installation. Android build artifacts named
`android-for-offline-signing` are intermediate files with a temporary
certificate. Only install the maintainer-signed APK. The iPhone preview must
be signed for your device. Back up your data before changing signing identities.
