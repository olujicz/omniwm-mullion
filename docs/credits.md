# Credits

Mullion stands on other people's work. Thank you to all of them.

## Code Mullion includes

- [OmniWM](https://github.com/OmniNull/OmniWM) by OmniNull (GPL-2.0-only). Mullion's look builds on OmniWM's Default skin. Its actions, sound, calendar, system stats network section, notification style, command palette rows and OmniWM button (with its settings) are OmniWM's Default versions with local changes, and the Now Playing panel's track clock and lyrics list follow OmniWM's. The files keep OmniWM's notices and say when and how they were changed.

## Tools Mullion uses when you install them

None of these ship with Mullion. Each is installed separately and keeps its own licence.

- [pods-control](https://github.com/raulgg/pods-control) by raulgg (MIT): AirPods noise-control modes.
- [libimobiledevice](https://libimobiledevice.org) and [libplist](https://github.com/libimobiledevice/libplist) by the libimobiledevice project (LGPL-2.1-or-later): iPhone, iPad and Apple Watch batteries. `mullion-helper-idevices` loads them at run time when they are installed; it neither includes nor links them.
- [OpenLogi](https://github.com/AprilNEA/OpenLogi) by AprilNEA (Apache-2.0): Logitech batteries.
- [terminal-notifier](https://github.com/julienXX/terminal-notifier) by Julien Blanchard (MIT): meeting notifications you click to join, when Signpost is not installed.
- [jq](https://github.com/jqlang/jq) by the jq project, which macOS ships: the helpers build and read JSON with it.

## Ideas

- [AirBattery](https://github.com/lihaoyun6/AirBattery) by lihaoyun6 showed the way to the batteries panel: reading iPhones with libimobiledevice, and Apple Watches through their paired iPhone's companion service. Mullion shares no code with it.
