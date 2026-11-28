# Animations and styles

Every strip effect and every pill kind has a look you can change. Until you change something, Glowline looks the way it did out of the box.

![Strip styles](images/styles.png)

## Choosing in Settings

Open the menu bar icon, Settings, **Animations**.

- For each alert type (`working`, `needs`, `blocked`, `critical`, `done`, `rainbow`, `wave`) pick a strip style, a palette, speed, intensity, thickness and glow, or switch the animation off for that type. Preview plays it on the real bar for a few seconds.
- For each pill kind pick a pill style, an attention animation and an entrance.

`glowline styles` prints every id with a one line description.

## Strip styles

| Id | What it does |
|---|---|
| `none` | No strip animation |
| `comets` | Two comets with halos racing in opposite directions |
| `rainbow` | A full width multicolor band scrolling over a breathing glow |
| `chase` | Marquee lights in two alternating colors |
| `breath` | A solid line with a slow breathing glow |
| `strobe` | A flashing line, a wash over the menu bar and crossing sparks |
| `burst` | A burst expanding from the center that fades out |
| `wave` | A slow gentle wave |
| `scanner` | A bright eye sweeping back and forth with a trail |
| `plasma` | Slow multicolor drift in two layers |
| `heartbeat` | Pulse blips travelling along the line |
| `equalizer` | Segments rising and falling in brightness |
| `meteors` | Many small comets at different speeds |
| `glitch` | Segments jumping with a red and cyan split |
| `aurora` | Soft green and violet waves with a deep glow |
| `police` | Left and right halves alternating |
| `progress` | Fills from left to right, once per cycle (10 seconds at speed 1) |
| `sparkle` | Small points twinkling along the line |
| `solid` | A steady line that breathes slowly, in any color |
| `segments` | One colored segment per active pill |

Out of the box: `working` uses `comets`, `needs` uses `chase`, `blocked` uses `breath`, `critical` uses `strobe`, `done` uses `burst`, `rainbow` uses `rainbow` and `wave` uses `wave`.

## Pill styles

| Id | What it does |
|---|---|
| `neon` | Dark capsule with a glowing colored border |
| `solid` | Capsule filled with the color, dark text |
| `glass` | Translucent capsule with a soft highlight |
| `minimal` | Text and dot only, no capsule |
| `terminal` | Square brackets around the text, no capsule |

Attention: `none`, `pulse`, `shimmer`, `flash`, `shake`, `alarm`. Entrance: `drop`, `slide`, `pop`, `fade`.

## The file

Your choices are stored in `animations.json` in the Glowline folder (`~/Library/Application Support/Glowline`, or `GLOWLINE_HOME`). Glowline reloads it within a second of a change. Anything left out keeps its standard look, and an unknown style id is ignored.

```json
{
  "strips": {
    "working": { "style": "scanner", "colors": ["#00F0FF", "#FF28C8"], "speed": 1.2, "intensity": 1, "thickness": 0, "glow": 1 },
    "done": { "enabled": false }
  },
  "pills": {
    "needs": { "style": "solid", "attention": "pulse", "entrance": "pop" }
  }
}
```

## Asking for a look from your app

A `strip` message may carry `style` and `colors`. See [protocol.md](protocol.md).

## Motion and flashing

- Full bar flashing never exceeds two flashes a second. `glitch` and `equalizer` flicker small segments faster than that.
- Every style has a calm variant. Reduced motion (the menu item, or macOS Reduce Motion when "Follow system Reduce Motion" is ticked) uses the calm variants and makes pill entrances a plain fade.
