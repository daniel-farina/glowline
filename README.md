# Glowline

A one pixel status light along the top edge of your Mac's screen, plus small interactive pills in the menu bar, that any app or script can drive.

**[Try the live 1:1 macOS interactive simulator and website](https://daniel-farina.github.io/glowline/)** &middot; **[Download latest release](https://github.com/daniel-farina/glowline/releases)**

![Glowline on a menu bar: live status light strip, interactive pills, and native macOS Steps chart popover](docs/images/hero.png)

![Glowline live interactive demo: animated strip, one-click hydration logging with green burst celebration, Steps chart, and VPN state timeline](docs/images/demo.gif)

Agents working, something waiting for you, a build that broke, your step count for the day: you see it at a glance, without a window and without a notification.

Glowline draws in its own click-through layer above the menu bar. It moves nothing, takes no focus, and is invisible when nothing is happening. Only the pills themselves take clicks: click one to open its native macOS popover or link, right click to hide, mute or move it. The previews above are rendered from sample data.

## What it does

- **A strip of light.** Effects for `working`, `needs`, `blocked`, `critical`, `done` and more, in twenty animation styles you can assign per alert type.
- **Interactive pills.** Short labels in three zones of the menu bar (left, center and right) with SF Symbol icon motion, orbiting border accents, and goal progress bars.
- **Native macOS charts and state timelines.** Click any measured pill to inspect Quantity bar charts (with dashed goal lines and streaks), Gauge min/average/max ranges, or 24-hour and 7-day State timelines in automatic Light and Dark mode.
- **One-click hydration popover.** Click the Water pill to log a Sip (100 ml), Cup (250 ml), Glass (350 ml), 0.5 L, 1 L, or 1.5 L bottle with instant Undo and optional Apple Health sync.
- **Themes, profiles, plugins and diagnostics.** Switch visual themes (`glowline theme`), swap workspace profiles (`glowline profile`), run executable script plugins, and verify your setup with `glowline doctor`.
- **Many senders at once.** Every sender names itself. The most urgent strip effect across all of them wins.
- **You decide what shows.** Switch any pill off, reorder it, move it to another zone, and write rules that judge values: a check mark when the step goal is reached, amber when a number is too low, red when a text contains "failed".
- **Built in sources.** Battery, system load, network, VPN state, a focus timer, world clock, weather, your next calendar event and a sitting reminder.
- **Your iPhone.** Apple Health figures as pills, and any Shortcuts automation on the phone can put a pill on the Mac, through your own private iCloud.
- **Smart placement.** Pills go only where the menu bar is free, adapt around MacBook notches, and shrink or fold when space runs out.

## Download

Get the latest signed and notarized build from the [releases page](https://github.com/daniel-farina/glowline/releases): open the disk image and drag Glowline to Applications. It needs macOS 14 or later and runs on Apple silicon and Intel.

Then choose "Install Command Line Tool..." in Glowline's menu to put the `glowline` command on your `PATH`, and run `glowline demo`. "Open at login" is in Settings, Appearance.

The download does everything except iPhone health. There is no iPhone app in the App Store yet: the companion is installed in developer mode, built from source with your own Apple developer account, and the Mac app then has to be signed by the same team. See [iPhone companion](#iphone-companion).

## Quick start from source

You need macOS 14 or later and Xcode's command line tools (`xcode-select --install`).

```
git clone https://github.com/daniel-farina/glowline.git
cd glowline
scripts/bundle.sh
open dist/Glowline.app
```

`scripts/bundle.sh` builds `dist/Glowline.app`, ad hoc signed and not notarized. The command line tool is inside it at `dist/Glowline.app/Contents/Resources/bin/glowline`. Link it into a folder on your `PATH`, then run the demo:

```
mkdir -p ~/.local/bin
ln -sf "$PWD/dist/Glowline.app/Contents/Resources/bin/glowline" ~/.local/bin/glowline
glowline demo
```

The app puts an icon in the menu bar with Pause, Reduced motion, Follow system Reduce Motion, Sitting reminder, Health from iPhone, Strip thickness, Settings, Run demo, Install Command Line Tool and Quit. To start it at login, switch on "Open at login" in Settings, Appearance.

## Command line

```
glowline strip working --source build
glowline strip idle --source build
glowline pill add --source build --id api --kind working --text "recipe-api"
glowline pill add --source build --id api --kind done --text "recipe-api finished"
glowline pill add --source stats --id queue --value 42 --label queued --zone right
glowline pill rm --source build --id api
glowline notify --title Deploy --text "api is live" --kind done
glowline clear --source build
glowline status
glowline styles
glowline theme apply aurora
glowline profile export setup.json
glowline doctor
glowline icons battery
glowline water 0.5l
glowline water presets
glowline demo
```

- The default source is `cli`. Pick a `--source` name per sender so each can be tuned on its own.
- Effects: `idle`, `wave`, `done`, `rainbow`, `working`, `needs`, `blocked`, `critical`, from least to most urgent.
- Kinds: `info`, `working`, `needs`, `blocked`, `critical`, `done`, `magenta`, `violet`. Zones: `left`, `center`, `right`.
- `--ttl SECONDS` removes a pill or an effect by itself; `0` means until removed. `--open URL` stores a link with a pill.
- `glowline notify` posts one pill from the source `notify` that leaves after 10 seconds.
- `glowline water 250` logs a drink (also `8oz`, `0.5l`, `1l`, `1.5l`, `"1 glass"`, `undo`, and `presets` to customize quick-log buttons). Click the Water pill for one-click Sip (100 ml), Cup (250 ml), Glass (350 ml), 0.5 L, 1 L, and 1.5 L presets; the iPhone app writes entries to Apple Health. See [docs/health.md](docs/health.md).
- `glowline theme list` and `glowline theme apply <id>` switch built in visual themes (`cyberpunk`, `macos-native`, `aurora`, `minimal`, `terminal`, `focus-zen`). `glowline profile export <file>` and `glowline profile import <file>` share or restore saved setups, and `glowline doctor` checks socket, permissions, plugins and health sync status.
- Executable script plugins in `~/Library/Application Support/Glowline/plugins/` can emit newline-delimited protocol JSON on a schedule.
- `glowline send '<json>'` sends one raw protocol line and prints the status.
- `glowline --help` lists everything.

## Posting from your own app

Glowline listens on a Unix socket at `~/Library/Application Support/Glowline/glowline.sock`, readable and writable by you only. Send one JSON object per line and disconnect; what you sent stays until you remove it, its `ttl` runs out, or the app quits.

```
{"op":"strip","source":"S","effect":"working"}
{"op":"pill","source":"S","id":"ID","kind":"working","text":"...","zone":"center","ttl":0}
{"op":"pill","source":"S","id":"ID","value":42,"label":"queued","unit":"","icon":"...","goal":100,"zone":"right"}
{"op":"pill_rm","source":"S","id":"ID"}
{"op":"clear","source":"S"}
{"op":"status"}
```

Shell:

```
make test || glowline notify --source ci --title Tests --text "failed" --kind blocked --ttl 0 --id tests
```

Python:

```python
import json, os, socket

def glow(message):
    path = os.environ.get("GLOWLINE_SOCK") or os.path.expanduser("~/Library/Application Support/Glowline/glowline.sock")
    with socket.socket(socket.AF_UNIX) as s:
        s.connect(path)
        s.sendall((json.dumps(message) + "\n").encode())

glow({"op": "pill", "source": "train", "id": "run", "kind": "working", "text": "epoch 3 of 10"})
glow({"op": "strip", "source": "train", "effect": "working"})
```

Rust:

```rust
use std::{io::Write, os::unix::net::UnixStream};

fn glow(line: &str) -> std::io::Result<()> {
    let home = std::env::var("HOME").unwrap_or_default();
    let path = std::env::var("GLOWLINE_SOCK")
        .unwrap_or(format!("{home}/Library/Application Support/Glowline/glowline.sock"));
    let mut s = UnixStream::connect(path)?;
    writeln!(s, "{line}")
}

fn main() -> std::io::Result<()> {
    glow(r#"{"op":"pill","source":"job","id":"build","kind":"done","text":"build finished","ttl":6}"#)
}
```

If Glowline is not running the socket is missing and the connection fails; treat that as "nothing to do".

An app that reports a number should send it as a measured pill (`value`, with `label`, `unit`, `icon` and `goal` as needed) so the person at the Mac can judge it with their own rules. An app can also ship its own rules and ask for a strip style and colors. The full reference, every field and every reply, is in [docs/protocol.md](docs/protocol.md).

## Built in sources

| Source | Shows | Default | Turn it on |
|---|---|---|---|
| `sitting` | A reminder after 60 minutes at the keyboard without a 5 minute break | on | menu, Sitting reminder |
| `focus` | A countdown such as `FOCUS 18:42`, only while a timer runs | on | `glowline focus start 25` |
| `calendar` | Your next event today, such as `STANDUP IN 12 MIN` | off | Settings, Sources (macOS asks for calendar access) |
| `battery` | This Mac's battery, plus Apple keyboard, mouse and trackpad | off | `glowline sources enable battery` |
| `system` | Processor, memory, memory pressure, free disk, thermal state | off | `glowline sources enable system` |
| `network` | Online or offline, the kind of connection, VPN on or off | off | `glowline sources enable network` |
| `clock` | The time in zones you list | off | `glowline clock add Asia/Tokyo`, then `glowline sources enable clock` |
| `weather` | Temperature and condition for a place you give | off | `glowline weather --city Lisbon` |
| `health` | Apple Health figures from your iPhone | off | see "iPhone companion" |
| `phone` | Messages sent from Shortcuts on your iPhone | with `health` | see "iPhone companion" |

`glowline sources` lists them with their state, and each has a switch in Settings, Sources. A source that is off is not read at all.

More commands: `glowline focus start [MINUTES] | break [MINUTES] | pause | resume | cancel`, `glowline clock list | add ZONE | rm ZONE | clear`, `glowline weather --lat N --lon N | --fahrenheit on|off | off`. Weather comes from Open-Meteo, which needs no key and no account; nothing is requested until you set a place. Details per source are in [docs/sources.md](docs/sources.md), and the calendar and hidden settings in [docs/settings.md](docs/settings.md).

## Pills and rules

Settings, **Pills** lists every pill the bar knows, grouped by zone. Each has a switch, can be dragged to a new place, and can be moved to another zone. From a terminal:

```
glowline pills list
glowline pills disable health/energy
glowline pills move stats/queue --zone left --position 1
glowline pills show --all
```

On the bar itself, click a pill to open it (its `open` link, or Settings with that pill marked), hover for the full text and when it last changed, and right click to hide it, hide its whole source, mute it for an hour, move it to another zone or pin it to the full, compact or icon form. An app can add up to four choices of its own to that menu with `actions`. Everything done there is saved with your rules and can be undone in Settings, Pills, or all at once with `glowline pills show --all`. "Pills are clickable" in Settings, Appearance turns clicking off. See [docs/protocol.md](docs/protocol.md#clicking-a-pill).

Every pill and strip effect passes through your rules before it is drawn. A rule matches on source, kind, text, or the value of a measured pill (below, above, percent of goal, behind for the time of day, only after a certain time) and then shows, mutes, restyles or escalates: another color, an icon in front, a mark such as a check or a warning sign at the end, new text, or a strip effect for a few seconds.

Glowline adds five example rules the first time it runs. They are ordinary rules: edit them, switch them off or delete them.

- anything whose text contains "failed" turns red
- steps at or above the goal get a check mark and turn green
- fewer than 3000 steps after 15:00 get a sad face and turn amber
- stand hours behind for the time of day get a warning sign
- sitting for 90 minutes fires the strip

Edit rules in Settings, Rules, or in `rules.json` (`glowline rules path`); the file is reloaded within a second. `glowline rules list` and `glowline rules check` read it, and `glowline rules add --file FILE --owner NAME` and `glowline rules remove --owner NAME` let an app install and remove its own. Quiet hours (Settings, Quiet hours) keep the strip dark between two times of day unless something is `critical`. Everything is described in [docs/rules.md](docs/rules.md).

## Charts and state timelines

Click a pill that carries a value or state and a native macOS Light/Dark popover opens directly under it. Escape or a click anywhere else closes it.

- **Quantities** (Steps, Water, Active Energy): Day by the hour, Week, Month, Year and All, with bars turning green above the dashed goal line, total or average, comparison against the previous range, Best Day and Goal Streak.
- **Gauges** (CPU, Battery, Memory, Disk): Current reading, Min, Average and Max tiles with a range envelope chart, sampled once a minute while on the bar.
- **State timelines** (VPN, Network, Thermal): 24-hour color timeline band, 7-day stacked bands, compact year heat strip, on/off share percentage, change count and recent transition log (`Off -> On`).
- **Retention**: Minute points are kept for 48 hours, hourly points for 90 days and daily points after that. Health values get their full past from the iPhone when you turn on Share history there.
- Settings, Pills has a Chart on click box per pill, a Keep history switch and a Delete history button. Right click any pill for Show Chart.
- `glowline history status` shows how much is kept, `glowline history clear` deletes it, `glowline history off` stops recording. No values are ever printed.

History stays in your Glowline folder on this Mac and, for health, in your own private iCloud. See [docs/health.md](docs/health.md).

## Animations

Settings, **Animations** assigns a strip style, palette, speed and intensity to each alert type, and a pill style, orbiting border accent, icon motion, attention animation and entrance to each pill kind, each with a Preview button. Styles include comets, rainbow, chase, scanner, plasma, heartbeat, equalizer, meteors, glitch, aurora, police, progress, sparkle and segments. `glowline styles` lists them all, and [docs/animations.md](docs/animations.md) shows them.

Reduced motion replaces every style with a calm variant. Full bar flashing never exceeds two flashes a second.

## Icons

Pills carry real vector icons, not emoji: SF Symbols drawn at the pixel density of the screen, sized and weighted to sit on the pill text, in the color of the pill's kind. Every built in value has one, and several follow the state, such as the battery level, the network link and the weather. Your own pills take any SF Symbol name in `icon` (`glowline pill add --id build --value 3 --label queued --icon hammer.fill`); emoji and short text still work and are drawn as they are. `glowline icons` lists the curated names and `glowline icons SEARCH` searches them.

Settings, Appearance, **Icon set** switches the whole bar between Symbols, Emoji and None, and Settings, Pills gives any pill its own icon. Details are in [docs/protocol.md](docs/protocol.md#icons).

SF Symbols are provided by macOS and drawn by the system. This project stores no symbol artwork, and Apple's license allows the symbols only in apps running on Apple platforms.

## Placement

Glowline places pills only in free menu bar space: after the front app's menus, before the status icons, and around the notch on a laptop. When space runs out, the gaps shrink, pills switch to a compact form, then to a dot, and the least important ones fold into a `+N` pill. Urgent pills fold last. Displays narrower than 1500 points or with a notch start compact. When the menu bar is hidden, only the strip and urgent pills show unless you choose otherwise.

Without extra permission the width of the front app's menus is estimated, which is close for common apps and cautious for unknown ones. Settings, **Layout**, "Improve placement (needs Accessibility)" makes it exact; Glowline never asks for that permission by itself. See [docs/layout.md](docs/layout.md).

## Inside Settings

Glowline ships with a native macOS Settings window across seven tabs. Expand any slide below (or browse the interactive slide tour on the [live website](https://daniel-farina.github.io/glowline/#settings)).

<details open>
<summary><strong>1 / 7 &middot; Sources</strong>: Built-in feeds, script plugins, world clock, and weather</summary>

<br>

<img src="docs/images/settings-sources.png" alt="Glowline Settings Sources tab" width="680">

- Switch any built-in source (`sitting`, `calendar`, `health`, `phone`, `plugins`, `battery`, `system`, `network`) on or off; disabled sources are never polled.
- Route an entire source to Left, Center, Right, or keep it As sent.
- Set World Clock zones (`12 hour` or 24h) and Open-Meteo Weather city (`Fahrenheit` or Celsius) with no API key required.

</details>

<details>
<summary><strong>2 / 7 &middot; Pills</strong>: Visibility, drag ordering, daily goals, and chart history</summary>

<br>

<img src="docs/images/settings-pills.png" alt="Glowline Settings Pills tab" width="680">

- Toggle individual pills, drag handles to set your exact order inside a zone, or move any pill to another zone.
- Control `Chart on click` per pill and bring back hidden or muted pills with one button.
- Set daily goals for Steps, Stand hours, and Water (ml), and toggle or clear local chart history.

</details>

<details>
<summary><strong>3 / 7 &middot; Rules</strong>: Live threshold, regex, and state matching with templates</summary>

<br>

<img src="docs/images/settings-rules.png" alt="Glowline Settings Rules tab" width="680">

- Rules run top to bottom on every incoming message: match by source, kind, text substring/regex, numeric thresholds, goal percentage, time of day, or state name (`ON`, `OFF`, `WI-FI`, `CRITICAL`).
- Restyle colors, add badges or icons, rewrite text, or escalate to a strip alert automatically.
- Pick starter automations from **Add template...** or edit `rules.json` directly (`glowline rules list`).

</details>

<details>
<summary><strong>4 / 7 &middot; Quiet hours</strong>: Keep the top-edge strip dark overnight</summary>

<br>

<img src="docs/images/settings-quiet-hours.png" alt="Glowline Settings Quiet hours tab" width="680">

- Set any **From** and **Until** window (for example 10:00 PM to 7:00 AM).
- Pills remain quietly visible in the menu bar while non-urgent strip lights stay off.
- Only `critical` alerts break through during quiet hours.

</details>

<details>
<summary><strong>5 / 7 &middot; Appearance</strong>: One-click themes, CLI installer, strip thickness, and motion</summary>

<br>

<img src="docs/images/settings-appearance.png" alt="Glowline Settings Appearance tab" width="680">

- Switch between 6 coordinated themes in one click: **Cyberpunk**, **macOS Native**, **Aurora**, **Minimal**, **Terminal**, and **Focus Zen** (`glowline theme apply <id>`).
- Toggle **Open at login** and install the `glowline` CLI onto your `PATH` directly from the app.
- Adjust strip thickness (`1` or `2` px), icon set, clickability, and Reduced Motion.

</details>

<details>
<summary><strong>6 / 7 &middot; Animations</strong>: Per-alert strip styles, custom color palettes, and pill motion</summary>

<br>

<img src="docs/images/settings-animations.png" alt="Glowline Settings Animations tab" width="680">

- Assign any of 20 strip animations (Comets, Aurora, Rainbow, Heartbeat, Scanner, Meteors, and more) to each alert level.
- Customize multi-color palettes plus **Speed**, **Intensity**, **Glow**, and **Thickness** sliders with live **Preview**.
- Configure pill styles (`Frosted`, `Aurora`, `Accent`, `Glass`), orbiting border motion, and SF Symbol icon motion per pill kind.

</details>

<details>
<summary><strong>7 / 7 &middot; Layout</strong>: Multi-display targeting, spacing sliders, and notch rules</summary>

<br>

<img src="docs/images/settings-layout.png" alt="Glowline Settings Layout tab" width="680">

- Choose **All displays**, **Primary display**, or **Active display** for multi-monitor setups.
- Keep **Compact pills** on Automatic for notched or narrow screens, or optionally hang pills below the menu bar when space runs out.
- Fine-tune margins around system menus/icons, inter-pill spacing, and per-group zone anchoring.

</details>

## iPhone companion

Apple Health cannot be read on a Mac. The iPhone app in `companion/` reads the figures you choose to share and saves them to your own private iCloud database, and the Mac app shows each as a pill. It also adds a "Send to Glowline" action to Shortcuts, so an automation on the phone (arriving home, battery low, a timer ending) can put a pill on the Mac.

The companion is not in the App Store and there is no prebuilt copy. You install it in developer mode: you build it and put it on your own iPhone with your own Apple developer team. The downloadable Mac app cannot read iPhone health, because iCloud only lets apps signed by the same team share a database, so you also build the Mac app yourself:

1. Copy `companion/Local.xcconfig.example` to `companion/Local.xcconfig` and set your team id and an identifier prefix you own. The file is ignored by git.
2. Turn on Developer Mode on the iPhone, connect it, sign in to your Apple account in Xcode, install XcodeGen (`brew install xcodegen`), and run `companion/scripts/install-device.sh`.
3. Build the Mac app with `scripts/bundle-signed.sh`, which signs it with the same team and iCloud container. The plain `scripts/bundle.sh` build cannot reach iCloud and says that iPhone health needs a copy you sign yourself.
4. Open Glowline on the phone and allow Health, then switch on "Health from iPhone" in the Mac app's menu.

Things to know before you start:

- **The figures are about an hour behind.** iOS wakes the phone app roughly hourly in the background. Opening it syncs at once.
- **The first signed build can take about ten minutes to work.** iCloud may answer "Invalid bundle ID for container" until Apple's servers have caught up. Leave health on; it recovers by itself.
- **Water can be logged from the bar.** `glowline water 250`, or a click on the water pill. The Mac shows it at once and the iPhone writes it to Health when it next wakes, usually within a minute, at worst at its next hourly wake or when you open the app. Switch on "Log water from the Mac" in the iPhone app first.
- **Privacy.** The figures live in the private iCloud database of your own Apple account and nowhere else. There is no other server and no analytics, and `glowline status` shows health pills with their text hidden.

The full guide is in [companion/README.md](companion/README.md) and [docs/health.md](docs/health.md).

## GodTerm

[GodTerm](https://godterm.com) runs coding agents side by side in one terminal, and can show their status on Glowline: one pill per working agent, an amber pill when an agent needs you, a red one when it fails. Turn on "Show agent status on Glowline" in GodTerm's settings. It uses the same socket as everything above.

## Known limits

- **Menu widths are estimated without Accessibility.** An unusual app with many menus can still reach under a pill until you turn on the Accessibility option in Settings, Layout.
- **Not yet verified on notched displays, several displays and full screen spaces.** The placement engine is unit tested for them, but they have not been checked on real hardware.
- **Clicking is new.** Pills are clickable through small windows of their own; the strip and empty areas stay click-through. It has been checked by hand on one display only.
- **No AirPods battery, no now playing.** Apple offers no public way to read either.
- **Keyboard, mouse and trackpad batteries** come from a system value Apple does not document, so a later macOS can break them.
- **The phone's battery is only as fresh as the last sync.** iOS does not wake an app when the charge changes.
- **VPN detection is a best guess**: a tunnel interface that is up with an IPv4 address.
- **No Focus awareness.** macOS does not tell an ad hoc signed app whether a Focus is on. Use quiet hours or Pause.
- **The critical effect flashes twice a second.** Use Reduced motion if flashing is a problem for you.
- **Not notarized, no login item.**

## Troubleshooting

- **"Glowline is not running (no answer on ...)"**: open `dist/Glowline.app`. If you set `GLOWLINE_SOCK`, the app and the tool must see the same value, and the path must be shorter than 104 bytes.
- **Nothing shows.** Check the menu: Pause may be on. `glowline status` lists what was received under `pills` and what is drawn under `shown`; a rule, a switched off pill or a switched off source explains the difference.
- **A `RULES FILE ERROR` pill.** `glowline rules check` names the problem. Glowline keeps the last good rules meanwhile.
- **Effects look tame.** macOS Reduce Motion is on and "Follow system Reduce Motion" is ticked. Untick it in the menu.
- **Pills overlap an app's menus.** Turn on "Improve placement (needs Accessibility)" in Settings, Layout.
- **macOS asks for calendar access again after a rebuild.** That happens with ad hoc signed builds.
- **Health says it needs a copy you sign yourself, "waiting" or "error".** `glowline status` reports the state under `health`; the table in [docs/health.md](docs/health.md) explains each one.

## Building and testing

```
swift build
swift test
(cd companion/Shared && swift test)
(cd companion/MacReceiver && swift test)
```

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

MIT. See [LICENSE](LICENSE).
