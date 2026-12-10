# Credits

Mullion stands on other people's work. Thank you to all of them.

## Code Mullion includes

- [OmniWM](https://github.com/OmniNull/OmniWM) by OmniNull (GPL-2.0-only). Mullion's look builds on OmniWM's Default skin. Its actions, sound, calendar, system stats sections, notification style, command palette rows and OmniWM button (with its settings) are OmniWM's Default versions with local changes, and the Now Playing panel's track clock and lyrics list follow OmniWM's. The files keep OmniWM's notices and say when and how they were changed.

## Tools Mullion uses when you install them

None of these ship with Mullion. Each is installed separately and keeps its own licence.

- [pods-control](https://github.com/raulgg/pods-control) by raulgg (MIT): AirPods noise-control modes.
- [libimobiledevice](https://libimobiledevice.org) and [libplist](https://github.com/libimobiledevice/libplist) by the libimobiledevice project (LGPL-2.1-or-later): iPhone, iPad and Apple Watch batteries. `mullion-helper-idevices` loads them at run time when they are installed; it neither includes nor links them. They bring in their own dependencies: [libusbmuxd](https://github.com/libimobiledevice/libusbmuxd) (LGPL-2.1-or-later; its tools GPL-2.0-or-later) and [libimobiledevice-glue](https://github.com/libimobiledevice/libimobiledevice-glue) (LGPL-2.1-or-later) from the same project, and [OpenSSL](https://openssl-library.org) (Apache-2.0).
- [OpenLogi](https://github.com/AprilNEA/OpenLogi) by AprilNEA (Apache-2.0): Logitech batteries.
- [terminal-notifier](https://github.com/julienXX/terminal-notifier) by Eloy Durán and Julien Blanchard (MIT): meeting notifications you click to join, when Signpost is not installed.
- [jq](https://github.com/jqlang/jq) by the jq project (MIT), which macOS ships: the helpers build and read JSON with it.
- [Signpost](https://github.com/olujicz/omniwm-signpost) (MIT), a sister OmniWM widget by the same author: the large meeting alert with **Join**.

## Tools Mullion is built with

Used to check and test Mullion; none ships with it.

- [Luau](https://luau.org) (MIT) and [luau-lsp](https://github.com/JohnnyMorganz/luau-lsp) by JohnnyMorganz (MIT): running and type-checking the style and its tests.
- [ShellCheck](https://www.shellcheck.net) by Vidar Holen (GPL-3.0-or-later), [Ruff](https://docs.astral.sh/ruff/) by Astral (MIT) and [actionlint](https://github.com/rhysd/actionlint) by rhysd (MIT): linting the tools and workflows.
- [mise](https://mise.jdx.dev) by jdx (MIT): pinning those tools.

## Ideas

- [AirBattery](https://github.com/lihaoyun6/AirBattery) by lihaoyun6 showed the way to the batteries panel: reading iPhones with libimobiledevice, and Apple Watches through their paired iPhone's companion service. Mullion shares no code with it.
- Apple's [Human Interface Guidelines](https://developer.apple.com/design/human-interface-guidelines) and macOS UI Kit set the measurements Mullion's sidebar, menus, switches and sliders follow. Its icons are [SF Symbols](https://developer.apple.com/sf-symbols/), which OmniWM draws from macOS.
