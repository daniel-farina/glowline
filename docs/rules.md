# Pills and rules

## Choosing and ordering pills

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

- `setIcon`: an SF Symbol name, an emoji or short text drawn in front of the pill
- `setMark`: a status mark at the end: an SF Symbol name such as `checkmark.circle.fill` or `exclamationmark.triangle.fill`, an emoji, or short text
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

