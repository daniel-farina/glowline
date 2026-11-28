# Contributing

## Build and test

```
swift build
swift test
(cd companion/Shared && swift test)
(cd companion/MacReceiver && swift test)
scripts/bundle.sh
```

The iPhone app is generated with XcodeGen from `companion/iOS/project.yml`; see `companion/README.md`.

To try a change without touching your own setup, start a private copy: give the app and the tool the same `GLOWLINE_SOCK` (a path shorter than 104 bytes), `GLOWLINE_HOME` and `GLOWLINE_DEFAULTS`.

## Where things live

| Path | What |
|---|---|
| `Sources/GlowlineCore` | Pure logic: the protocol, the store, rules, layout engine, styles, readings. Unit tested. |
| `Sources/GlowlineApp` | The menu bar app: drawing, settings window, built in sources, the socket server. |
| `Sources/glowline` | The command line tool. |
| `companion/` | The iPhone app, the shared health model and the Mac receiver. |
| `docs/` | Reference pages linked from the README. |

## Style

- No comments in code. Name things so the code reads without them.
- Keep logic that can be tested in `GlowlineCore`, with a test.
- Small commits, each one thing, with a message that says what changed for the person using it.
- No personal data in the repository: no home folder paths, team ids, real names of projects, or real health figures. Use sample names such as `recipe-api`.
- New protocol fields must be optional, so older senders keep working.
- Animations stay at or below two full bar flashes a second and need a calm variant for reduced motion.
