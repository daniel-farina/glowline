# Settings, calendar and environment

## Calendar

Turn on **calendar** in Settings, Sources. macOS asks once for calendar access. Glowline then shows your next event today in the right zone: `STANDUP IN 12 MIN`, in the `needs` colour from 5 minutes before, `STANDUP NOW` at the start, gone 5 minutes after. All-day events are ignored.

Event titles are drawn on the bar and nowhere else: they are not written to any file or log, and `glowline status` shows them as `(hidden)`.

Because the app is ad hoc signed, macOS may ask for calendar access again after you rebuild it.

## Settings without a menu item

Stored in the `com.glowline.app` defaults domain. The menu covers the common ones. Two more have no menu item:

```
defaults write com.glowline.app sitMinutes -int 45
defaults write com.glowline.app breakMinutes -int 3
```

For testing, `GLOWLINE_SIT_SECONDS` and `GLOWLINE_BREAK_SECONDS` in the app's environment override both, `GLOWLINE_DEFAULTS` names another defaults domain, and `GLOWLINE_OPEN_SETTINGS=rules` opens the settings window on that tab at launch.

Reduced motion replaces the strobe, sparks, chase, comets and the pill shake with slow pulses. It applies when you turn it on in the menu, or when macOS Reduce Motion is on and "Follow system Reduce Motion" is ticked (the default).

