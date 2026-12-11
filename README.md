# OmniWM Mullion

An [OmniWM](https://github.com/OmniNull/OmniWM) shell style: a vertical Liquid Glass workspace bar in native macOS colours. See [styles/mullion](styles/mullion/README.md).

## Install

In OmniWM, open **Settings > Styles & Widgets > Get Styles > Add from GitHub…**, paste this repository's URL, install **Mullion** and choose **Use Style**.

## Optional dependencies

Mullion needs nothing besides OmniWM. A few extras light up when you have the devices and install the tool:

| You have | Install | You get |
| --- | --- | --- |
| AirPods | [pods-control](https://github.com/raulgg/pods-control) | Noise control on the bar while AirPods are the sound output |
| iPhone, iPad or Apple Watch | [mullion-helper](helper/README.md) and [libimobiledevice](https://libimobiledevice.org) | Their batteries in the Batteries panel |
| Logitech mouse or keyboard | [OpenLogi](https://github.com/AprilNEA/OpenLogi) | Their batteries in the Batteries panel |
| Meetings with a call link | [terminal-notifier](https://github.com/julienXX/terminal-notifier) | Click the meeting notification to join (only without [Signpost](https://github.com/olujicz/omniwm-signpost)) |
| Want shortcut hints while holding Hyper | [mullion-helper](helper/README.md) | Workspace and scratchpad shortcut keys on Hyper hold |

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

The style lives in `styles/mullion/`; only that folder is installed. The optional helper programs, `mullion-helper` and `mullion-helper-idevices`, live in `helper/` (Swift; see [helper/README.md](helper/README.md)) and are installed together with Homebrew.

`flex/mullion-airpods/` is an OmniFlex recipe, listed in Community on its own: it puts AirPods noise control in the sound panel (see [docs/noise-control.md](docs/noise-control.md)). Raise its `version` in `package.luau` to publish a change.

The tools `make check` and `make test` use (luau, luau-lsp, shellcheck, ruff, actionlint) are pinned in `mise.toml`, with checksums in `mise.lock`; `mise install` sets them up. The Makefile calls them by name, so run it through mise, or activate mise in your shell first:

```sh
mise exec -- make check test
```

```sh
make check      # type-check the style, OmniWM's widgets against the libs it replaces, and the Luau tests; strings, Swift helper build, lint
make test       # unit tests: all of tests/ (zsh and Luau, needs luau) plus swift test for the helper
make install    # check and test, back up the installed copy, then update ~/.config/omniwm/shell/mullion in place
make uninstall  # switch to the default style if this one is in use, then move it to ~/.config/omniwm/shell/.backups/make-mullion-<date>
```

CI runs the same checks against OmniWM's own sources at two commits, listed under `matrix.omniwm` in `.github/workflows/check.yml`. One is the release named by `minOmniWM` in `style.luau`, so move it when that goes up. The other is the newest canary tested, so move it when you install a newer canary.

`make install` does not select the style. Choose it in **Settings > Styles & Widgets**, or run `omniwmctl shell profile mullion`.

## Versions

`version` in `styles/mullion/style.luau` follows [semantic versioning](https://semver.org); raising it offers gallery users an update. Pushing to `main` does not need a new version: changes collect there and go out together, only once they are worth an update:

- **Minor** (0.2.0): a batch of new features or visible changes.
- **Patch** (0.1.1): only a fix that cannot wait for the next batch.
- **Major** (1.0.0): once settings or widget names change in a way that breaks an existing setup.

Tag each release `v<version>` on the commit that raises it.

## Licence

GPL-2.0-only. See [LICENSE](LICENSE).
