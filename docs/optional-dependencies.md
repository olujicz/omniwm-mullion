# Optional dependencies

Mullion needs nothing besides OmniWM. A few extras light up only when you have the matching devices and install the matching tool:

| You have | Install | You get |
| --- | --- | --- |
| AirPods | [pods-control](https://github.com/raulgg/pods-control) | Noise-control modes in the AirPods capsule |
| iPhone or iPad | [libimobiledevice](https://libimobiledevice.org) | Their batteries in the Batteries panel |
| Logitech mouse or keyboard | [OpenLogi](https://github.com/AprilNEA/OpenLogi) | Their batteries in the Batteries panel |

Each one runs through a small helper that OmniWM asks you to approve once, under **Settings > Network & Permissions > Programs**. Without the tool, its helper stays idle and nothing else changes. Install a tool later and Mullion picks it up by itself (within 30 seconds for pods-control, a minute for the others), with no restart.

## AirPods noise control (pods-control)

```sh
brew install raulgg/tap/pods-control
```

Approve the **airpods** helper. The AirPods capsule shows battery and volume without it; with it, it also switches noise control (Noise Cancellation, Adaptive, Transparency, Off). Without pods-control the tooltip says what to install.

## iPhone and iPad batteries (libimobiledevice)

```sh
brew install libimobiledevice
```

Connect the iPhone by USB once and tap **Trust**. To read it without the cable, also turn on **Show this iPhone when on Wi-Fi** for it in Finder. Approve the **idevices** helper. The Apple Watch isn't listed: libimobiledevice has no tool for it.

## Logitech batteries (OpenLogi)

```sh
brew install --cask openlogi
```

Open OpenLogi once and grant **Accessibility** and **Input Monitoring** when macOS asks; Mullion reads batteries from its running agent (`openlogi api devices`), so keep it open (it can start at login). Approve the **logitech** helper. OpenLogi replaces Logi Options+: quit and remove Logi Options+, since both drive the same devices. Logitech devices that report their battery over Bluetooth already show without OpenLogi; macOS doesn't report most of them, such as the MX Master mice.
