# Credits

Mullion stands on other people's work. Thank you to all of them.

## Code Mullion includes

- [OmniWM](https://github.com/OmniNull/OmniWM) by OmniNull (GPL-2.0-only). Mullion's look builds on OmniWM's Default skin. Its actions, sound, calendar, system stats sections, notification style, command palette rows, OmniWM button (with its settings) and clock are OmniWM's Default versions with local changes. The Now Playing panel's track clock and lyrics list follow OmniWM's. The files keep OmniWM's notices and say when and how they were changed.

  Mullion's style code is GPL-2.0-only, as declared in [style.luau](../styles/mullion/style.luau); the licence text is in [LICENSE](../styles/mullion/LICENSE). The files from OmniWM:

  - `lib/look.luau` builds on OmniWM's Default skin.
  - `lib/actions.luau`, `lib/audio.luau`, `lib/calendar.luau`, `lib/notification-style.luau`, `lib/mullion/palette.luau`, `lib/mullion/system-stats.luau` (the system stats panel's sections), `lib/mullion/media-panel.luau` (the track clock and lyrics list), `widgets/omniwm/` and `widgets/control-center/` are OmniWM's Default versions with local changes, marked in their comments.
  - `widgets/clock/` and `widgets/system-stats/` (model: `lib/mullion/stats-model.luau`) are OmniWM's Default widgets with more options.

## Tools Mullion uses when you install them

None of these ship with Mullion. Each is installed separately and keeps its own licence.

- [pods-control](https://github.com/raulgg/pods-control) by raulgg (MIT): AirPods noise-control modes.
- [libimobiledevice](https://libimobiledevice.org) and [libplist](https://github.com/libimobiledevice/libplist) by the libimobiledevice project (LGPL-2.1-or-later): iPhone, iPad and Apple Watch batteries. `mullion-helper-idevices` loads them at run time when they are installed; it neither includes nor links them. They load their own dependencies: [libusbmuxd](https://github.com/libimobiledevice/libusbmuxd) (LGPL-2.1-or-later; its tools GPL-2.0-or-later) and [libimobiledevice-glue](https://github.com/libimobiledevice/libimobiledevice-glue) (LGPL-2.1-or-later) from the same project, and [OpenSSL](https://openssl-library.org) (Apache-2.0).
- [OpenLogi](https://github.com/AprilNEA/OpenLogi) by AprilNEA (Apache-2.0): Logitech batteries.
- [terminal-notifier](https://github.com/julienXX/terminal-notifier) by Eloy Durán and Julien Blanchard (MIT): meeting notifications you click to join, when OmniWM can't show the meeting card.
- [jq](https://github.com/jqlang/jq) by the jq project (MIT), which macOS ships: the helpers build and read JSON with it.

## Tools Mullion is built with

Used to check and test Mullion; none ships with it.

- [Luau](https://luau.org) (MIT) and [luau-lsp](https://github.com/JohnnyMorganz/luau-lsp) by JohnnyMorganz (MIT): running and type-checking the style and its tests.
- [ShellCheck](https://www.shellcheck.net) by Vidar Holen (GPL-3.0-or-later) and [actionlint](https://github.com/rhysd/actionlint) by rhysd (MIT): linting the tools and workflows.
- [mise](https://mise.jdx.dev) by jdx (MIT): pinning those tools.

## Ideas

- [AirBattery](https://github.com/lihaoyun6/AirBattery) by lihaoyun6 showed the way to the batteries panel: reading iPhones with libimobiledevice, and Apple Watches through their paired iPhone's companion service. Mullion shares no code with it.
- Apple's [Human Interface Guidelines](https://developer.apple.com/design/human-interface-guidelines) and macOS UI Kit set the measurements Mullion's sidebar, menus, switches and sliders follow. Its icons are [SF Symbols](https://developer.apple.com/sf-symbols/), which OmniWM draws from macOS.
