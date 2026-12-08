# OmniWM Mullion

An [OmniWM](https://github.com/OmniNull/OmniWM) shell style: a vertical Liquid Glass workspace bar in native macOS colours. See [styles/mullion](styles/mullion/README.md).

## Install

In OmniWM, open **Settings > Styles & Widgets > Get Styles > Add from GitHub…**, paste this repository's URL, install **Mullion** and choose **Use Style**.

## Optional dependencies

Mullion needs nothing besides OmniWM. A few extras light up when you have the devices and install the tool:

| You have | Install | You get |
| --- | --- | --- |
| AirPods | [pods-control](https://github.com/raulgg/pods-control) | Noise-control modes in the AirPods capsule |
| iPhone, iPad or Apple Watch | [libimobiledevice](https://libimobiledevice.org) | Their batteries in the Batteries panel |
| Logitech mouse or keyboard | [OpenLogi](https://github.com/AprilNEA/OpenLogi) | Their batteries in the Batteries panel |
| Meetings with a call link | [terminal-notifier](https://github.com/julienXX/terminal-notifier) | Click the meeting notification to join (only without [Signpost](https://github.com/olujicz/omniwm-signpost)) |

Setup for each: [docs/optional-dependencies.md](docs/optional-dependencies.md).

## Documentation

- [Optional dependencies](docs/optional-dependencies.md)
- [Batteries](docs/batteries.md)
- [Bar size per display](docs/bar-size.md)
- [Known issues](docs/known-issues.md)
- [OmniWM bugs to report](docs/upstream-bugs.md)
- [Credits](docs/credits.md)
- [Style overview and controls](styles/mullion/README.md)

## Develop

The style lives in `styles/mullion/`; only that folder is installed.

```sh
make check      # type-check the style and its strings against the installed OmniWM (needs luau-lsp)
make test       # unit tests for the helper and call links (needs luau)
make install    # copy the style to ~/.config/omniwm/shell/mullion
make uninstall  # move it to ~/.config/omniwm/shell/.backups/make-mullion-<date>
```

`make install` does not select the style. Choose it in **Settings > Styles & Widgets**, or run `omniwmctl shell profile mullion`.

## Versions

`version` in `styles/mullion/style.luau` follows [semantic versioning](https://semver.org); raising it offers gallery users an update. Pushing to `main` does not need a new version: changes collect there and go out together, only once they are worth an update:

- **Minor** (0.2.0): a batch of new features or visible changes.
- **Patch** (0.1.1): only a fix that cannot wait for the next batch.
- **Major** (1.0.0): once settings or widget names change in a way that breaks an existing setup.

Tag each release `v<version>` on the commit that raises it.

## Licence

GPL-2.0-only. See [LICENSE](LICENSE).
