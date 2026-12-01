# Changelog

## Unreleased

## 0.2.0

- **Native Action Popover for Agent Approvals**: click any agent pill (such as GodTerm) to approve, deny, open the tab, or interrupt right from the menu bar.
- **Water & Focus Popovers**: interactive water logger with container presets, liters/fl oz unit switcher, daily goal celebration, and focus timer controls.
- **Animations & Curated Themes**: frosted and aurora pill styles, border and icon motions, goal progress bar, gliding placement, hover lift, and curated color themes.
- **Power Features**: script plugins, profiles, rule templates, display targeting, and `glowline doctor` CLI diagnostics.
- **Charts & History Polish**: value natures, state timelines, native macOS chart panel, SF Symbols, and fixed range switching layout.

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
- Pills draw SF Symbols in place of emoji: sharp at the screen's pixel density, matched to the pill text, tinted by kind, with a curated symbol for every built in value and state. Emoji and short text still work.
- Icon set (Symbols, Emoji, None) in Settings, Appearance, a per pill icon in Settings, Pills, and `glowline icons`.
- The example rules use symbol marks; untouched example rules are moved over, edited ones are left alone.
- Water can be logged from the bar: `glowline water 250`, a click on the water pill, or its right click menu. The bar shows it at once, and the iPhone app writes it to Apple Health when it next wakes. The iPhone app also logs water directly and adds a Log Water action to Shortcuts.
- A daily water goal (2000 ml) with two example rules.
- A change made to the rules file from the command line is no longer lost when the app saves its own change a moment later.
- Charts: click a pill that carries a value to see its history by day, week, month, year or all time, with totals, the change against the range before, the best day, a goal line and a goal streak. Values are recorded on the Mac once a minute; the iPhone app can share years of Health history through a new Share history switch. Settings, Pills chooses which pills open a chart, and `glowline history` shows or deletes what is kept.
- Pills take clicks: a click opens the pill's action or its chart, a right click hides, mutes, moves or resizes it, and apps can add up to four actions of their own. The strip and empty areas never take clicks.
- A signed and notarized download for Apple silicon and Intel, "Install Command Line Tool..." in the menu and "Open at login" in Settings, Appearance.
- The iPhone companion is not in the App Store. It is installed in developer mode, built from source with your own Apple developer account, and iPhone health on the Mac needs a Mac build signed by the same team.
