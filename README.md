# Glowline

A thin strip of light along the top edge of your Mac's screen, plus small pills in the menu bar, that any tool can drive. Agents working, something waiting for you, a build that broke: you see it at a glance without a window or a notification.

Glowline draws in its own click-through layer above the menu bar. It moves nothing, takes no focus, and is invisible when nothing is happening.

## What you get

- **Strip effects**: `working` (two comets), `rainbow`, `needs` (chase lights), `blocked` (red, breathing), `critical` (strobe and a red wash over the menu bar), `done` (green burst that fades), `idle` (nothing).
- **Pills**: short labels in three zones of the menu bar. The center zone is for live work, the left and right zones are dimmer and meant for ambient information.
- **Many sources at once**: every sender names itself. The most urgent strip effect across all sources wins, in this order: critical, blocked, needs, working, rainbow, done, idle.
- **Your rules**: mute a source, restyle its pills, escalate a message to a strip effect, set quiet hours. Edit them in Settings or in a JSON file.
- **A calendar countdown** (off until you turn it on): your next event today, such as `STANDUP IN 12 MIN`.
- **A sitting reminder**: after 60 minutes at the keyboard without a 5 minute break, a slow orange wave and a `SITTING 60 MIN, MOVE` pill appear. They clear after a break.

## Build and run

Requires macOS 14 or later and Xcode's command line tools.

```
swift build
swift test
scripts/bundle.sh
open dist/Glowline.app
```

`scripts/bundle.sh` writes `dist/Glowline.app` (ad hoc signed, not notarized) with the command line tool inside at `dist/Glowline.app/Contents/Resources/bin/glowline`. Copy or link that tool somewhere on your `PATH`.

The app shows an icon in the menu bar with: Pause, Reduced motion, Follow system Reduce Motion, Sitting reminder, Strip thickness 1 or 2, Settings, Run demo, Quit.

## Command line

```
glowline strip working --source build
glowline strip idle --source build
glowline pill add --source build --id api --kind working --text "recipe-api"
glowline pill add --source build --id api --kind done --text "recipe-api finished"
glowline pill add --source stats --id steps --zone left --text "6,240 steps"
glowline pill rm --source build --id api
glowline clear --source build
glowline status
glowline demo
glowline send '{"op":"strip","source":"build","effect":"critical"}'
glowline notify --title Deploy --text "api is live" --kind done
glowline sources
glowline rules list
glowline rules check
glowline rules path
```

`glowline notify` is the short form for a message that should show up and leave: it posts one pill from the source `notify` that removes itself after 10 seconds. `--ttl 0` keeps it until removed, `--id` lets you replace or remove it later.

The default source is `cli`. `--ttl SECONDS` removes a pill or an effect by itself; `0` means until removed. `--open URL` stores a link with a pill.

## Protocol

Glowline listens on a Unix socket at `~/Library/Application Support/Glowline/glowline.sock`, readable and writable by you only. Set `GLOWLINE_SOCK` to use another path (the app and the tool both honour it; the path must be shorter than 104 bytes).

Send one JSON object per line. Unknown fields are ignored.

```
{"op":"strip","source":"S","effect":"idle|working|rainbow|needs|blocked|critical|done"}
{"op":"pill","source":"S","id":"ID","kind":"working|needs|blocked|critical|done|info|magenta|violet","text":"...","zone":"left|center|right","ttl":0,"open":"https://example.com"}
{"op":"pill_rm","source":"S","id":"ID"}
{"op":"clear","source":"S"}
{"op":"status"}
```

- `strip` sets the effect for one source. `idle` clears it. An optional `ttl` in seconds is accepted here too.
- `pill` adds or replaces the pill with that `source` and `id`. `kind` defaults to `info`, `zone` to `center`. `ttl` is in seconds and `0` means until removed. Text is cut at 80 characters. `open` is stored and reported by `status`; clicking a pill is not built yet.
- `clear` removes that source's pills and effect.
- `status` answers with one line: `version`, the winning `effect`, and each source with its effect and pills.
- A valid `strip`, `pill`, `pill_rm` or `clear` gets no reply. An unknown op or a malformed message gets one line: `{"ok":false,"error":"..."}`.
- State outlives the connection. Send and disconnect; things stay until `pill_rm`, `clear`, a `ttl`, or the app quitting.
- A `done` effect ends by itself after 4 seconds and a `done` pill after 6, unless you give a `ttl`.

## Posting from anything

Anything that can run a command or write to a Unix socket can post to the bar: a shell script, a build step, a cron job, an editor hook, a Shortcut that runs a shell script. Pick a `--source` name per sender so you can tune each one on its own.

```
make test || glowline notify --source ci --title Tests --text "failed" --kind blocked --ttl 0 --id tests
glowline pill rm --source ci --id tests
```

Messages from another device, such as a phone, need something on this Mac that receives them and posts to the socket. Glowline does not listen on the network.

## Rules

Every pill and strip effect passes through your rules before it is drawn. With no rules, everything shows as sent.

Open **Settings** from the menu bar icon:

- **Sources**: every source that has posted, with a switch, the last message, and a zone. A source that is off shows nothing. A zone moves all of that source's pills to the left, center or right.
- **Rules**: an ordered list. The first enabled rule that matches a message decides what happens to it. Add, edit, reorder and delete rules, and use Test to fire a sample through one rule.
- **Quiet hours**: between two times of day, pills still appear but the strip stays dark unless something is `critical`.
- **Appearance**: thickness and motion.

A rule matches on:

- `source`: an exact name, or `*` for any
- `kind` (optional): the pill kind, or for a strip effect its name
- `contains` (optional): text inside the pill, ignoring case
- `regex` (optional): a regular expression the pill text must match, ignoring case

and does one of:

| action | result |
| --- | --- |
| `show` | shown as sent |
| `mute` | dropped |
| `restyle` | shown with `setKind`, `setZone` and `setTtl` (seconds, 0 for until removed) in place of what was sent |
| `escalate` | like `restyle`, and also fires the strip `effect` (default `needs`) for `seconds` (default 10) |
| `quiet` | pills are shown, strip effects from that source are dropped |

Strip effects only match rules that have no `contains` or `regex`. For them `mute` and `quiet` both drop the effect, and the other actions leave it alone.

The rules live in `~/Library/Application Support/Glowline/rules.json` (`glowline rules path` prints it; `GLOWLINE_HOME` moves the folder). Glowline writes the file when you change something in Settings, and reloads it within a second or so when you edit it by hand:

```
{
  "version": 1,
  "sources": {
    "stats": { "zone": "right" },
    "chat": { "enabled": false }
  },
  "rules": [
    { "name": "Loud failures", "source": "ci", "contains": "failed", "action": "escalate", "setKind": "critical", "effect": "critical", "seconds": 8 },
    { "name": "Meetings get a strip", "source": "calendar", "kind": "needs", "action": "escalate", "effect": "needs", "seconds": 20 },
    { "name": "No finished chatter", "source": "*", "kind": "done", "action": "mute" }
  ],
  "quietHours": { "enabled": true, "start": "22:00", "end": "07:00" }
}
```

Every field is optional. If the file cannot be read, Glowline keeps the last good rules and shows a `RULES FILE ERROR` pill until it is fixed. `glowline rules check` names the problem. Changing something in Settings while the file is broken rewrites it and keeps the broken one as `rules.json.bad`.

Sources whose name is `glowline` or starts with `glowline.` are Glowline's own and skip the rules.

## Calendar

Turn on **calendar** in Settings, Sources. macOS asks once for calendar access. Glowline then shows your next event today in the right zone: `STANDUP IN 12 MIN`, in the `needs` colour from 5 minutes before, `STANDUP NOW` at the start, gone 5 minutes after. All-day events are ignored.

Event titles are drawn on the bar and nowhere else: they are not written to any file or log, and `glowline status` shows them as `(hidden)`.

Because the app is ad hoc signed, macOS may ask for calendar access again after you rebuild it.

## Settings

Stored in the `com.glowline.app` defaults domain. The menu covers the common ones. Two more have no menu item:

```
defaults write com.glowline.app sitMinutes -int 45
defaults write com.glowline.app breakMinutes -int 3
```

For testing, `GLOWLINE_SIT_SECONDS` and `GLOWLINE_BREAK_SECONDS` in the app's environment override both, `GLOWLINE_DEFAULTS` names another defaults domain, and `GLOWLINE_OPEN_SETTINGS=rules` opens the settings window on that tab at launch.

Reduced motion replaces the strobe, sparks, chase, comets and the pill shake with slow pulses. It applies when you turn it on in the menu, or when macOS Reduce Motion is on and "Follow system Reduce Motion" is ticked (the default).

## Known limits

- **Pills can collide with menus and status icons.** Glowline does not measure the free space in the menu bar. The center zone is capped at 40% of the screen width and each side zone at 22%, packed toward the center. An app with many menus or a crowded status area can still reach under a pill. Pills that do not fit their zone are not shown.
- **Notched displays.** On a built-in display with a notch, the strip's middle and the center zone sit behind the notch.
- **Clicking does nothing yet.** The layer is click-through. `open` is reserved for click to open.
- **The critical effect flashes twice a second.** Use Reduced motion if flashing is a problem for you.
- **No Focus awareness.** macOS only tells an app whether a Focus is on if the app has Apple's communication notifications entitlement, which an ad hoc signed build cannot have. Use quiet hours or Pause.
- **Rules do not bring back what was dropped at the door.** Muting and source switches apply to what is on screen right away, in both directions. A changed `setTtl` or an `escalate` only applies to messages that arrive after the change.
- **Not notarized, no login item.** Start it yourself for now.

## Health from your iPhone

Apple Health cannot be read on a Mac. The iPhone app in `companion/` reads today's steps, active energy, distance and stand hours and saves them to your own private iCloud database. The Mac app reads that record and shows the figures as dim pills in the left zone, from a built in source named `health`. It is off until you turn it on in the menu ("Health from iPhone") or in Settings, Sources.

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
| `error` | iCloud refused or did not answer. `problem` carries the reason. Glowline tries again every five minutes |

Things to know:

- **The figures are about an hour behind.** iOS wakes the iPhone app roughly hourly in the background. Opening it syncs at once.
- **Updates arrive by push, with a check every five minutes as a fallback.**
- **Moving clears the sitting reminder.** A gain of 30 steps or more between two updates restarts the sitting clock.
- **A new app identifier can take a while to work.** Right after the first signed build, iCloud may answer "Invalid bundle ID for container" until Apple's servers have caught up. Leave health on; it recovers by itself.
- **Time zones.** A record counts as today's for 24 hours from the start of the phone's day, so a phone in another time zone than the Mac still shows.
- **Figures stay local.** `glowline status` shows health pills with their text hidden, and nothing is logged.
- `GLOWLINE_HEALTH_FILE=/path/to/snapshot.json` makes any build read a JSON snapshot from a file, for trying the layout without an iPhone. `GLOWLINE_HEALTH_POLL` sets the check interval in seconds.
