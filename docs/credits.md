# Credits

Mullion stands on other people's work. Thank you to all of them.

## Code Mullion includes

- [OmniWM](https://github.com/OmniNull/OmniWM) by OmniNull (GPL-2.0-only). Mullion's look builds on OmniWM's Default skin. Its sound, system-stats, notification style, command palette rows and OmniWM button are OmniWM's Default versions with local changes, and the Timer and World Clock components and `lib/lake/` come from the Lake style. The files keep OmniWM's notices.

## Tools Mullion uses when you install them

None of these ship with Mullion. Each is installed separately and keeps its own licence.

- [pods-control](https://github.com/raulgg/pods-control) by raulgg (MIT): AirPods noise-control modes.
- [libimobiledevice](https://libimobiledevice.org) and [libplist](https://github.com/libimobiledevice/libplist) by the libimobiledevice project (LGPL-2.1): iPhone, iPad and Apple Watch batteries. Mullion's Watch reader, `widgets/helper/watch-battery.c`, links against them.
- [OpenLogi](https://github.com/AprilNEA/OpenLogi) by AprilNEA (Apache-2.0): Logitech batteries.
- [jq](https://github.com/jqlang/jq) by the jq project, which macOS ships: the helpers build and read JSON with it.

## Ideas

- [AirBattery](https://github.com/lihaoyun6/AirBattery) by lihaoyun6 showed the way to the batteries panel: reading iPhones with libimobiledevice, and Apple Watches through their paired iPhone's companion service. Mullion shares no code with it.
