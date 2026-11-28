# Health and messages from your iPhone

Apple Health cannot be read on a Mac. The iPhone app in `companion/` reads the figures you choose to share and saves them to your own private iCloud database. The Mac app reads that record and shows each figure as its own dim pill in the left zone, from a built in source named `health`.

Steps, active energy, distance, stand hours and exercise minutes are shared from the start. Sleep last night, resting, latest and walking heart rate, workouts, mindful minutes, water, flights climbed and the phone's battery are off until you switch them on in the iPhone app under "What to share". Every shared figure gets its own switch, zone and position in Settings, Pills (`health/steps`, `health/sleep`, `health/battery` and so on), and value rules can judge each one. It is off until you turn it on in the menu ("Health from iPhone") or in Settings, Sources.

There are three builds, and only one of them can reach your iCloud database.

**Downloaded build (the releases page).** Signed and notarized by the project, so it opens without a warning. It cannot show iPhone health: iCloud only lets apps signed by the same developer team share a database, and the phone app is one you build with your own team. With health switched on it shows one state, saying that iPhone health needs a copy you build and sign yourself, and no pills. Everything else works.

**Plain build (`scripts/bundle.sh`).** Ad hoc signed, needs no Apple account. The same as the download: everything works except health.

**Signed build (`scripts/bundle-signed.sh`).** For people with an Apple developer team.

1. Install the iPhone app first, following `companion/README.md`. That creates `companion/Local.xcconfig` with your `DEVELOPMENT_TEAM` and `BUNDLE_PREFIX`. The file is not tracked by git.
2. Sign in to your Apple account in Xcode, Settings, Accounts, and install XcodeGen (`brew install xcodegen`).
3. Run `scripts/bundle-signed.sh`. It asks Xcode for a development profile for `<prefix>.glowline` with the container `iCloud.<prefix>.glowline` (the same container the iPhone app uses), then builds the app as usual and signs it with that profile. The first run registers the app identifier and this Mac with your team.
4. Start `dist/Glowline.app` and switch health on.

The Mac must be signed in to the same Apple account as the iPhone. The signed build is not sandboxed, so the socket, the rules file and your settings stay where they are in both builds.

`glowline status` reports where health stands under `health`:

| State | Meaning |
|---|---|
| `off` | Switched off |
| `unsigned` | This build cannot reach your iCloud database (a download or a plain build). Use the signed build |
| `signedOut` | This Mac is not signed in to iCloud |
| `checking` | First read in progress |
| `waiting` | No record yet. Open Glowline on the iPhone and allow Health |
| `stale` | The last record is from an earlier day. No pills until the phone syncs today |
| `live` | Showing today's figures |
| `error` | iCloud refused or did not answer. `problem` carries the reason. Glowline tries again every minute |

Things to know:

- **The figures are about an hour behind.** iOS wakes the iPhone app roughly hourly in the background. Opening it syncs at once.
- **Updates arrive by push, with a check every minute as a fallback.**
- **The phone's battery is only as fresh as the last sync.** iOS does not wake the app when the charge changes.
- **Moving clears the sitting reminder.** A gain of 30 steps or more between two updates restarts the sitting clock.
- **A new app identifier can take a while to work.** Right after the first signed build, iCloud may answer "Invalid bundle ID for container" until Apple's servers have caught up. Leave health on; it recovers by itself.
- **Time zones.** A record counts as today's for 24 hours from the start of the phone's day, so a phone in another time zone than the Mac still shows.
- **Figures stay local.** `glowline status` shows health pills with their text hidden, and nothing is logged.
- `GLOWLINE_HEALTH_FILE=/path/to/snapshot.json` makes any build read a JSON snapshot from a file, for trying the layout without an iPhone. `GLOWLINE_HEALTH_POLL` sets the check interval in seconds, and `GLOWLINE_PHONE_FILE` does the same for phone messages (a JSON list of `id`, `text`, `kind`, `seconds`, `createdAt`).

## History and charts

The record the iPhone keeps up to date holds today only. Charts need the past, which is a separate, optional export.

On the iPhone, open What to share and turn on Share history. The app then reads, for each value that is switched on:

- one figure per day for as far back as Health has data, up to ten years: the sum for steps, energy, distance, stand hours, exercise, flights, water, mindful minutes and workout minutes; the average, lowest and highest for resting, walking and plain heart rate; the total asleep for each night
- one figure per hour for the last 14 days, so the Day view can show how today went

Each value becomes one small compressed file stored on its own `History` record in your private iCloud database. A full export runs once; after that each sync rereads only the last three days, which also picks up data an Apple Watch delivers late. All values together come to a few hundred kilobytes. Turning Share history off deletes those records from iCloud, and turning one value off deletes that value's record.

The Mac fetches the records when a health chart is opened and at most every 30 minutes otherwise, and keeps a copy in the `history/phone` folder inside the Glowline folder so charts open at once. Today's bar in a chart uses the newer figure from the pill, since the export can be up to an hour behind.

Limits worth knowing:

- iOS wakes the app for Health changes about once an hour at best, so history trails by up to that long.
- The first export reads years of samples and is best left to finish with the app open.
- Days belong to the time zone the iPhone was in when it exported. Travelling shifts where a day starts, and the export starts over in the new zone.
- Sleep is counted for the night that ends on a given morning, between 18:00 the evening before and 14:00 that day.
- History numbers never appear in `glowline status`, in `glowline history status` or in any log.

Without Share history, the Mac still records what it sees: every value pill is sampled once a minute into the `history/local` folder, so a chart fills in from the moment a pill first appears. `glowline history clear` or Settings, Pills, Delete history removes both folders; the iPhone's copy returns at the next fetch unless Share history is switched off on the phone.
## Logging water

Apple Health cannot be written from a Mac either, so the iPhone does the writing. You log on the Mac, the bar shows it at once, and the phone saves it to Health when it next runs.

```
glowline water 250
glowline water 8oz
glowline water "1 glass"
glowline water undo
glowline water glass 300
```

- **On the phone, once:** open Glowline, What to share, and switch on "Log water from the Mac". iOS asks for permission to write water. It is the only thing Glowline writes to Health. The switch also turns on sharing of the water total.
- **On the bar:** a left click on the water pill logs one glass (250 ml unless you change it with `glowline water glass`). A right click offers the glass, 250 ml and 500 ml (8 and 16 fl oz where US units are used) and "Undo Last".
- **Amounts:** a plain number is millilitres. `ml`, `cl`, `dl`, `l`, `oz`, `cup` and `glass` are understood. One entry is at most 5000 ml.
- **What you see while it travels:** the pill shows the Health total plus what you logged, with an hourglass next to the drop until the phone confirms. The entry keeps the time you logged it, so it lands on the right day in Health.
- **How long it takes:** instant on the bar. The phone is woken by a silent push, usually within seconds to a few minutes, but iOS does not promise when, and Health is locked while the phone is locked. At worst the entry is written the next time the phone is unlocked and the app runs: its hourly background wake, opening the app, or a Sync Glowline automation. An iPhone build made without the push capability (the install script says when it does that) always takes this slower path.
- **Undo** removes the last entry only while the phone has not written it. After that, delete it in the Health app.
- **Never twice:** each entry carries an id that the phone stores with the Health sample and checks before saving, so a retry cannot write the same drink again.
- **If the phone never shows up:** after 24 hours an unconfirmed entry is no longer counted, and the pill says the phone has not synced instead of keeping a total Health does not have.
- **Offline:** entries logged while iCloud cannot be reached are kept on the Mac and sent at the next check.
- **Goal and rules:** the daily goal is 2000 ml (Settings, Pills, Daily goals). Two example rules are added once: goal reached shows a check mark, and under 1000 ml after 15:00 shows a warning sign. Rules judge the water pill in millilitres whatever unit it is shown in.
- **On the phone itself:** the app has buttons to log a drink directly, and a "Log Water" action for Shortcuts, the Action button and Siri.
- **Signed build only.** The plain `scripts/bundle.sh` build cannot reach iCloud, so `glowline water` answers that it needs the signed build.
- For trying it without an iPhone, `GLOWLINE_INTAKE_FILE=/path/to/queue.json` stands in for the iCloud record when `GLOWLINE_HEALTH_FILE` is set.

## Messages from your iPhone

The iPhone app adds a "Send to Glowline" action to Shortcuts, with a text, a style and how many seconds to show. Put it in any automation: arriving home, battery below 20%, a Focus switching on, a timer ending. The message travels through the same private iCloud database, and the Mac shows it as a pill in the center zone from the source `phone`, then removes it from iCloud.

- Phone messages need "Health from iPhone" switched on and the signed build, because they use the same iCloud connection. They keep arriving even if every health pill is switched off.
- `phone` is a normal source: switch it off in Settings, Sources, move it to another zone, or write rules for it. The example rule that turns "failed" red applies to it too.
- A message older than 15 minutes when the Mac reads it is dropped, so a Mac that was asleep does not wake to a pile of old pills.
- Without a push, a message can take up to a minute to appear.
