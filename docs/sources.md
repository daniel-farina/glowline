# Built-in reading sources

Each source is a class that conforms to `BuiltInReadingSource` (a `ReadingSource` with `defaultEnabled` and a one line `summary`). `read()` returns the current readings and is cheap enough to call on the main thread. All of them come from one call:

```swift
let sources = builtInReadingSources(defaults: settings.d)
```

| Source id | Readings (id) | Poll | Default | Settings keys |
|---|---|---|---|---|
| `battery` | `battery`, `battery.keyboard`, `battery.mouse`, `battery.trackpad` | 60 s | off | none |
| `system` | `cpu`, `memory`, `pressure`, `disk`, `thermal` | 5 s | off | none |
| `network` | `online`, `vpn` | 10 s | off | none |
| `focus` | `focus` (only while a timer runs) | 1 s | on | `focusTimerState` (kept by the app) |
| `clock` | `clock.<label>` per zone | 15 s | off | `clockZones`, `clockTwelveHour` |
| `weather` | `temperature`, `condition` | 60 s | off | `weatherCity` or `weatherLatitude` and `weatherLongitude`, `weatherFahrenheit` |

Every reading carries a numeric `value` where one makes sense, so value rules can act on it:

- `battery*`: percent. `cpu`, `memory`: percent. `disk`: free gigabytes.
- `pressure`: 0 normal, 1 warning, 2 critical. `thermal`: 0 nominal to 3 critical.
- `online`, `vpn`: 1 or 0. `focus`: seconds left, with `goal` set to the full length.
- `clock.*`: minutes since midnight in that zone. `temperature`: degrees. `condition`: the WMO weather code.

## Notes per source

**Battery.** The Mac's own battery comes from IOKit power sources and is absent on desktops. Apple keyboards, mice and trackpads are read from the IOKit registry (`BatteryPercent`), which needs no permission but is not a documented key, so it can stop working in a later macOS. Devices are labelled by kind only, never by their name. AirPods and other audio devices are not covered: there is no public way to read them.

**System.** The first read has no processor figure because it is the change between two reads.

**Network.** No network names and no addresses are read into readings. "VPN ON" means a tunnel interface (`utun`, `ipsec`, `ppp`, `tun`, `tap`, `wg`) is up and has an IPv4 address. A tunnel that carries IPv6 only is not detected, and the reading cannot tell which product made the tunnel.

**Focus timer.** `FocusTimerSource` wraps the pure `FocusTimer` state machine and saves it in settings, so a running timer survives a restart of the app.

```swift
timer.start(minutes: 25)
timer.pause()
timer.resume()
timer.rest(minutes: 5)
timer.cancel()
timer.onEvent = { event in }
```

`onEvent` receives `.focusFinished` or `.restFinished` once, from `read()`, when the countdown reaches zero.

**World clock.** `clockZones` is a list of strings, either a zone identifier (`Asia/Tokyo`, shown as `TOKYO`) or `LABEL=identifier` (`HQ=America/New_York`). A `+1` or `-1` after the time marks a different calendar day from this Mac.

**Weather.** Uses Open-Meteo, which needs no key and no account. Set a city name (looked up once) or a latitude and longitude. Coordinates are rounded to two decimals before they are sent. One request every 15 minutes at most, with a retry after 2 minutes on failure. Nothing is requested until a place is set, and no location permission is used.
