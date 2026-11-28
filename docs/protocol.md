# Socket protocol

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


## Asking for a strip style

A `strip` message may carry `style` (a style id from `glowline styles`) and `colors` (a list of hex colors such as `"#00F0FF"`). They change how that effect looks while that source holds it. An unknown style id is ignored and the person's own choice in Settings, Animations is used. A request applies per effect: if two sources ask for different looks of the same effect, the source whose name sorts first wins. `idle` or `clear` from that source drops the request.

```
{"op":"strip","source":"deploy","effect":"working","style":"progress","colors":["#00F0FF","#FF28C8"]}
```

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

