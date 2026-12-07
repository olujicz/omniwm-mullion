# Mullion

A vertical Liquid Glass workspace bar, like the bar between window panes, in native macOS colours.

## Previews

Previews are on the way.

## What it changes

A full-height bar on the left of every display, reserved so windows tile beside it. Workspaces and scratchpads sit on one tall dark-tinted glass capsule with a faint rim and soft shadow; the active workspace is accent-tinted glass and the focused app sits on a lighter plate. Empty workspaces recede. At the bottom, one capsule holds volume, now playing and alerts that show only when they matter: a meeting soon, another keyboard layout, heavy CPU, memory pressure (as macOS reports it, not how full memory is), a hot CPU, no network while Wi-Fi is off or disconnected, or Keep Awake on. Colours follow the macOS appearance and your accent colour.

## Controls and commands

- Scroll over the workspace capsule to step through that display's workspaces.
- Batteries: on a Mac with a battery, the bottom capsule shows its level: green while charging, orange from 20 %, red from 10 %. On a Mac without one, such as a Mac mini, it shows the lowest connected Bluetooth device instead, and nothing when none reports a level. A keyboard, mouse or other device at 20 % or below adds an orange alert. Click any of them for the **Batteries** panel: the Mac, every connected device that reports its battery (AirPods per bud and case), iPhones and iPads with [libimobiledevice](https://libimobiledevice.org), and Logitech mice and keyboards with [OpenLogi](https://github.com/AprilNEA/OpenLogi). Both are optional; see **Optional dependencies** in the repository README. OmniWM needs Bluetooth access to list devices; the panel offers to ask for it. Devices that report their battery neither to macOS nor through these tools aren't listed.
- Click the volume button for the sound panel with its per-app mixer, and the artwork for now playing; scroll over the volume button to change the volume, middle-click it to mute. Click an alert to open system stats.
- The **AirPods** capsule appears while AirPods are connected, with battery and volume: scroll for volume, click for the sound panel, middle-click to mute, right-click for noise control. Noise-control modes need [pods-control](https://github.com/raulgg/pods-control) (`brew install raulgg/tap/pods-control`), which is optional: without it the capsule shows the AirPods without their modes. Approve the AirPods helper in **Settings > Network & Permissions > Programs**.
- The **Microphone and camera** capsule appears while an app records or uses the camera, so a call shows as one group: a green camera, and the mic in orange, or red when muted. Click the mic to mute or unmute the default input, through OmniWM's own microphone control. Inputs without a mute control show the mic without a click action.
- With more than one keyboard layout enabled, the bottom capsule shows the current one: grey on your main layout, amber on any other. Click it to switch to the next layout. The main layout is the first one in **System Settings > Keyboard > Input Sources**. To choose another, set the controls widget's **Main keyboard layout** to an input source ID, or add it to your settings for this style in `~/.config/omniwm/shell/shell.luau`:

  ```lua
  profiles = { mullion = { widgets = { controls = { mainLayout = "com.apple.keylayout.US" } } } },
  ```
- **Timer** and **World Clock** are island components. Mullion keeps OmniWM's default island, which does not show components; they appear with an island root that mounts them.

### Bar size per display

The bar is 40 pt wide, and everything on it scales with that width. That suits Retina displays; on a non-Retina display such as a 1080p monitor, 48 pt reads better. Set the width per display in `~/.config/omniwm/shell/shell.luau`. The `id` must be a UUID, or OmniWM ignores the entry:

```lua
profiles = { mullion = { monitorBarOverrides = {
    -- id: uuidgen; monitorName and monitorDisplayUUID: omniwmctl query displays
    { id = "6C3A0A5B-0FF9-498E-8B84-CD94D52225F7", monitorName = "DELL S2723HC (1)",
      monitorDisplayUUID = "51875B87-0007-4258-BA55-20D445818FB2", height = 48 },
} } },
```

Mullion can't choose this width itself. OmniWM sets the bar's size from the settings before the style draws, and it doesn't tell styles a display's pixel density or Retina scale: the bar context has only the monitor's name and ID, and `system.displays` only its size and refresh rate. Automatic sizing would need OmniWM to pass the display's scale to styles, or to let a style set the bar width per display.

### Workspace labels

Workspaces named with a number show that number; others keep their default label. To give them SF Symbols, copy `lib/mullion/workspaces.luau` to `~/.config/omniwm/shell/lib/mullion/workspaces.luau` and fill it in:

```lua
return {
    ["💬"] = { symbol = "bubble.left.and.bubble.right.fill", hint = "1", shortcut = "Hyper+1" },
    Web = { symbol = "globe", hint = "2" },
}
```

Your copy wins over the style's and survives updates.

## Known issues

- **Microphone capsule stays on after a call.** After a Google Meet call in Chrome, the capsule can stay orange after the call ends, even once the tab is closed. Nothing is recording then: macOS shows no orange dot, and Core Audio reports no process using an input. Mullion only shows OmniWM's `privacy.microphone`; OmniWM (`PrivacyMonitor`) updates it when Core Audio notifies a change and seems to miss the notice when Chrome ends its audio process while it is still recording. Restarting OmniWM clears it. Seen with OmniWM 0.9.0; not yet reported upstream.

## Credits and licences

Style code is GPL-2.0-only, as declared in [style.luau](style.luau); the licence text is in [LICENSE](LICENSE).

Parts come from [OmniWM](https://github.com/OmniNull/OmniWM) (GPL-2.0-only, © OmniNull) and keep its notices:

- `lib/look.luau` builds on OmniWM's Default skin.
- `lib/audio.luau` and `widgets/system-stats/` are OmniWM's Default versions with local changes, marked in their comments.
- The Timer and World Clock components and `lib/lake/` come from OmniWM's Lake style 2.0.0, with their text made translatable.

Noise control uses [pods-control](https://github.com/raulgg/pods-control), installed separately; Mullion does not include it.
