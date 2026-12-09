# Optional dependencies

Mullion needs nothing besides OmniWM. A few extras light up only when you have the matching devices and install the matching tool:

| You have | Install | You get |
| --- | --- | --- |
| AirPods | [pods-control](https://github.com/raulgg/pods-control) | Noise control on the bar while AirPods play |
| iPhone, iPad or Apple Watch | [libimobiledevice](https://libimobiledevice.org) | Their batteries in the Batteries panel |
| Logitech mouse or keyboard | [OpenLogi](https://github.com/AprilNEA/OpenLogi) | Their batteries in the Batteries panel |
| Meetings with a call link | [terminal-notifier](https://github.com/julienXX/terminal-notifier) | Click the meeting notification to join (only without Signpost) |
| Apple Watch, or shortcut hints on Hyper hold | Xcode Command Line Tools (`xcode-select --install`) | The helper builds its small Watch and Hyper key readers |

Mullion has one helper that OmniWM asks you to approve once, under **Settings > Network & Permissions > Programs**: **Mullion helper**, which reads what the menu bar shows (see [Menu bar tiles](../styles/mullion/README.md#menu-bar-tiles)), meetings' call links from macOS Calendar, and the iPhone, iPad, Apple Watch and Logitech batteries, runs AirPods noise control, and watches the Hyper key for shortcut hints. Without a tool, its part stays idle and nothing else changes. Install a tool later and Mullion picks it up by itself (within five minutes for pods-control, a minute for the others), with no restart.

## AirPods noise control (pods-control)

```sh
brew install raulgg/tap/pods-control
```

Approve **Mullion helper**, which draws a noise control orb above the controls capsule while AirPods are the active output: click it to switch between Noise Cancellation, Adaptive, Transparency and Off. Its option **Show AirPods noise control** (`noiseControl`) turns the orb off. The AirPods battery and volume show in the controls capsule's volume button without pods-control.

## iPhone, iPad and Apple Watch batteries (libimobiledevice)

```sh
brew install libimobiledevice
```

Connect the iPhone by USB once and tap **Trust**. To read it without the cable, also turn on **Show this iPhone when on Wi-Fi** for it in Finder. Approve **Mullion helper**. Over USB the battery is read every minute; over Wi-Fi every three minutes, since each read wakes the device.

An Apple Watch is read through the iPhone it is paired with, so it shows while that iPhone is reachable over USB or Wi-Fi (Bluetooth alone isn't enough), with the level the Watch last reported to it. libimobiledevice has no command for this, so the helper builds a small reader, `widgets/helper/watch-battery.c`, each time the helper starts, into the helper's private temporary folder, and checks it before every run. That needs the Xcode Command Line Tools (`xcode-select --install`); without them the iPhone still shows, the Watch doesn't.

## Logitech batteries (OpenLogi)

```sh
brew install --cask openlogi
```

Open OpenLogi once and grant **Accessibility** and **Input Monitoring** when macOS asks; Mullion reads batteries from its running agent (`openlogi api devices`), so keep it open (it can start at login). Approve **Mullion helper**. OpenLogi replaces Logi Options+: quit and remove Logi Options+, since both drive the same devices. Logitech devices that report their battery over Bluetooth already show without OpenLogi; macOS doesn't report most of them, such as the MX Master mice.

## Meeting notifications (terminal-notifier)

```sh
brew install terminal-notifier
```

A minute before each meeting with a call, Mullion shows [Signpost](https://github.com/olujicz/omniwm-signpost)'s alert when Signpost is installed. Without Signpost it posts a macOS notification instead. Plain notifications come from Script Editor and only tell; with terminal-notifier, clicking one opens the call. Allow notifications for Script Editor or terminal-notifier in **System Settings > Notifications** if none show.

## Shortcut hints (Xcode Command Line Tools)

```sh
xcode-select --install
```

While you hold Hyper, workspace and scratchpad symbols turn into their shortcut keys (see [Workspace labels](../styles/mullion/README.md#workspace-labels)). The helper builds a small key watcher, `widgets/helper/watch-hyper.c`, with clang when it starts, into its private temporary folder; that needs the Xcode Command Line Tools. Without them hints still show in OmniWM's keyboard modes, not on Hyper hold. The Mullion helper's option **Show shortcut hints on Hyper hold** (`shortcutHints`) turns them off.
