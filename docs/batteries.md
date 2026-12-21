# Batteries

![The Batteries panel in Dark and Light Mode beside the bar: the MacBook charging at 95 %, its cycles and power draw, then an iPhone, a mouse and a keyboard](../styles/mullion/previews/batteries.png)

## In the bar

The bottom capsule shows one battery:

- On a Mac with a battery, its level: green while charging, orange from 20 %, red from 10 %.
- On a Mac without one, such as a Mac mini, the lowest connected device instead, and nothing when no device reports a level.

Headphones, a keyboard, a mouse or any other device at 20 % or below adds an alert to the capsule, orange, or red from 10 %. The volume button shows only the volume, even when headphones are the sound output.

On the vertical bar, a ring around the battery's symbol fills to its charge, with no number in it. On a horizontal bar, the percentage sits beside the symbol. The colours warn, and the tooltip and the Batteries panel keep the level.

## Batteries panel

Click the battery, or a low-battery alert, for the **Batteries** panel. It lists the Mac and every connected device that reports a level, lowest first; AirPods show each bud and the case. Under the Mac, cells show the battery's health, charge cycles, temperature and power draw (or the adapter's watts), as far as the Mac reports them. Low Power Mode shows while it is on. **Extras** in Control Center says which of the optional tools below are ready, and what to do for the others.

| Devices | Source |
| --- | --- |
| Bluetooth keyboards, mice, headphones | OmniWM, once it has Bluetooth access (the panel offers to ask) |
| iPhone, iPad, Apple Watch (through its iPhone) | [mullion-helper](optional-dependencies.md#iphone-ipad-and-apple-watch-batteries-mullion-helper), optional |
| Logitech mice and keyboards | [OpenLogi](optional-dependencies.md#logitech-batteries-openlogi), optional |

A device Bluetooth already lists isn't listed twice. Devices that report their battery neither to macOS nor through these tools aren't listed.
