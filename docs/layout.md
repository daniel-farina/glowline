# Pill placement

Glowline places pills only in free menu bar space.

## What it measures

| Part of the bar | Without Accessibility | With "Improve placement (needs Accessibility)" |
|---|---|---|
| App menus on the left | Estimated: the app name and its menu titles are measured with the menu bar font, 21 points of padding per title. Titles come from a built-in list of common apps. Unknown apps get the usual five menus plus 70 points of extra room. | Exact, read from the frontmost app's menu bar. |
| Status icons on the right | A one point wide, invisible status item that macOS places to the left of all others marks the edge. It costs about 16 points. | Exact, read from every app's status items. |
| Notch | From the screen's safe area. | Same. |
| Hidden menu bar, full screen | The menu bar window is missing from the on-screen window list. | Same. |

Glowline never asks for Accessibility by itself. The setting shows a button that opens the macOS prompt.

## When space runs out

1. The space between pills shrinks.
2. Pills switch to the compact form: the value only.
3. Pills become a dot.
4. The least important pills fold into one `+N` pill. Critical, blocked and needs-you pills are folded last and never shrink below the compact form.

Displays with a notch, or narrower than 1500 points, start at step 2.

With "Hang pills below the menu bar" on, pills that would fold hang just under the bar on the right instead.

## Hidden menu bar

When the menu bar is hidden, the strip stays. Pills follow the setting: strip only, strip and urgent pills (default), or everything.

## Settings file

`layout.json` in the Glowline folder, reloaded within a second of a change:

```json
{
  "compact": "auto",
  "hiddenBar": "urgent",
  "dropBelow": false,
  "useAccessibility": false,
  "margin": 10,
  "gap": 10,
  "compactBelowWidth": 1500,
  "left": "auto",
  "center": "auto",
  "right": "auto"
}
```

`compact`: `auto`, `always`, `never`. `hiddenBar`: `stripOnly`, `urgent`, `all`. `left`, `center`, `right`: `auto`, `afterMenus`, `centered`, `beforeStatus`.
