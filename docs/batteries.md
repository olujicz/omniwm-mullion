# Batteries

## In the bar

The bottom capsule shows one battery:

- On a Mac with a battery, its level: green while charging, orange from 20 %, red from 10 %.
- On a Mac without one, such as a Mac mini, the lowest connected device instead, and nothing when no device reports a level.

A keyboard, mouse or other device at 20 % or below adds an orange alert to the capsule. Headphones show their battery on their own button instead.

## Batteries panel

Click the battery, or a low-battery alert, for the **Batteries** panel. It lists the Mac and every connected device that reports a level, lowest first; AirPods show each bud and the case.

| Devices | Source |
| --- | --- |
| Bluetooth keyboards, mice, headphones | OmniWM, once it has Bluetooth access (the panel offers to ask) |
| iPhone, iPad | [libimobiledevice](optional-dependencies.md#iphone-and-ipad-batteries-libimobiledevice), optional |
| Logitech mice and keyboards | [OpenLogi](optional-dependencies.md#logitech-batteries-openlogi), optional |

A device Bluetooth already lists isn't listed twice. Devices that report their battery neither to macOS nor through these tools, such as the Apple Watch, aren't listed.
