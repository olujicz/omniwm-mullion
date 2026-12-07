# OmniWM Mullion

An [OmniWM](https://github.com/OmniNull/OmniWM) shell style: a vertical Liquid Glass workspace bar in native macOS colours. See [styles/mullion](styles/mullion/README.md).

## Install

In OmniWM, open **Settings > Styles & Widgets > Get Styles > Add from GitHub…**, paste this repository's URL, install **Mullion** and choose **Use Style**.

### Optional: AirPods noise control

The AirPods capsule shows battery and volume on its own. To switch noise control (Noise Cancellation, Adaptive, Transparency, Off) from the bar, install [pods-control](https://github.com/raulgg/pods-control):

```sh
brew install raulgg/tap/pods-control
```

Then approve the **airpods** helper in OmniWM **Settings > Network & Permissions > Programs**. Without AirPods, or without pods-control, nothing else changes: the capsule hides its modes, and its tooltip says what to install. Mullion picks pods-control up within 30 seconds of installing it, with no restart.

### Optional: iPhone and iPad batteries

The Batteries panel lists the Mac and its Bluetooth devices on its own. To add iPhones and iPads, install [libimobiledevice](https://libimobiledevice.org):

```sh
brew install libimobiledevice
```

Connect the iPhone by USB once and tap **Trust**. To read it without the cable, also turn on **Show this iPhone when on Wi-Fi** for it in Finder. Then approve the **idevices** helper in OmniWM **Settings > Network & Permissions > Programs**. Without libimobiledevice nothing else changes, and Mullion picks it up within a minute of installing it. The Apple Watch isn't listed: libimobiledevice has no tool for it.

## Develop

The style lives in `styles/mullion/`; only that folder is installed.

```sh
make check      # type-check the style and its strings against the installed OmniWM (needs luau-lsp)
make install    # copy the style to ~/.config/omniwm/shell/mullion
make uninstall  # move it to ~/.config/omniwm/shell/.backups/make-mullion-<date>
```

`make install` does not select the style. Choose it in **Settings > Styles & Widgets**, or run `omniwmctl shell profile mullion`. Raise `version` in `styles/mullion/style.luau` to offer gallery users an update.

## Licence

GPL-2.0-only. See [LICENSE](LICENSE).
