# Health and messages from your iPhone

Apple Health cannot be read on a Mac. The iPhone app in `companion/` reads the figures you choose to share and saves them to your own private iCloud database. The Mac app reads that record and shows each figure as its own dim pill in the left zone, from a built in source named `health`.

Steps, active energy, distance, stand hours and exercise minutes are shared from the start. Sleep last night, resting, latest and walking heart rate, workouts, mindful minutes, water, flights climbed and the phone's battery are off until you switch them on in the iPhone app under "What to share". Every shared figure gets its own switch, zone and position in Settings, Pills (`health/steps`, `health/sleep`, `health/battery` and so on), and value rules can judge each one. It is off until you turn it on in the menu ("Health from iPhone") or in Settings, Sources.

There are two builds, and only one of them can reach iCloud.

**Plain build (`scripts/bundle.sh`).** Ad hoc signed, needs no Apple account. Everything works except health: iCloud only talks to apps signed by a developer team. With health switched on, this build shows one state, "Needs a signed build", and no pills.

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
| `unsigned` | This build cannot reach iCloud. Use the signed build |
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

## Messages from your iPhone

The iPhone app adds a "Send to Glowline" action to Shortcuts, with a text, a style and how many seconds to show. Put it in any automation: arriving home, battery below 20%, a Focus switching on, a timer ending. The message travels through the same private iCloud database, and the Mac shows it as a pill in the center zone from the source `phone`, then removes it from iCloud.

- Phone messages need "Health from iPhone" switched on and the signed build, because they use the same iCloud connection. They keep arriving even if every health pill is switched off.
- `phone` is a normal source: switch it off in Settings, Sources, move it to another zone, or write rules for it. The example rule that turns "failed" red applies to it too.
- A message older than 15 minutes when the Mac reads it is dropped, so a Mac that was asleep does not wake to a pile of old pills.
- Without a push, a message can take up to a minute to appear.
