# Glowline

A thin strip of light along the top edge of your Mac's screen, plus small pills in the menu bar, that any tool can drive. Agents working, something waiting for you, a build that broke: you see it at a glance without a window or a notification.

Glowline draws in its own click-through layer above the menu bar. It moves nothing, takes no focus, and is invisible when nothing is happening.

## What you get

- **Strip effects**: `working` (two comets), `rainbow`, `needs` (chase lights), `blocked` (red, breathing), `critical` (strobe and a red wash over the menu bar), `done` (green burst that fades), `idle` (nothing).
- **Pills**: short labels in three zones of the menu bar. The center zone is for live work, the left and right zones are dimmer and meant for ambient information.
- **Many sources at once**: every sender names itself. The most urgent strip effect across all sources wins, in this order: critical, blocked, needs, working, rainbow, done, idle.
- **Your rules**: mute a source, restyle its pills, escalate a message to a strip effect, set quiet hours. Edit them in Settings or in a JSON file.
- **A calendar countdown** (off until you turn it on): your next event today, such as `STANDUP IN 12 MIN`.
- **Built in sources you switch on**: battery, system load, network, a focus timer, world clock and weather. See "Built in sources".
- **Health and messages from your iPhone**: today's figures as pills, and any Shortcuts automation on the phone can put a pill on the Mac. See "Health from your iPhone".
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
glowline pill add --source stats --id battery --value 82 --unit % --label battery --zone right
glowline pill rm --source build --id api
glowline pills list
glowline pills disable health/energy
glowline pills move stats/battery --zone left --position 1
glowline rules add --file my-rules.json --owner myapp
glowline rules remove --owner myapp
glowline clear --source build
glowline status
glowline demo
glowline send '{"op":"strip","source":"build","effect":"critical"}'
glowline notify --title Deploy --text "api is live" --kind done
glowline sources
glowline sources enable battery
glowline sources disable system
glowline focus start 25
glowline focus pause
glowline clock add Asia/Tokyo
glowline weather --city Lisbon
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
{"op":"pill","source":"S","id":"ID","metric":"steps","value":6240,"unit":"steps","label":"steps","icon":"...","goal":8000,"zone":"left"}
{"op":"pill_rm","source":"S","id":"ID"}
{"op":"clear","source":"S"}
{"op":"status"}
```

- `strip` sets the effect for one source. `idle` clears it. An optional `ttl` in seconds is accepted here too.
- `pill` adds or replaces the pill with that `source` and `id`. `kind` defaults to `info`, `zone` to `center`. `ttl` is in seconds and `0` means until removed. Text is cut at 80 characters. `open` is stored and reported by `status`; clicking a pill is not built yet.
- A pill with a `value` is a measured pill. `metric` is the stable name rules match on (it defaults to the `id`), `unit` and `label` describe the number, `icon` is an emoji or a few characters drawn in front, and `goal` is the target for that number. `text` may be left out: it is then made from the value and the label, such as `6,240 STEPS`. All of these fields are optional, and messages without them behave exactly as before.
- `clear` removes that source's pills and effect.
- `status` answers with one line: `version`, the winning `effect`, each source with its effect and pills, `pills` (every pill Glowline knows, with its zone, position and switch), `shown` (what is on the bar after your rules) and `goals`.
- Three more ops change settings instead of posting: `{"op":"focus","action":"start|rest|pause|resume|cancel","minutes":25}`, `{"op":"source","id":"battery","on":true}` and `{"op":"config","key":"clockZones","value":["Asia/Tokyo"]}` (keys: `clockZones`, `clockTwelveHour`, `weatherCity`, `weatherLatitude`, `weatherLongitude`, `weatherFahrenheit`; `null` clears one). The command line uses these.
- A valid `strip`, `pill`, `pill_rm` or `clear` gets no reply. An unknown op or a malformed message gets one line: `{"ok":false,"error":"..."}`.
- State outlives the connection. Send and disconnect; things stay until `pill_rm`, `clear`, a `ttl`, or the app quitting.
- A `done` effect ends by itself after 4 seconds and a `done` pill after 6, unless you give a `ttl`.

## Posting from anything

Anything that can run a command or write to a Unix socket can post to the bar: a shell script, a build step, a cron job, an editor hook, a Shortcut that runs a shell script. Pick a `--source` name per sender so you can tune each one on its own.

```
make test || glowline notify --source ci --title Tests --text "failed" --kind blocked --ttl 0 --id tests
glowline pill rm --source ci --id tests
```

Glowline does not listen on the network. Messages from your iPhone come through your own iCloud instead: see "Messages from your iPhone" below.

## Measured pills from your app

An app that reports a number should send it as a measured pill and let the person at the Mac decide how it is judged:

```
{"op":"pill","source":"myapp","id":"queue","metric":"queue","value":42,"label":"queued","zone":"right"}
```

Send the same `source` and `id` again whenever the number changes. The person can then switch that pill off, move it, reorder it, or write rules on its value in Settings, without any change in your app.

An app can also ship rules of its own. Put them in a file and add them under a name:

```
{
  "owner": "myapp",
  "rules": [
    { "id": "queue-high", "name": "Queue is long", "source": "myapp", "metric": "queue", "atLeast": 100,
      "action": "escalate", "setKind": "needs", "setMark": "!", "effect": "needs", "seconds": 8 }
  ]
}
```

`glowline rules add --file FILE` adds them, tagged with the owner, and replaces whatever that owner added before. `glowline rules remove --owner myapp` takes them all out again. Rules added this way sit after the person's own rules and can be edited or switched off in Settings like any other.

## Pills

**Settings > Pills** lists every pill the bar knows, grouped by zone. Each one has a switch, can be dragged to a new place inside its zone, and can be moved to another zone. Your order wins over the order things arrive in, and pills you never placed follow after the ones you did. A pill that is off is not drawn, and a built-in source whose pills are all off stops fetching.

The same from a terminal: `glowline pills list`, `glowline pills enable SOURCE/ID`, `glowline pills disable SOURCE/ID`, and `glowline pills move SOURCE/ID --zone left --position 1`. The choices are stored under `pills` in `rules.json`.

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
- `metric` (optional): the name of a measured pill, such as `steps`
- `below`, `above`, `atLeast`, `atMost` (optional): comparisons with the pill's value. Use `atLeast` with `below` for a range.
- `goalPercent` (optional): the value has reached this percent of its goal. The goal is the one sent with the pill, or else the one under `goals` in the rules file.
- `pace` (optional): `behind` or `ahead` of the goal for the time of day, counted evenly from 08:00 to 22:00. `behind` means less than three quarters of where an even day would be.
- `after`, `before` (optional): times of day such as `15:00` between which the rule applies

and does one of:

| action | result |
| --- | --- |
| `show` | shown as sent |
| `mute` | dropped |
| `restyle` | shown with `setKind`, `setZone` and `setTtl` (seconds, 0 for until removed) in place of what was sent |
| `escalate` | like `restyle`, and also fires the strip `effect` (default `needs`) for `seconds` (default 10) |
| `quiet` | pills are shown, strip effects from that source are dropped |

`restyle` and `escalate` can also set:

- `setIcon`: an emoji or short text drawn in front of the pill
- `setMark`: a status mark at the end, such as a check mark, a warning sign or a face
- `template`: new text, with `{value}`, `{goal}`, `{percent}`, `{label}`, `{unit}`, `{icon}` and `{text}` filled in

The first matching rule decides. A rule with `"continue": true` applies and then lets the rules below it apply too; where two rules set the same thing, the earlier one wins.

Glowline adds a few example rules the first time it runs. They are ordinary rules: edit them, switch them off or delete them, and they do not come back.

- anything whose text contains "failed" turns red
- steps at or above the goal get a check mark and turn green
- fewer than 3000 steps after 15:00 get a sad face and turn amber
- stand hours behind for the time of day get a warning sign
- sitting for 90 minutes fires the strip

The step goal starts at 8000 and the stand goal at 12. Change them in Settings > Pills or under `goals` in the file.

Strip effects only match rules that have no `contains`, `regex` or value condition. For them `mute` and `quiet` both drop the effect, and the other actions leave it alone.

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
  "quietHours": { "enabled": true, "start": "22:00", "end": "07:00" },
  "goals": { "steps": 8000 },
  "pills": [
    { "source": "health", "id": "steps" },
    { "source": "health", "id": "energy", "enabled": false },
    { "source": "stats", "id": "battery", "zone": "left" }
  ]
}
```

Every field is optional. If the file cannot be read, Glowline keeps the last good rules and shows a `RULES FILE ERROR` pill until it is fixed. `glowline rules check` names the problem. Changing something in Settings while the file is broken rewrites it and keeps the broken one as `rules.json.bad`.

Sources whose name is `glowline` or starts with `glowline.` are Glowline's own and skip the rules.

## Built in sources

Each one is a source like any other: its pills go through your rules, and every pill has its own switch, zone and position in Settings, Pills. A source that is off is not read at all.

| Source | Pills | Default | Turn it on |
|---|---|---|---|
| `battery` | This Mac's battery, plus Apple keyboard, mouse and trackpad | off | `glowline sources enable battery` |
| `system` | `cpu`, `memory`, `pressure`, `disk` (free space), `thermal` | off | `glowline sources enable system` |
| `network` | `online` (Wi-Fi, wired, hotspot or offline) and `vpn` | off | `glowline sources enable network` |
| `focus` | A countdown, only while a timer runs | on | `glowline focus start` |
| `clock` | The time in each zone you list | off | `glowline clock add Asia/Tokyo` then `glowline sources enable clock` |
| `weather` | `temperature` and `condition` | off | `glowline weather --city Lisbon` |

Every source also has a switch in Settings, Sources. They show in the right zone, the focus timer in the center. Each pill is a measured pill, so value rules work on them: a rule on the measure `battery` below 20 can turn that pill amber. `docs/sources.md` lists the value every pill carries.

**Focus timer.** `glowline focus start` runs 25 minutes, `glowline focus start 50` any other length, `glowline focus break` a 5 minute break (`break 10` for longer), and `pause`, `resume` and `cancel` do what they say. The pill reads `FOCUS 18:42`. When it reaches zero a green `FOCUS DONE` pill and the done effect appear. A running timer survives a restart of the app.

**World clock.** List zones in Settings, Sources ("World clock zones", separated by commas) or with `glowline clock add`. An entry is a zone name such as `Asia/Tokyo`, shown as `TOKYO`, or `LABEL=America/New_York` to name it yourself. `glowline clock list`, `rm` and `clear` manage the list, and `glowline clock --twelve-hour on` switches the format. At most 8 zones.

**Weather.** Type a city in Settings, Sources ("Weather place") or run `glowline weather --city NAME`. For an exact spot use `glowline weather --lat 38.72 --lon -9.14`. `--fahrenheit on` switches the unit and `glowline weather off` forgets the place and stops the source. The figures come from Open-Meteo, which needs no key and no account. Nothing is requested until a place is set, coordinates are rounded to two decimals before they are sent, and there is one request every 15 minutes at most. `glowline status` only says whether a place is set, not which.

**Limits.** Keyboard, mouse and trackpad batteries come from a system value Apple does not document, so a later macOS can break them. AirPods and other audio devices cannot be read. "VPN ON" means a tunnel is up with an IPv4 address; it cannot tell which product made it. No network names or addresses are ever read.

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

### Messages from your iPhone

The iPhone app adds a "Send to Glowline" action to Shortcuts, with a text, a style and how many seconds to show. Put it in any automation: arriving home, battery below 20%, a Focus switching on, a timer ending. The message travels through the same private iCloud database, and the Mac shows it as a pill in the center zone from the source `phone`, then removes it from iCloud.

- Phone messages need "Health from iPhone" switched on and the signed build, because they use the same iCloud connection. They keep arriving even if every health pill is switched off.
- `phone` is a normal source: switch it off in Settings, Sources, move it to another zone, or write rules for it. The example rule that turns "failed" red applies to it too.
- A message older than 15 minutes when the Mac reads it is dropped, so a Mac that was asleep does not wake to a pile of old pills.
- Without a push, a message can take up to a minute to appear.
