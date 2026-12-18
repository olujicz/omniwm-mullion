# Mullion

A vertical Liquid Glass workspace bar, like the bar between window panes, in native macOS colours.

## Previews

![Meeting card](previews/meeting-card.png)

![Across the top](previews/menu-bar.png)

![Docked and auto-hide, Dark and Light](previews/appearances.png)

![Sound panel](previews/sound.png)

![Workspaces](previews/workspaces.png)

## What it changes

A vertical bar of Liquid Glass capsules floats over the wallpaper along the left (or right) edge of every display, or [across it](../../docs/options.md#bar-at-the-top-or-bottom). Its space is reserved, so windows tile beside it. At rest the bar holds three capsules: Workspaces at the top, System & Connectivity (Wi-Fi, Bluetooth, keyboard layout, batteries, volume) lower down, and a Clock pill near the bottom, with the power tile under it. A Live Activity capsule appears in the middle only while media, a call, a meeting or an alert is active. Colours follow the macOS appearance and your accent colour.

### Look and motion

- Workspaces and scratchpads share one tall capsule. The active workspace sits in a frosted glass lens with an accent symbol, Dock-sized app icons and a focus dot. Other workspaces with windows shrink to one mini-icon or a 2×2 cluster, and empty ones fade back.
- Windows that share a column are outlined together; in a tabbed column the tabs behind the active one are dimmed.
- The Live Activity capsule in the middle shows only what is live: a meeting soon, Now Playing, an active mic or camera, heavy CPU, a hot CPU, memory pressure, a nearly full disk, a keyboard mode, Keep Awake or Secure Input.
- Tiles that repeat the macOS menu bar (clock, notifications, Wi-Fi, Bluetooth, Control Center, OmniWM, hidden menu bar items, power) show while the menu bar hides them. The clock and Control Center show whatever the menu bar does, unless you set them to hide. Hiding them needs **Mullion helper** approved under **Settings > Network & Permissions > Programs**. Until then every tile shows, and the Live Activity shows an orb that opens Extras.
- Buttons dip when pressed, alerts grow in with a spring, the clock's digits roll, and panels open as one Liquid Glass sheet.

## Clicks and gestures

| Tile | Click | Scroll | Right-click |
| --- | --- | --- | --- |
| Workspaces | Switch to the workspace | Browse them when they don't all fit | OmniWM's menu: Rename, Close Window |
| OmniWM | The OmniWM menu | — | The same menu |
| Wi-Fi, Bluetooth | Their panel | — | — |
| Battery | Batteries panel | — | Battery settings (the Mac's battery) |
| Volume | Sound panel (middle-click: mute) | Change the volume | Sound menu: outputs, Sound Settings… |
| Keyboard layout | Input Source menu | — | — |
| AirPods orb (recipe off) | Noise control | — | — |
| Microphone | Mute or unmute | — | Input settings |
| Now Playing | Media panel (middle-click: play or pause) | — | — |
| Music behind a video or call ([recipe](https://github.com/olujicz/omniwm-mullion/blob/main/docs/players.md)) | Media panel (middle-click: play or pause) | — | — |
| Meeting countdown | Meeting card: Join, Ignore | — | Open the event |
| System alert (CPU, heat, disk, memory) | System Stats panel | — | — |
| Keep Awake | Turn Keep Awake off | — | OmniWM's menu |
| Control Center | Its panel | — | — |
| Notifications | The list | — | The list, when the click opens Notification Center |
| Clock | Calendar and reminders | — | — |
| Hidden menu bar items | Hidden Bar panel | — | — |
| Power | Lock, Sleep, Log Out, Restart, Shut Down | — | — |
| Menu bar apps | Its menu, or the app's own | — | The app's own menu |
| Weather | Forecast | — | — |
| Column map | Focus that column | — | — |

Mullion's own right-clicks are shortcuts: each is also a plain click away, mostly at a panel's end. Right-click a tile (Option + right-click on one that uses right-click itself) to remove, add or reorder widgets. They are also in **Settings > Styles & Widgets > Bar**, with each widget's [options](https://github.com/olujicz/omniwm-mullion/blob/main/docs/options.md). Your `shell.luau` may set its own `leading` or `trailing` list; it replaces Mullion's, so new widgets appear only once you add them.

**Add Widget…**, on the same glass tile, also offers **Weather**, the **Column map** of the active workspace, **Menu bar apps** (any running app's menu bar item, OmniWM 0.9.5), and OmniWM's own widgets such as Calendar, World Clock and Active Window.

### Commands for shortcuts

Bind these to keys (in `init.luau` or a launcher such as Raycast), or run them from a script:

```sh
omniwmctl shell trigger live join        # join the current meeting
omniwmctl shell trigger live media       # toggle Now Playing
omniwmctl shell trigger controls mic-mute # mute/unmute microphone
omniwmctl shell trigger controls volume  # open or close Sound; also wifi, bluetooth, batteries, extras
omniwmctl shell trigger controls more    # show or hide the tiles behind More
```

`join` opens the same call link as the calendar's **Join** button, so it needs the Mullion helper. A style installed from GitHub or Community opens links by itself only after you allow it (**Settings > Network & Permissions > Opening Links**). Each runs once, however many displays show the bar.

## More

[Options](https://github.com/olujicz/omniwm-mullion/blob/main/docs/options.md) · [Optional dependencies](https://github.com/olujicz/omniwm-mullion/blob/main/docs/optional-dependencies.md) · [Batteries](https://github.com/olujicz/omniwm-mullion/blob/main/docs/batteries.md) · [Bar size per display](https://github.com/olujicz/omniwm-mullion/blob/main/docs/bar-size.md) · [Known issues](https://github.com/olujicz/omniwm-mullion/blob/main/docs/known-issues.md) · [Credits](https://github.com/olujicz/omniwm-mullion/blob/main/docs/credits.md)

## Credits and licences

Style code is GPL-2.0-only, as declared in [style.luau](https://github.com/olujicz/omniwm-mullion/blob/main/styles/mullion/style.luau); the licence text is in [LICENSE](https://github.com/olujicz/omniwm-mullion/blob/main/styles/mullion/LICENSE).

Parts come from [OmniWM](https://github.com/OmniNull/OmniWM) (GPL-2.0-only, © OmniNull) and keep its notices:

- `lib/look.luau` builds on OmniWM's Default skin.
- `lib/actions.luau`, `lib/audio.luau`, `lib/calendar.luau`, `lib/notification-style.luau`, `lib/mullion/palette.luau`, `lib/mullion/system-stats.luau` (the system stats panel's sections), `lib/mullion/media-panel.luau` (the track clock and lyrics list), `widgets/omniwm/` and `widgets/control-center/` are OmniWM's Default versions with local changes, marked in their comments. `widgets/clock/` and `widgets/system-stats/` (model: `lib/mullion/stats-model.luau`) are OmniWM's Default widgets with more options.

Optional extras use [mullion-helper](https://github.com/olujicz/omniwm-mullion/tree/main/helper), [pods-control](https://github.com/raulgg/pods-control), [libimobiledevice](https://libimobiledevice.org) and [OpenLogi](https://github.com/AprilNEA/OpenLogi), each installed separately; the style includes none of them. Thanks to everyone whose work Mullion builds on: see [Credits](https://github.com/olujicz/omniwm-mullion/blob/main/docs/credits.md).
