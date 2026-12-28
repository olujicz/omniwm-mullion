# Mullion

A vertical Liquid Glass workspace bar, like the bar between window panes, in native macOS colours.

## Previews

![Control Center, System Stats, calendar](previews/panels.png)

![Docked and auto-hide, Dark and Light](previews/appearances.png)

![Meeting card](previews/meeting-card.png)

![Workspaces](previews/workspaces.png)

![Across the top](previews/menu-bar.png)

## What it changes

A vertical bar of Liquid Glass capsules floats over the wallpaper along the left (or right) edge of every display, or [across it](https://github.com/olujicz/omniwm-mullion/blob/main/docs/options.md#bar-at-the-top-or-bottom). Its space is reserved, so windows tile beside it. At rest the bar holds Workspaces at the top, System & Connectivity (Wi-Fi, Bluetooth, keyboard layout, batteries, volume) lower down, then Control Center and a Clock pill near the bottom. If your menu bar hides itself, the OmniWM, notifications and power tiles show too. A Live Activity capsule appears in the middle only while media, a call, a meeting or an alert is active. Colours follow the macOS appearance and your accent colour.

### Look and motion

- Workspaces and scratchpads share one tall capsule. The active workspace sits in a frosted lens with an accent symbol, app icons and a focus dot. Other workspaces with windows shrink to one mini-icon or a 2×2 cluster, and empty ones fade back.
- With the optional Column map on the bar, the tabs behind in a tabbed column are dimmed.
- The Live Activity capsule in the middle shows only what is live: a meeting soon, Now Playing, an active mic or camera, screen or system audio recording, location in use, lasting high CPU, heat, memory pressure, a full disk, a keyboard mode, Keep Awake or Secure Input.
- Tiles that repeat the macOS menu bar (notifications, Wi-Fi, Bluetooth, OmniWM, hidden menu bar items, power) step aside while it shows them; Wi-Fi and Bluetooth go behind the More chevron. The clock and Control Center show whatever the menu bar does, unless you set them to hide. Hiding them needs the approved [Mullion helper](https://github.com/olujicz/omniwm-mullion/blob/main/docs/optional-dependencies.md).
- Buttons dip when pressed, alerts grow in with a spring, the clock's digits roll, and panels open as one Liquid Glass sheet.

## Clicks and gestures

| Tile | Click | Scroll | Right-click |
| --- | --- | --- | --- |
| Workspaces | Switch to the workspace | Switch workspace (mouse wheel); browse them when they don't all fit | OmniWM's menu: Rename, Move All Windows to Workspace, Close Window |
| OmniWM | The OmniWM menu | Switch workspace (mouse wheel) | The same menu |
| Wi-Fi, Bluetooth | Their panel | — | — |
| Battery | Batteries panel | — | Battery settings (the Mac's battery) |
| Volume | Sound panel (middle-click: mute) | Change the volume | Sound menu: outputs, Sound Settings… |
| Keyboard layout | Input Source menu | — | — |
| AirPods orb (recipe off) | Noise control | — | — |
| Microphone | Mute or unmute | — | Input settings |
| Camera, recording, location | — (hover for the apps) | — | — |
| Now Playing | Media panel (middle-click: play or pause) | — | — |
| Music behind a video or call ([recipe](https://github.com/olujicz/omniwm-mullion/blob/main/docs/players.md)) | Media panel (middle-click: play or pause) | — | — |
| Meeting countdown | Meeting card: Join, Hide | — | Open the event |
| System alert (CPU, heat, disk, memory) | System Stats panel | — | — |
| Keep Awake | Turn Keep Awake off | — | OmniWM's menu |
| Control Center | Its panel | — | — |
| Notifications | The list | — | The list, when the click opens Notification Center |
| Clock | Calendar and reminders | — | — |
| Hidden menu bar items | Hidden Bar panel | — | — |
| Power | Lock, Sleep, Log Out, Restart, Shut Down | — | — |
| Menu bar apps | Its menu, or the app's own | — | The app's own menu |
| Weather | Forecast | — | — |
| Column map | Focus that column | — | When to center the focused column |

Mullion's own right-clicks are shortcuts: each is also a plain click away, mostly at a panel's end. Right-click a tile to add, remove or reorder widgets; see [Widgets](https://github.com/olujicz/omniwm-mullion/blob/main/docs/options.md#add-remove-or-reorder-widgets) and each widget's [options](https://github.com/olujicz/omniwm-mullion/blob/main/docs/options.md).

Bind keys or scripts to the bar with [Commands for shortcuts](https://github.com/olujicz/omniwm-mullion/blob/main/docs/shortcuts.md).

## More

[Options](https://github.com/olujicz/omniwm-mullion/blob/main/docs/options.md) · [Commands for shortcuts](https://github.com/olujicz/omniwm-mullion/blob/main/docs/shortcuts.md) · [Optional dependencies](https://github.com/olujicz/omniwm-mullion/blob/main/docs/optional-dependencies.md) · [Batteries](https://github.com/olujicz/omniwm-mullion/blob/main/docs/batteries.md) · [Bar size per display](https://github.com/olujicz/omniwm-mullion/blob/main/docs/bar-size.md) · [Known issues](https://github.com/olujicz/omniwm-mullion/blob/main/docs/known-issues.md) · [Credits](https://github.com/olujicz/omniwm-mullion/blob/main/docs/credits.md)

## Credits and licences

Style code is GPL-2.0-only ([LICENSE](https://github.com/olujicz/omniwm-mullion/blob/main/styles/mullion/LICENSE)). Parts come from [OmniWM](https://github.com/OmniNull/OmniWM) and keep its notices. Optional extras are installed separately; the style includes none of them. See [Credits](https://github.com/olujicz/omniwm-mullion/blob/main/docs/credits.md) for every file and tool Mullion builds on.
