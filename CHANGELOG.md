# Changelog

## Unreleased

- Pills draw SF Symbols in place of emoji: sharp at the screen's pixel density, matched to the pill text, tinted by kind, with a curated symbol for every built in value and state. Emoji and short text still work.
- Icon set (Symbols, Emoji, None) in Settings, Appearance, a per pill icon in Settings, Pills, and `glowline icons`.
- The example rules use symbol marks; untouched example rules are moved over, edited ones are left alone.

## 0.1.0

The first version.

- A one pixel strip along the top edge of every screen, with effects for working, needs, blocked, critical, done, rainbow and wave.
- Pills in three zones of the menu bar, placed only in free space, with compact forms and a `+N` pill when space runs out.
- A Unix socket and the `glowline` command line tool, so any app or script can post strip effects and pills.
- Measured pills: a value with a unit, label, icon and goal.
- Rules: mute, restyle and escalate by source, kind, text or value, with five example rules, quiet hours and rule packs that apps can add and remove.
- Per pill switches, order and zone.
- Twenty strip styles and five pill styles, assignable per alert type and pill kind, with calm variants for reduced motion.
- Built in sources: sitting reminder, focus timer, calendar, battery, system, network, world clock and weather.
- An iPhone companion, built and installed by you, that sends Apple Health figures and Shortcuts messages through your private iCloud database.
- A settings window with Sources, Pills, Rules, Quiet hours, Appearance, Animations and Layout.
