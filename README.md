# Glowline

A thin strip of light along the top edge of your Mac's screen, plus small pills in the menu bar, that any tool can drive. Agents working, something waiting for you, a build that broke: you see it at a glance without a window or a notification.

Glowline draws in its own click-through layer above the menu bar. It moves nothing, takes no focus, and is invisible when nothing is happening.

## What you get

- **Strip effects**: `working` (two comets), `rainbow`, `needs` (chase lights), `blocked` (red, breathing), `critical` (strobe and a red wash over the menu bar), `done` (green burst that fades), `idle` (nothing).
- **Pills**: short labels in three zones of the menu bar. The center zone is for live work, the left and right zones are dimmer and meant for ambient information.
- **Many sources at once**: every sender names itself. The most urgent strip effect across all sources wins, in this order: critical, blocked, needs, working, rainbow, done, idle.
- **A sitting reminder**: after 60 minutes at the keyboard without a 5 minute break, a slow orange wave and a `SITTING 60 MIN, MOVE` pill appear. They clear after a break.

## Build and run

Requires macOS 13 or later and Xcode's command line tools.

```
swift build
swift test
scripts/bundle.sh
open dist/Glowline.app
```

`scripts/bundle.sh` writes `dist/Glowline.app` (ad hoc signed, not notarized) with the command line tool inside at `dist/Glowline.app/Contents/Resources/bin/glowline`. Copy or link that tool somewhere on your `PATH`.

The app shows an icon in the menu bar with: Pause, Reduced motion, Follow system Reduce Motion, Sitting reminder, Strip thickness 1 or 2, Run demo, Quit.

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
```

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

## Settings

Stored in the `com.glowline.app` defaults domain. The menu covers the common ones. Two more have no menu item:

```
defaults write com.glowline.app sitMinutes -int 45
defaults write com.glowline.app breakMinutes -int 3
```

For testing, `GLOWLINE_SIT_SECONDS` and `GLOWLINE_BREAK_SECONDS` in the app's environment override both.

Reduced motion replaces the strobe, sparks, chase, comets and the pill shake with slow pulses. It applies when you turn it on in the menu, or when macOS Reduce Motion is on and "Follow system Reduce Motion" is ticked (the default).

## Known limits

- **Pills can collide with menus and status icons.** Glowline does not measure the free space in the menu bar. The center zone is capped at 40% of the screen width and each side zone at 22%, packed toward the center. An app with many menus or a crowded status area can still reach under a pill. Pills that do not fit their zone are not shown.
- **Notched displays.** On a built-in display with a notch, the strip's middle and the center zone sit behind the notch.
- **Clicking does nothing yet.** The layer is click-through. `open` is reserved for click to open.
- **The critical effect flashes twice a second.** Use Reduced motion if flashing is a problem for you.
- **Not notarized, no login item.** Start it yourself for now.

## Companion

Health figures from an iPhone are planned through iCloud. See `docs/companion.md`.
