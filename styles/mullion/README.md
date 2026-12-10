# Mullion

A vertical Liquid Glass workspace bar, like the bar between window panes, in native macOS colours.

## Previews

![Mullion vertical Liquid Glass bar: active workspace capsule at the top, and Bluetooth, controls (keyboard layout, volume, now playing) and clock capsules at the bottom](previews/bar.png)

## What it changes

A vertical bar of Liquid Glass capsules floating over the wallpaper along the left (or right) edge of every display, with its space reserved so windows tile beside it. Three primary capsules anchor the bar at rest — Workspaces at the top, System & Connectivity (Wi-Fi, Bluetooth, keyboard layout, batteries, volume) above the bottom, and an independent Clock pill near the bottom — while a center-lane Live Activity capsule glides in only while media, a call, a meeting, or an alert is active. Colours follow the macOS appearance and your accent colour.

### Look and motion

- Workspaces and scratchpads sit on one tall Liquid Glass capsule with subtle hairlines between unselected workspaces. The active workspace glides inside a translucent accent-tinted glass lens with full Dock-proportioned app icons and a Dock-style focus dot; inactive occupied workspaces compress to compact mini-icons (single icon or 2×2 folder-style cluster, keeping unread notification dots visible), and empty workspaces recede.
- Windows that share a column are outlined together; in a tabbed column the tabs behind the active one are dimmed until you hover them.
- The center-lane Live Activity capsule stays hidden at rest and appears only while something is live: a meeting soon, Now Playing, heavy CPU, memory pressure (as macOS reports it, not how full memory is), a hot CPU, a nearly full disk, a window or keyboard mode, Wi-Fi off or disconnected (while the System capsule hides its Wi-Fi tile), Keep Awake on, or Secure Input pausing OmniWM's shortcuts — keeping the top and bottom capsules' heights steady.
- The command palette is plain Liquid Glass with round corners, and the selected row is in your accent colour like Spotlight.
- Buttons dip when pressed, alerts and pills grow in and out with a spring, and panels open cleanly as a single Liquid Glass sheet.
- The clock's digits roll to the next minute like an odometer.
- The Wi-Fi tile turns amber on a weak signal, and holds its bars while the signal sits on the edge between two levels, so it does not flicker.

## Choose what the bar shows

Most tiles are their own widget. Remove, add or reorder them in **Settings > Styles & Widgets > Bar**, or right-click one on the bar, and select one there for its options. If your `shell.luau` sets its own `leading` or `trailing` list for this style, that list replaces Mullion's, so new widgets appear only once you add them to it.

On the bar from the start:

- **Clock**: hours over minutes, with the weekday and day under them (option **Show date**). Click it for the month and your events.
- **Notifications**: a bell with the count. Click it for the list, with reply, dismiss and Clear All.
- **Wi-Fi** and **Bluetooth** (in the System capsule) and **Control Center**: click for their panels (networks, devices, sound, displays, Night Shift, Dark Mode). To hide Wi-Fi or Bluetooth, set its tile to **Never** in the Mullion helper's options; removing the `wifi` or `bluetooth` widget only removes its keyboard-shortcut anchor.
- **OmniWM** button: the OmniWM menu, with the layout (Niri or Dwindle) under the logo while **Show Layout** is on. It turns into a lock while Secure Input pauses OmniWM's shortcuts; its **Icon color** option sets the logo's colour.
- **Hidden menu bar items** (`tray`): opens OmniWM's Hidden Bar panel while the Hidden Bar is on (**Settings > Menu Bar**; needs macOS 27 and Full Disk Access). Option: **Show how many items are hidden**.
- **Power**: Lock Screen, Sleep, Log Out, Restart and Shut Down; each can be hidden in its options.
- The Live Activity capsule's alerts each have a switch or threshold in its options (`live`), including the CPU, temperature, disk, memory, meeting, Wi-Fi, Keep Awake and Secure Input alerts; the System capsule (`controls`) holds the main keyboard layout and battery percentage options.

To add in **Add Widget…**, on the same glass tile:

- **Weather** (`weather`): the conditions and temperature once a city is set in its options. Click for the forecast.
- **Brightness** (`brightness`): scroll to change it, click to turn Night Shift on or off, right-click for Displays settings. It shows only on Macs where OmniWM can set the brightness. Options: the percentage, and the step per scroll.
- **Column map** (`columns`): the active workspace's columns in miniature, the focused one in the accent colour; click a column to focus it. Options: from how many columns it shows, and columns per row. While it is on the bar, the workspaces show each window of a stacked Niri column instead of one icon per app, as OmniWM lists column members apart for it.
- OmniWM's own widgets, such as Calendar, World Clock and Active Window.

### Menu bar tiles

The clock, notifications, Wi-Fi, Bluetooth, Control Center, OmniWM, hidden items and power tiles repeat what the macOS menu bar already shows. **Mullion helper** (on the bar as `helper`, where it draws the AirPods noise control orb) watches the menu bar, and its options set each tile to:

- **When the menu bar doesn't show it** (the default; the clock defaults to **Always**): the tile shows while the menu bar hides itself (**System Settings > Menu Bar > Automatically hide and show the menu bar**), or while that item is off in the menu bar (Wi-Fi, Bluetooth, OmniWM's icon) or concealed by the Hidden Bar. Changes show within a few seconds.
- **Always** or **Never**.

Approve **Mullion helper** once under **Settings > Network & Permissions > Programs**; until then, and whenever the helper is off the bar, every tile shows, so a hidden menu bar never takes them away. The same helper reads the iPhone, iPad, Apple Watch and Logitech batteries and the meetings' call links, and watches the Hyper key for shortcut hints; see [Optional dependencies](https://github.com/olujicz/omniwm-mullion/blob/main/docs/optional-dependencies.md).

## Controls and commands

- Scroll over the workspace capsule to step through that display's workspaces.
- Click the clock for the calendar: the month, then the next event within 12 hours on a card (with a **Join** button from 30 minutes before a Google Meet, Zoom or Teams call; a meeting without an end time keeps it for 15 minutes after it starts), then the coming events by day, each with its start and end. The Mullion helper reads the call links from macOS Calendar, through OmniWM's Full Disk Access; when it cannot, the panel says so under the events. With [Signpost](https://github.com/olujicz/omniwm-signpost) installed, a large alert with **Join** fills the middle of every display a minute before each call. Without Signpost, a macOS notification comes instead; with [terminal-notifier](https://github.com/julienXX/terminal-notifier) installed, clicking it joins the call. Cancelled and all-day events and meetings you declined get no alert. To silence a whole calendar (a shared team calendar, say), list it under **Calendars without meeting alerts** in the Mullion helper's options; its meetings keep their **Join** button.
- The bottom capsule shows the Mac's battery, or on a Mac without one the lowest connected device; any other device at 20 % or below adds an alert. Click it for the **Batteries** panel with the Mac, Bluetooth devices and, with optional tools, iPhones, iPads, Apple Watches and Logitech devices. Under the Mac, cells show the battery's health, charge cycles, temperature and power draw (or the adapter's watts), and Low Power Mode while it is on, as far as the Mac reports them. See [Batteries](https://github.com/olujicz/omniwm-mullion/blob/main/docs/batteries.md).
- Click the volume button for the sound panel with the microphone (mute and input level) and its per-app mixer; scroll over the volume button to change the volume, middle-click it to mute. When AirPods or other Bluetooth headphones are the active audio output, the volume icon turns into the headphones/AirPods icon with their battery percentage underneath. Click a CPU, temperature, disk or memory alert in the center Live Activity capsule for system stats; the meeting countdown opens the event, and Now Playing opens the media panel (right-click to play or pause).
- **AirPods noise control** appears as a compact circular orb above the controls capsule while AirPods are the active output (click to expand and switch between Noise Cancellation, Adaptive, Transparency and Off). It needs [pods-control](https://github.com/raulgg/pods-control) (`brew trust --formula raulgg/tap/pods-control` on Homebrew 7 and later, then `brew install raulgg/tap/pods-control`), which is optional, and **Mullion helper** approved under **Settings > Network & Permissions > Programs** (its option can turn noise control off). If your own `shell.luau` lists the bar's widgets, keep `helper` in `trailing` (above `controls`) and remove any old `airpods` entry.
- The **Microphone** capsule appears while an app records or uses the camera, so a call shows as one group: a green camera, and the mic in orange, or red when muted. Click the mic to mute or unmute the default input, through OmniWM's own microphone control. Inputs without a mute control show the mic without a click action. Its option **Show the camera while it is in use** hides the camera when off.
- With more than one keyboard layout enabled, the bottom capsule shows the current one: grey on your main layout, amber on any other. Click it to switch to the next layout, or right-click it for the Input Source menu. The main layout is the first one in **System Settings > Keyboard > Input Sources**. To choose another, set the controls widget's **Main keyboard layout** to an input source ID, or add it to your settings for this style in `~/.config/omniwm/shell/shell.luau`:

  ```lua
  profiles = { mullion = { widgets = { controls = { mainLayout = "com.apple.keylayout.US" } } } },
  ```
- The bar is 48 pt wide; set another width for one display only (slimmer on a Retina display, say); see [Bar size per display](https://github.com/olujicz/omniwm-mullion/blob/main/docs/bar-size.md).

### Commands for shortcuts

Bind these to keys (in `init.luau` or a launcher such as Raycast), or run them from a script:

```sh
omniwmctl shell trigger controls join       # join the meeting running now or starting within 30 minutes
omniwmctl shell trigger controls mic-mute   # mute or unmute the microphone
```

`join` opens the same call link as the calendar's **Join** button, so it needs the Mullion helper. Each runs once, however many displays show the bar.

### Workspace labels

Workspaces show their name as text: a number or a short name in full, a longer name smaller and cut to fit (hover for all of it). A text colour set in Settings > Bar applies to idle labels. To give them SF Symbols, copy `lib/mullion/workspaces.luau` to `~/.config/omniwm/shell/lib/mullion/workspaces.luau` and fill it in:

```lua
return {
    ["💬"] = { symbol = "bubble.left.and.bubble.right.fill", hint = "1", shortcut = "Hyper+1" },
    Web = { symbol = "globe", hint = "2" },
}
```

Your copy wins over the style's and survives updates.

While you hold Hyper, or OmniWM is in a keyboard mode, each symbol turns into its `hint`, and each scratchpad's symbol into the key of its `toggleScratchpad` shortcut from `settings.luau`. Turn this off with the Mullion helper's option **Show shortcut hints on Hyper hold** (`shortcutHints`, on by default). Hints on Hyper hold need the optional [mullion-helper](https://github.com/olujicz/omniwm-mullion/blob/main/docs/optional-dependencies.md#shortcut-hints-mullion-helper) (`brew trust --formula olujicz/tap/mullion-helper`, then `brew install olujicz/tap/mullion-helper`); without it hints show only in keyboard modes.

### Bar on the right

The bar sits on the left. For the right edge, set the position in your profile in `~/.config/omniwm/shell/shell.luau`; panels then open to the left of the bar:

```lua
profiles = { mullion = { workspaceBar = { position = "right" } } },
```

## More

[Optional dependencies](https://github.com/olujicz/omniwm-mullion/blob/main/docs/optional-dependencies.md) · [Batteries](https://github.com/olujicz/omniwm-mullion/blob/main/docs/batteries.md) · [Bar size per display](https://github.com/olujicz/omniwm-mullion/blob/main/docs/bar-size.md) · [Known issues](https://github.com/olujicz/omniwm-mullion/blob/main/docs/known-issues.md) · [Credits](https://github.com/olujicz/omniwm-mullion/blob/main/docs/credits.md)

## Credits and licences

Style code is GPL-2.0-only, as declared in [style.luau](https://github.com/olujicz/omniwm-mullion/blob/main/styles/mullion/style.luau); the licence text is in [LICENSE](https://github.com/olujicz/omniwm-mullion/blob/main/styles/mullion/LICENSE).

Parts come from [OmniWM](https://github.com/OmniNull/OmniWM) (GPL-2.0-only, © OmniNull) and keep its notices:

- `lib/look.luau` builds on OmniWM's Default skin.
- `lib/actions.luau`, `lib/audio.luau`, `lib/calendar.luau`, `lib/notification-style.luau`, `lib/mullion/palette.luau`, `lib/mullion/system-stats.luau` (the system stats panel's sections), `lib/mullion/media-panel.luau` (the track clock and lyrics list) and `widgets/omniwm/` are OmniWM's Default versions with local changes, marked in their comments.

Optional extras use [mullion-helper](https://github.com/olujicz/omniwm-mullion/tree/main/helper), [pods-control](https://github.com/raulgg/pods-control), [libimobiledevice](https://libimobiledevice.org) and [OpenLogi](https://github.com/AprilNEA/OpenLogi), each installed separately; the style includes none of them. Thanks to everyone whose work Mullion builds on: see [Credits](https://github.com/olujicz/omniwm-mullion/blob/main/docs/credits.md).
