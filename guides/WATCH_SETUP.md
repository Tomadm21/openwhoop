# Apple Watch companion

OpenWhoop mirrors your iPhone’s daily metrics on a paired Apple Watch. The phone syncs the band and calculates the metrics. The Watch displays snapshots and caches the latest one. This build has no Watch complications or direct band pairing.

## Install from source

The [unsigned iPhone preview](IOS_SIDELOAD.md) leaves out the Watch app. To install both apps together, use a Mac, a paired Watch running watchOS 10.6 or later, and the [iOS signing guide](IOS_INSTALLATION.md).

1. Configure your identifiers in `ios/Config/Signing.xcconfig`. In Xcode open `ios/Runner.xcworkspace`. The project already contains the Watch target and embeds it in Runner.
2. Select the same development team for Runner, OpenStrapWidgetExtension and **OpenStrapWatch Watch App**. Check the App Groups capability against `APP_GROUP_IDENTIFIER` for all three targets.
3. Check that the Watch bundle ID ends in `.watchkitapp` and that `WKCompanionAppBundleIdentifier` matches the phone’s `APP_BUNDLE_IDENTIFIER`.
4. Install Runner on the iPhone. To launch the Watch app from Xcode, select the **OpenStrapWatch Watch App** scheme and the paired Watch as the destination.
5. Sync on the iPhone and open the companion on the Watch. The first snapshot may be empty until the phone has data. If a refresh stalls, keep the phone app open and bring the Watch app back to the foreground.

## How updates arrive

[WatchBridge](../ios/WatchBridge.swift) sends the phone snapshot over WatchConnectivity. [WatchStore](../ios/OpenStrapWatch%20Watch%20App/WatchStore.swift) requests the latest values when activated and saves updates in local preferences. [WatchMetrics](../ios/OpenStrapWatch%20Watch%20App/WatchMetrics.swift) reads that snapshot for the SwiftUI view.
