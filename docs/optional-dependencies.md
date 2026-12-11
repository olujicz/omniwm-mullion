# Optional dependencies

Mullion needs nothing besides OmniWM. A few extras light up only when you have the matching devices and install the matching tool:

| You have | Install | You get |
| --- | --- | --- |
| AirPods | [pods-control](https://github.com/raulgg/pods-control) | Noise control on the bar while AirPods are the sound output |
| iPhone, iPad or Apple Watch | [mullion-helper](../helper/README.md) and [libimobiledevice](https://libimobiledevice.org) | Their batteries in the Batteries panel |
| Logitech mouse or keyboard | [OpenLogi](https://github.com/AprilNEA/OpenLogi) | Their batteries in the Batteries panel |
| Meetings with a call link | [terminal-notifier](https://github.com/julienXX/terminal-notifier) | Click the meeting notification to join (only without Signpost) |
| Want shortcut hints while holding Hyper | [mullion-helper](../helper/README.md) | Workspace and scratchpad shortcut keys on Hyper hold |

Mullion has one helper that OmniWM asks you to approve under **Settings > Network & Permissions > Programs**: **Mullion helper**. From OmniWM builds after 0.9.0, the approval covers one Mullion version, so OmniWM asks again after each Mullion update. It reads what the menu bar shows (see [Menu bar tiles](../styles/mullion/README.md#menu-bar-tiles)), meetings' call links from macOS Calendar, and the iPhone, iPad, Apple Watch and Logitech batteries. It also runs AirPods noise control and watches the Hyper key for shortcut hints. Without a tool, its part stays idle and nothing else changes. Install a tool later and Mullion picks it up by itself, with no restart: within five minutes for pods-control, a minute for the others.

OmniWM's approval covers the Mullion helper script, not the tools it runs: like pods-control, `mullion-helper` runs because you installed it. The `mullion-helper` formula installs two programs. `mullion-helper` watches the Hyper key, and `mullion-helper-idevices` reads iPhone, iPad and Apple Watch batteries. macOS counts `mullion-helper` as part of OmniWM, which starts it, so Input Monitoring is OmniWM's to allow. `mullion-helper` loads no outside library. `mullion-helper-idevices` loads Homebrew's libimobiledevice only after checking every library it would load, and runs without OmniWM's permissions.

## AirPods noise control (pods-control)

```sh
brew trust --formula raulgg/tap/pods-control   # Homebrew 7 and later
brew install raulgg/tap/pods-control
```

Approve **Mullion helper**. It draws a noise control orb above the controls capsule while AirPods are the sound output. Click it to switch between Noise Cancellation, Adaptive, Transparency and Off. Its option **Show AirPods noise control** (`noiseControl`) turns the orb off. With the OmniFlex recipe **Mullion AirPods** on, noise control sits in the sound panel instead, as in the macOS Sound menu; see [Noise control in the sound panel](noise-control.md). The AirPods battery and volume show in the controls capsule's volume button without pods-control.

## iPhone, iPad and Apple Watch batteries (mullion-helper and libimobiledevice)

```sh
brew trust --formula olujicz/tap/mullion-helper   # Homebrew 7 and later
brew install olujicz/tap/mullion-helper libimobiledevice
```

Connect the iPhone by USB once and tap **Trust**. To read it without the cable, also turn on **Show this iPhone when on Wi-Fi** for it in Finder. Approve **Mullion helper**. The first Wi-Fi read asks to find devices on your local network for **Mullion helper**: choose **Allow**. Without it, only USB works. To change it later, see **System Settings > Privacy & Security > Local Network**. Over USB the battery is read every minute; over Wi-Fi every three minutes, since each read wakes the device.

An Apple Watch is read through the iPhone it is paired with. It shows while that iPhone is reachable over USB or Wi-Fi; Bluetooth alone isn't enough. The level is the one the Watch last reported to the iPhone. `mullion-helper idevices` hands the reading to `mullion-helper-idevices`, installed with it, which loads libimobiledevice when it runs. With either one missing, these batteries are left out and nothing else changes.

## Logitech batteries (OpenLogi)

```sh
brew install --cask openlogi
```

Open OpenLogi once and grant **Accessibility** and **Input Monitoring** when macOS asks. Mullion reads batteries from its running agent (`openlogi api devices`), so keep it open; it can start at login. Approve **Mullion helper**. OpenLogi replaces Logi Options+: quit and remove Logi Options+, since both drive the same devices. Logitech devices that report their battery over Bluetooth already show without OpenLogi. macOS doesn't report most of them, such as the MX Master mice.

## Meeting notifications (terminal-notifier)

```sh
brew install terminal-notifier
```

A minute before each meeting with a call, Mullion shows [Signpost](https://github.com/olujicz/omniwm-signpost)'s alert when Signpost is installed. Without Signpost it posts a macOS notification instead. Plain notifications come from Script Editor and only tell; with terminal-notifier, clicking one opens the call. Allow notifications for Script Editor or terminal-notifier in **System Settings > Notifications** if none show.

## Shortcut hints (mullion-helper)

```sh
brew trust --formula olujicz/tap/mullion-helper   # Homebrew 7 and later
brew install olujicz/tap/mullion-helper
```

While you hold Hyper, workspace and scratchpad symbols turn into their shortcut keys (see [Workspace labels](../styles/mullion/README.md#workspace-labels)). The Mullion helper runs `mullion-helper watch-hyper` to watch the Hyper key. Allow **OmniWM** under **System Settings > Privacy & Security > Input Monitoring**, since macOS checks the app that starts the helper. With that permission the helper waits for key events. Without it, hints still work, but the helper checks the keyboard every 25 ms. Without mullion-helper, hints still show in OmniWM's keyboard modes, not on Hyper hold. The Mullion helper's option **Show shortcut hints on Hyper hold** (`shortcutHints`) turns them off.
