# Glowline companion

The iPhone side of Glowline. It reads the kinds of Apple Health data you choose, plus this iPhone's battery state, and saves them to your private iCloud storage, where the Glowline Mac app picks them up and shows them as small pills on the menu bar strip. It also adds a Send to Glowline action to the Shortcuts app.

Apple Health data cannot be read on a Mac, which is why the phone has to send it.

This app is not distributed. You build it yourself and install it on your own iPhone with your own Apple developer team.

## Layout

| Folder | What it is |
|---|---|
| `Shared/` | Swift package `GlowlineHealthKit`: the `HealthSnapshot` model, the list of metrics and share settings, CloudKit record mapping, the `SnapshotStore` and `MessageStore` protocols (CloudKit and in-memory), readings, pill text formatting, sleep and movement logic. iOS 17 and macOS 14. |
| `iOS/` | The SwiftUI app. `project.yml` is the source of truth; the Xcode project is generated from it with XcodeGen (`brew install xcodegen`) and is not checked in. |
| `MacReceiver/` | Swift package `GlowlineHealthReceiver`: `HealthSource` loads the record and the phone's messages, publishes readings, and turns both into Glowline protocol lines. Linked into the Mac app. |
| `scripts/install-device.sh` | Builds with automatic signing and installs on a connected iPhone. |

## How the data moves

1. The iPhone app asks for read access to the kinds of data that are switched on under What to share. It never writes to Health.
2. It registers an observer for each shared type and asks iOS for background delivery.
3. When iOS wakes it, the app recomputes today's totals and saves one record to the private CloudKit database: type `HealthSnapshot`, record name `latest`. Each save overwrites the previous one, so there is no history in iCloud.
4. On the Mac, `HealthSource` fetches `latest` at start, again when a silent CloudKit push arrives, and every 15 minutes as a fallback.
5. `HealthSource` sends lines like these to the Glowline socket (`~/Library/Application Support/Glowline/glowline.sock`, or `GLOWLINE_SOCK`):

```
{"id":"steps","kind":"info","op":"pill","source":"health","text":"6,240 STEPS","ttl":0,"zone":"left"}
{"id":"stand","op":"pill_rm","source":"health"}
{"op":"clear","source":"health"}
```

Only pills whose text changed are sent. A snapshot from an earlier day clears the pills. Distance is shown in miles for US and UK locales and kilometres elsewhere.

## What can be shared

Each kind has its own switch in the iPhone app under What to share. The first five are on by default; the rest are off until you turn them on, and iOS asks for each new kind once.

| Id | What | Pill example |
|---|---|---|
| `steps` | Steps today | `6,240 STEPS` |
| `energy` | Active energy today | `410 KCAL` |
| `distance` | Walking and running distance today | `4.1 KM` |
| `stand` | Stand hours today | `7 STAND HR` |
| `exercise` | Exercise minutes today | `22 EXERCISE MIN` |
| `sleep` | Time asleep in the night that ended today, overlapping sources merged | `7H 32M SLEEP` |
| `restingHeart` | Most recent resting heart rate | `55 RESTING BPM` |
| `heart` | Most recent heart rate | `64 BPM` |
| `walkingHeart` | Most recent walking average | `95 WALKING BPM` |
| `workouts` | Workouts today, as minutes, or the count when there are no minutes | `45 WORKOUT MIN` |
| `mindful` | Mindful minutes today | `10 MINDFUL MIN` |
| `water` | Water logged today, litres or US fluid ounces | `1.5 L WATER` |
| `flights` | Flights climbed today | `8 FLIGHTS` |
| `battery` | This iPhone's charge, charging state and Low Power Mode | `80% PHONE CHARGING` |

Values that are not shared, or that Health has no data for, are left out of the record. The record also carries a `shared` list of ids, so a value that was shared earlier is ignored once its switch is off. Records written by an older version of the app have no list and are read as the first five.

## Send to Glowline from Shortcuts

The app adds two actions to the Shortcuts app:

- **Send to Glowline**: text, a style (Info, Working, Needs you, Blocked, Critical, Done) and optional seconds to show (15 by default, up to an hour). Use it in an automation such as arriving home, a Focus turning on, an alarm being stopped or a timer ending.
- **Sync Glowline**: reads the shared values and the battery state now. An automation on battery level can run it so the Mac sees a low battery.

A message is appended to one small record in the same private database: type `Inbox`, record name `inbox`, holding at most 20 messages and nothing older than a day. The Mac shows each message once as a pill from the source `phone`, in the centre zone, then removes it from the record. A message that is more than 15 minutes old when the Mac sees it is dropped without being shown.

```
{"id":"msg-1a2b3c4d","kind":"done","op":"pill","source":"phone","text":"Arrived home","ttl":20,"zone":"center"}
```

## Using the receiver from the Mac app

```swift
let source = HealthSource(containerID: id)
await source.onReadings { readings in }
await source.onMovement { snapshot in }
await source.start(pollEvery: 300)
```

- `HealthSource(containerID:)` reads both the snapshot and the phone's messages. `HealthSource(store:messages:sink:locale:clock:)` takes the stores separately; without `messages` no phone messages are read.
- `readings` and `onReadings` give every shared value as a `HealthReading`: `id`, `label`, `value`, `text` (the formatted value), `unit`, `icon` (a suggested emoji) and `goal`, plus `pillText`. It mirrors `Reading` in the Mac app's core package, which this package does not depend on.
- `refresh()` and `remoteNotificationArrived()` load the snapshot and then the messages.
- `lastError` and `lastMessageError` hold the last failure of each.

## Logging water from the Mac

Health cannot be written from a Mac, so the Mac leaves a request and the iPhone writes it.

- The Mac appends an entry (a UUID, `water`, millilitres, the time it was logged) to one record, type `Requests`, name `requests`, in the private database. It holds at most 50 entries.
- The iPhone app, with "Log water from the Mac" switched on under What to share, takes the waiting entries at the start of every sync: when the app opens, when Health wakes it, when the Sync Glowline action runs, and when a silent push for that record arrives. It saves each as a dietary water sample at the entry's own time, marks the entry done, and syncs the totals.
- Each sample carries the entry's id as its sync identifier, and the app looks for that id before saving, so an entry is never written twice.
- The switch asks iOS for permission to write water. Nothing else is ever written to Health.
- The silent push needs the push entitlement, which `project.yml` adds. If Xcode cannot add that capability to your signing profile (for example when no Apple account is signed in to Xcode), `scripts/install-device.sh` says so and builds without it; entries are then written when the app next runs. Sign in under Xcode, Settings, Accounts and run the script again to get the push. `NO_PUSH=1` skips the push on purpose. iOS decides when to deliver it and may hold it back on low battery. Health is also unreadable and unwritable while the phone is locked, so an entry that arrives then is written at the next sync after unlocking.
- The app can also log directly: buttons on its main screen, and a "Log Water" action for Shortcuts.

## Limits

- **Up to a minute for messages.** A message from Shortcuts reaches the Mac at its next check, which the Mac app runs every minute unless a silent push arrives first.
- **Battery is not live.** iOS does not wake apps when the battery changes, so the level is as old as the last sync.
- **Sync Glowline may read nothing while the phone is locked**, because iOS keeps Health data encrypted then.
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
6. Open Glowline on the phone, tap Continue and allow the Health categories. Each kind you later switch on under What to share brings up the same sheet once more.
7. Check the Sync section shows iCloud as signed in and a recent last sync.

If the first build fails on signing, open `iOS/GlowlineCompanion.xcodeproj` once, select the Glowline target, Signing and Capabilities, and let Xcode repair it, then run the script again.

## Reading it on the Mac

The Mac app has this built in as the `health` source. Build it with `scripts/bundle-signed.sh` from the repository root, which signs it with the same team and the same container (`iCloud.<BUNDLE_PREFIX>.glowline`), then switch on "Health from iPhone" in its menu. An ad hoc signed Mac build cannot read the data. `docs/health.md` has the details and the list of states.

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

The packages are unit tested and the app compiles for the simulator. The first five values have synced from a real iPhone to a Mac. The newer kinds of data, the battery state, the Shortcuts actions, the message record and silent pushes have not yet been run on a device. Writing water to Health, the request record and the push that wakes the phone for it are unit tested in their pure parts only.
