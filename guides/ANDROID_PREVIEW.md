# Install the Android preview

1. Back up your data first. Open [Pulshain Releases](https://github.com/Tomadm21/pulshain/releases) on your phone. Select the APK for preview 112. If it is unavailable, [build from source](../README.md#build-from-source).
2. Compare the APK's SHA-256 with the published checksum. If it differs, stop. The signing certificate SHA-256 below identifies the publisher key used for Pulshain previews. On a computer with Android build tools you can check it with `apksigner verify --print-certs Pulshain-0.13.0-112.apk`.
3. Open the APK. If prompted, allow installs for the downloading app only for this installation, then turn that permission back off. Keep Play Protect enabled. If Android rejects an update, preserve your data and check the package and signing certificate before proceeding.
4. Choose **Explore without a band** for a sample tour. Read the [firmware notes](../README.md#whoop-firmware-compatibility) before pairing a real band.

The package ID is `de.tomadm.pulshain`. The signing certificate SHA-256 is
`57f39922ab5ef7af6caa79e19a312e9d376e2a55cf578e21e7f9871b39ab3e99`.

This is a pre-release for testing. Health metrics are estimates. Do not rely on the app for medical decisions.
