# Mullion

A vertical Liquid Glass workspace bar, like the bar between window panes, in native macOS colours.

## Previews

Previews are on the way.

## What it changes

A full-height bar on the left of every display, reserved so windows tile beside it. Workspaces and scratchpads sit on one tall dark-tinted glass capsule with a faint rim and soft shadow; the active workspace is accent-tinted glass and the focused app sits on a lighter plate. Empty workspaces recede. At the bottom, one capsule holds volume, now playing and alerts that show only when they matter: a meeting soon, another keyboard layout, heavy CPU, memory pressure, a hot CPU, the camera in use, Wi-Fi down or Keep Awake on. Colours follow the macOS appearance and your accent colour.

## Controls and commands

- Scroll over the workspace capsule to step through workspaces.
- Click a bottom button to open its panel: volume and per-app mixer, now playing, system stats.
- The **AirPods** capsule appears while AirPods are connected, with battery and volume: scroll for volume, click for the sound panel, middle-click to mute, right-click for noise control. Noise-control modes need [pods-control](https://github.com/raulgg/pods-control) (`brew install raulgg/tap/pods-control`); approve the AirPods helper in **Settings > Network & Permissions > Programs**.
- The **Microphone** capsule appears while an app records; click it to mute or unmute the default input. Approve its helper in **Settings > Network & Permissions > Programs**. The helper is built from `widgets/mic/mic.swift` on first start, which needs the Xcode Command Line Tools.
- The bottom capsule shows a chip while you type in a keyboard layout other than your main one; click it to switch back. The main layout is the first one in **System Settings > Keyboard > Input Sources**. To choose another, add it to your settings for this style in `~/.config/omniwm/shell/shell.luau`:

  ```lua
  profiles = { mullion = { widgets = { controls = { mainLayout = "com.apple.keylayout.US" } } } },
  ```
- **Timer** and **World Clock** are island components. Mullion keeps OmniWM's default island, which does not show components; they appear with an island root that mounts them.

### Workspace labels

Workspaces named with a number show that number; others keep their default label. To give them SF Symbols, copy `lib/mullion/workspaces.luau` to `~/.config/omniwm/shell/lib/mullion/workspaces.luau` and fill it in:

```lua
return {
    ["💬"] = { symbol = "bubble.left.and.bubble.right.fill", hint = "1", shortcut = "Hyper+1" },
    Web = { symbol = "globe", hint = "2" },
}
```

Your copy wins over the style's and survives updates.

## Credits and licences

Style code is GPL-2.0-only, as declared in [style.luau](style.luau); the licence text is in [LICENSE](LICENSE).

Parts come from [OmniWM](https://github.com/OmniNull/OmniWM) (GPL-2.0-only, © OmniNull) and keep its notices:

- `lib/look.luau` builds on OmniWM's Default skin.
- `lib/audio.luau` and `widgets/system-stats/` are OmniWM's Default versions with local changes, marked in their comments.
- The Timer and World Clock components and `lib/lake/` come from OmniWM's Lake style 2.0.0, with their text made translatable.

Noise control uses [pods-control](https://github.com/raulgg/pods-control), installed separately; Mullion does not include it.
