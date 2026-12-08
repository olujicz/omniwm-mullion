# Optional dependencies

Mullion needs nothing besides OmniWM. A few extras light up only when you have the matching devices and install the matching tool:

| You have | Install | You get |
| --- | --- | --- |
| AirPods | [pods-control](https://github.com/raulgg/pods-control) | Noise-control modes in the AirPods capsule |
| iPhone, iPad or Apple Watch | [libimobiledevice](https://libimobiledevice.org) | Their batteries in the Batteries panel |
| Logitech mouse or keyboard | [OpenLogi](https://github.com/AprilNEA/OpenLogi) | Their batteries in the Batteries panel |
| Meetings with a call link | [terminal-notifier](https://github.com/julienXX/terminal-notifier) | Click the meeting notification to join (only without Signpost) |

Mullion has one helper that OmniWM asks you to approve once, under **Settings > Network & Permissions > Programs**: **Mullion helper**, which reads what the menu bar shows (see [Menu bar tiles](../styles/mullion/README.md#menu-bar-tiles)), meetings' call links from macOS Calendar, and the iPhone, iPad, Apple Watch and Logitech batteries, and runs AirPods noise control. Without a tool, its part stays idle and nothing else changes. Install a tool later and Mullion picks it up by itself (within five minutes for pods-control, a minute for the others), with no restart.

## AirPods noise control (pods-control)

```sh
brew install raulgg/tap/pods-control
```

Approve **Mullion helper**, which draws the AirPods capsule; its options can hide the capsule, its battery percentage or its noise control. The AirPods capsule shows battery and volume without it; with it, it also switches noise control (Noise Cancellation, Adaptive, Transparency, Off). Without pods-control the tooltip says what to install.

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
