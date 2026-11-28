# Glowline companion

The iPhone side of Glowline. It reads today's activity from Apple Health and saves it to your private iCloud storage, where the Glowline Mac app picks it up and shows it as small pills on the left of the menu bar strip.

Apple Health data cannot be read on a Mac, which is why the phone has to send it.

This app is not distributed. You build it yourself and install it on your own iPhone with your own Apple developer team.

## Layout

| Folder | What it is |
|---|---|
| `Shared/` | Swift package `GlowlineHealthKit`: the `HealthSnapshot` model, its CloudKit record mapping, the `SnapshotStore` protocol (CloudKit and in-memory), pill text formatting and movement logic. iOS 17 and macOS 14. |
| `iOS/` | The SwiftUI app. `project.yml` is the source of truth; the generated `GlowlineCompanion.xcodeproj` is checked in so XcodeGen is optional. |
| `MacReceiver/` | Swift package `GlowlineHealthReceiver`: `HealthSource` loads the record, turns it into Glowline protocol lines and writes them to the Glowline socket. To be linked into the Mac app. |
| `scripts/install-device.sh` | Builds with automatic signing and installs on a connected iPhone. |

## How the data moves

1. The iPhone app asks for read access to steps, active energy, walking and running distance, stand hours and exercise minutes. It never writes to Health.
2. It registers an observer for each type and asks iOS for background delivery.
3. When iOS wakes it, the app recomputes today's totals and saves one record to the private CloudKit database: type `HealthSnapshot`, record name `latest`. Each save overwrites the previous one, so there is no history in iCloud.
4. On the Mac, `HealthSource` fetches `latest` at start, again when a silent CloudKit push arrives, and every 15 minutes as a fallback.
5. `HealthSource` sends lines like these to the Glowline socket (`~/Library/Application Support/Glowline/glowline.sock`, or `GLOWLINE_SOCK`):

```
{"id":"steps","kind":"info","op":"pill","source":"health","text":"6,240 STEPS","ttl":0,"zone":"left"}
{"id":"stand","op":"pill_rm","source":"health"}
{"op":"clear","source":"health"}
```

Only pills whose text changed are sent. A snapshot from an earlier day clears the pills. Distance is shown in miles for US and UK locales and kilometres elsewhere.

## Limits

- **About hourly in the background.** iOS wakes apps for cumulative types such as steps at most about once an hour, and may delay that further on low battery or when the phone is locked for long periods. Opening the app syncs immediately. This is an iOS limit, not a setting.
- **iOS hides read denials.** If you decline Health access, the app is not told. It only sees zeros, so it shows a hint and a link to Settings.
- **Not a movement sensor.** Because of the hourly limit, the phone cannot drive a timely "you have been sitting" alert. The Mac's own sitting timer should trigger it, and `HealthSource.onMovement` (steps went up by 30 or more between snapshots) can clear it.
- **Same Apple Account on both devices**, with iCloud turned on.

## Privacy

The numbers are stored in one place: the private CloudKit database of your own Apple Account, in a container that belongs to your developer team. No other server is contacted, there is no analytics, and the device name is deliberately not included in the record.

## Identifiers

Nothing is hardcoded. `iOS/Config/Base.xcconfig` derives everything from two values in `Local.xcconfig`, which git ignores:

| Setting | Derived value |
|---|---|
| `BUNDLE_PREFIX = com.yourname` | bundle id `com.yourname.glowline.companion` |
| | iCloud container `iCloud.com.yourname.glowline` |
| `DEVELOPMENT_TEAM` | the team that signs the app |

The container id is written into Info.plist as `GlowlineCloudContainer` and read at runtime with `GlowlineCloud.containerID()`. The Mac receiver takes it as an argument: `HealthSource(containerID:)`.

## Install on your iPhone

1. On the iPhone, turn on Developer Mode: Settings, Privacy and Security, Developer Mode. The phone restarts.
2. Connect the iPhone to the Mac with a cable, unlock it and tap Trust.
3. In Xcode, open Settings, Accounts and make sure your Apple developer account is signed in.
4. Copy `Local.xcconfig.example` to `Local.xcconfig`. Set `DEVELOPMENT_TEAM` to your team id and `BUNDLE_PREFIX` to a prefix you own.
5. Run `scripts/install-device.sh`. Xcode registers the app id, the HealthKit and iCloud capabilities, the container and a provisioning profile for your team. Pass a device identifier as the first argument if more than one iPhone is connected.
6. Open Glowline on the phone, tap Continue and allow the Health categories.
7. Check the Sync section shows iCloud as signed in and a recent last sync.

If the first build fails on signing, open `iOS/GlowlineCompanion.xcodeproj` once, select the Glowline target, Signing and Capabilities, and let Xcode repair it, then run the script again.

## Reading it on the Mac

The Mac app must be signed by the **same team** and carry the **same container** (`iCloud.<BUNDLE_PREFIX>.glowline`) in its iCloud entitlement, or CloudKit will refuse it. An ad hoc signed Mac build cannot read the data.

```swift
import GlowlineHealthReceiver

let source = HealthSource(containerID: "iCloud.com.yourname.glowline")
await source.start()
try? await HealthSubscription.register(containerID: "iCloud.com.yourname.glowline")
```

For silent pushes the Mac app also needs the push notification entitlement, a call to `NSApplication.shared.registerForRemoteNotifications()`, and to forward `application(_:didReceiveRemoteNotification:)` to `source.remoteNotificationArrived()`. Without that it still updates through the 15 minute poll.

## Development

```
cd Shared && swift test
cd MacReceiver && swift test
cd iOS && xcodebuild -project GlowlineCompanion.xcodeproj -scheme Glowline \
  -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
```

After editing `iOS/project.yml`, run `xcodegen generate` in `iOS/`.

## Not verified

The packages are unit tested and the app compiles for the simulator. Reading real Health data, background delivery, CloudKit saves, the subscription and a signed device install have not been run, because they need a signed build on a real iPhone.
