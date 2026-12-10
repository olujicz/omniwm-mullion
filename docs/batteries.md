# Batteries

## In the bar

The bottom capsule shows one battery:

- On a Mac with a battery, its level: green while charging, orange from 20 %, red from 10 %.
- On a Mac without one, such as a Mac mini, the lowest connected device instead, and nothing when no device reports a level.

A keyboard, mouse or other device at 20 % or below adds an alert to the capsule, orange, or red from 10 %. Headphones that are the sound output show their battery on the volume button instead.

The percentage sits under each battery symbol. To show the symbols alone, turn off the controls widget's **Show battery percentage**, or set it in `~/.config/omniwm/shell/shell.luau`:

```lua
profiles = { mullion = { widgets = { controls = { batteryPercent = false } } } },
```

The colours still warn, and the tooltip and the Batteries panel keep the level.

## Batteries panel

Click the battery, or a low-battery alert, for the **Batteries** panel. It lists the Mac and every connected device that reports a level, lowest first; AirPods show each bud and the case. Under the Mac, cells show the battery's health, charge cycles, temperature and power draw (or the adapter's watts), as far as the Mac reports them. Low Power Mode shows while it is on.

| Devices | Source |
| --- | --- |
| Bluetooth keyboards, mice, headphones | OmniWM, once it has Bluetooth access (the panel offers to ask) |
| iPhone, iPad, Apple Watch (through its iPhone) | [mullion-helper and libimobiledevice](optional-dependencies.md#iphone-ipad-and-apple-watch-batteries-mullion-helper-and-libimobiledevice), optional |
| Logitech mice and keyboards | [OpenLogi](optional-dependencies.md#logitech-batteries-openlogi), optional |

A device Bluetooth already lists isn't listed twice. Devices that report their battery neither to macOS nor through these tools, aren't listed.
