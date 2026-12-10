# mullion-helper

An optional companion binary for the [Mullion](../styles/mullion/README.md) OmniWM style. Mullion's helper script (`styles/mullion/widgets/helper/provider.zsh`) runs it when it is installed; without it, the features below stay off and the rest of Mullion works as usual.

```sh
brew install olujicz/tap/mullion-helper
```

Apple Silicon, macOS 15 or later.

## Commands

| Command | What it does |
| --- | --- |
| `mullion-helper capabilities` | Prints one JSON line for the handshake (below) |
| `mullion-helper watch-hyper <omniwmctl> [modifiers]` | Publishes `mullion.hyper` while Hyper is held 80 ms, until its parent exits |
| `mullion-helper idevices --route usb\|network [--deadline <s>]` | One JSON line per iPhone, iPad and paired Apple Watch on the route |
| `mullion-helper --version` | Prints the version |

`watch-hyper` runs omniwmctl with `posix_spawn`, which does not search `PATH`: give it the absolute path of the executable. It checks the path when it starts and exits 64, with a message on stderr, when it is not one.

`idevices` loads libimobiledevice and libplist at run time from `/opt/homebrew/lib`, then `/usr/local/lib`, and exits 69 when it cannot. The signed binary turns library validation off (so it can load Homebrew's copies) and may hold Input Monitoring for `watch-hyper`, so it loads a library only when the file it resolves to is owned by root or by you and is not writable by group or others; otherwise it exits 69 with a message on stderr.

Exit codes: 0 ok, 64 usage, 69 a library is missing or not trusted. Extra arguments are a usage error.

## The capabilities handshake

```json
{"protocol":1,"version":"0.1.0","features":["watch-hyper","idevices"]}
```

The provider asks each binary once (by its resolved path, which `brew upgrade` changes) and uses only the features listed, and only when `protocol` is the one it speaks (`MH_PROTOCOL` in `provider.zsh`).

- Raise `protocol` only when an existing command's arguments or output change incompatibly. Then raise `MH_PROTOCOL` in the same change.
- A new command adds a feature name and keeps the protocol.

## Develop

```sh
swift build
swift test          # the core logic in Sources/MullionHelperCore
```

`make check test` at the repository root builds it with warnings as errors and runs its tests.

`Sources/MullionHelperCore` holds the logic, free of system frameworks and tested. `Sources/mullion-helper` holds each command's glue: event taps, `posix_spawn`, `dlopen`.

## Adding a command

1. Put its logic in `Sources/MullionHelperCore`, with tests in `Tests/MullionHelperCoreTests`.
2. Put its glue in a new file in `Sources/mullion-helper`, and a `case` in `main.swift` (plus a usage line).
3. Append its feature name to `Capabilities.features`.
4. In `provider.zsh`, run it only when its feature is listed: `[[ -n ${mh_features[<name>]:-} ]]`.
5. Document it here and in `docs/optional-dependencies.md`.

## Release

1. Raise `Capabilities.version` (semantic versioning, separate from the style's version).
2. Tag `helper-v<version>` on that commit and push the tag. `.github/workflows/helper-release.yml` builds, signs, notarizes and attaches `mullion-helper-<version>-arm64.tar.gz` and its `.sha256` to a GitHub release.
3. Update `url` and `sha256` in `Formula/mullion-helper.rb` in [olujicz/homebrew-tap](https://github.com/olujicz/homebrew-tap).

## Licence

GPL-2.0-only, like Mullion (see [LICENSE](../LICENSE)). libimobiledevice and libplist (LGPL-2.1-or-later) are neither included nor linked: `idevices` loads the copies you installed, at run time.
