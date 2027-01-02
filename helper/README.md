# mullion-helper

An optional companion binary for the [Mullion](../styles/mullion/README.md) OmniWM style. Mullion's helper script (`styles/mullion/widgets/mullion-helper/provider.zsh`) runs it when it is installed; without it, the features below stay off and the rest of Mullion works as usual.

```sh
brew trust --formula olujicz/tap/mullion-helper   # Homebrew 7 and later
brew install olujicz/tap/mullion-helper
```

Apple Silicon, macOS 15 or later.

## Commands

| Command | What it does |
| --- | --- |
| `mullion-helper capabilities` | Prints one JSON line for the handshake (below) |
| `mullion-helper watch-hyper <omniwmctl> [modifiers]` | Publishes `mullion.hyper` while Hyper is held 80 ms, until its parent exits or a signal stops it (on SIGTERM it leaves the last state to its stopper); a failed publish of the latest state is retried after 0.25, 0.5 and 1 s |
| `mullion-helper idevices --route usb\|network` | One JSON line per iPhone, iPad and paired Apple Watch on the route; a device that does not trust this Mac (no pair record) is never asked to pair: on USB it prints `{"untrusted":"<id>"}`, on Wi-Fi nothing |
| `mullion-helper meetings --from <unix-seconds> --to <unix-seconds> [--hide <calendar-id>]...` | One JSON array of the events that start in the window, read with EventKit: `[{start, finish, title, calendar, item, text}]`, where `text` is the URL, location and notes. All-day, cancelled and declined events are left out, and so are the calendars named with `--hide` |
| `mullion-helper --version` | Prints the version |

`watch-hyper` runs omniwmctl with `posix_spawn`, which does not search `PATH`: give it the absolute path of the executable. It checks the path when it starts and exits 64, with a message on stderr, when it is not one. omniwmctl also starts responsible for itself, with the same short environment and no open files: it only talks to OmniWM.

`idevices` loads libimobiledevice and libplist at run time from `/opt/homebrew/lib`, then `/usr/local/lib`, and exits 69 when it cannot. [Two executables](#two-executables) lists the checks it makes first.

`meetings` uses the Calendars access of the app that runs it (OmniWM) and never asks for it. Mullion runs it only when OmniWM has no Full Disk Access, since Calendar's database also holds conference links that EventKit doesn't give.

Exit codes: 0 ok, 64 usage, 69 a library is missing or not trusted, 72 `mullion-helper idevices` cannot find or start `mullion-helper-idevices` (reinstall), 77 `meetings` has no full Calendars access. Extra arguments are a usage error.

## Two executables

The package installs two binaries side by side in the same `bin`, each signed on its own (hardened runtime, its own identifier):

| Binary | Runs | Holds | Library validation |
| --- | --- | --- | --- |
| `mullion-helper` (`rs.in.olujic.mullion-helper`) | `capabilities`, `watch-hyper`, `meetings`, and `idevices` as a launcher | OmniWM's permissions, Input Monitoring and Calendars included when OmniWM has them | On: only the Calendars entitlement (`mullion-helper.entitlements`), loads only Apple's libraries |
| `mullion-helper-idevices` (`rs.in.olujic.mullion-helper-idevices`) | the `idevices` reading | Only its own Local Network access: it disclaims OmniWM's permissions | Off (`mullion-helper-idevices.entitlements`), to load Homebrew's libimobiledevice |

macOS checks privacy permissions against the responsible process: the app that started the program, here OmniWM, which runs Mullion's helper script. So `watch-hyper` uses OmniWM's Input Monitoring, and macOS lists OmniWM, not `mullion-helper`, under Input Monitoring.

There are two binaries because turning library validation off lets a process load libraries not signed by this Team ID. libimobiledevice pulls in libplist, libusbmuxd, libimobiledevice-glue and OpenSSL from Homebrew. If a process with OmniWM's permissions loaded them, anyone able to replace one of them could read every keystroke. So the process that has the permissions loads none of them, and the one that loads them has none.

- `mullion-helper idevices …` resolves its own executable, through Homebrew's symlink into the Cellar. It then replaces itself with `mullion-helper-idevices` from that folder, passing the arguments after `idevices` (`posix_spawn` with `POSIX_SPAWN_SETEXEC`, so the pid stays the same). As it does so, it disclaims responsibility (`responsibility_spawnattrs_setdisclaim`). So `mullion-helper-idevices` is responsible for itself and holds none of OmniWM's permissions. Where macOS lacks that call, `mullion-helper` does not start `mullion-helper-idevices` at all. `mullion-helper idevices` checks the arguments itself first, so a usage error exits 64 with or without the sibling. Without the sibling it exits 72 with a message on stderr. It passes on only stdin, stdout and stderr, and a short environment: `PATH` of the system folders, `HOME`, `TMPDIR`, `USER`, `LOGNAME`, `LANG`, `LC_*` and `OMNIWM_SOCKET`. So no file opened with OmniWM's permissions, and no variable such as `USBMUXD_SOCKET_ADDRESS`, reaches it.
- Reading over Wi-Fi is a local network connection, and macOS asks for Local Network access for the responsible process. Since that is `mullion-helper-idevices` itself, it embeds an Info.plist (`mullion-helper-idevices.Info.plist`, linked into `__TEXT,__info_plist` by `Package.swift`) with `NSLocalNetworkUsageDescription`. macOS shows no alert for a process that exits right after the connection is refused (FB16131937, [TN3179](https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy)). So when a device on Wi-Fi cannot be reached, it waits out its 8-second deadline. macOS keys the choice to the code signature, so it lasts across upgrades signed by the same Team ID.
- Before `dlopen`, `mullion-helper-idevices` resolves libplist and libimobiledevice and checks each file and every folder above it, up to `/`. dyld loads a library by the name it was given, often through Homebrew's links in `opt` and `lib`. So it follows that name one link at a time, and checks every folder that holds a link or that the walk passes through on the way, and every folder above those, the same way. It then reads their load commands and checks every library they load, at any depth, outside `/usr/lib` and `/System` (but not `/System/Volumes`, which holds the writable Data volume). A dependency named with `@rpath` or `@executable_path` cannot be found before loading, so it is refused. After `dlopen`, it checks every image loaded by then the same way once more. A library loaded later is not checked: OpenSSL can load provider or engine modules on demand, as its config file says. So, before loading anything, `mullion-helper-idevices` clears every `OPENSSL_*` variable (`OPENSSL_CONF`, `OPENSSL_MODULES`, `OPENSSL_ENGINES`…) that could point OpenSSL at another config or module. It then sets `OPENSSL_CONF` to `/dev/null`, so OpenSSL does not read the default `openssl.cnf` under the Homebrew prefix either, which could load a module. A file must be a regular file owned by root or by you, writable by neither group nor others. A folder must be owned by root or by you and not writable by others. Its group may write to it only when that group is wheel or admin, whose members can already become root. Homebrew leaves its `Cellar` and `lib` writable by admin. Neither may have an access control list (ACL) entry that lets anyone else write, delete, or change its attributes, permissions or owner. For a folder, wheel and admin may hold one too. If any check fails, it exits 69 with the reason on stderr. The checks are `LibraryPaths` and `MachODependencies` in `Sources/MullionHelperCore`.
- `mullion-helper-idevices --version` prints the version; it otherwise takes the same flags as `idevices`.

## The capabilities handshake

```json
{"protocol":1,"version":"0.2.0","features":["watch-hyper","idevices","meetings"]}
```

The provider asks each binary once, by its resolved path, which `brew upgrade` changes. It uses only the features listed, and only when `protocol` is the one it speaks (`MH_PROTOCOL` in `devices.zsh`).

- Raise `protocol` only when an existing command's arguments or output change incompatibly. Then raise `MH_PROTOCOL` in the same change.
- A new command adds a feature name and keeps the protocol.

## Develop

Needs Swift 6.2 (Xcode 26 or later). The package turns on Swift 7's upcoming features and, for the code that ships, strict memory safety.

```sh
swift build
swift test          # the core logic in Sources/MullionHelperCore
```

At the repository root, `just ci` builds it with warnings as errors, checks its format with the toolchain's swift-format (`.swift-format`) and lints it with SwiftLint (`.swiftlint.yml`, `just check swift`), then runs its tests. `just format` formats it in place.

`Sources/MullionHelperCore` holds the logic, free of system frameworks and tested. `Sources/mullion-helper` holds the glue for `capabilities`, `watch-hyper` (event taps, `posix_spawn`), `meetings` (EventKit) and the `idevices` launcher. `Sources/mullion-helper-idevices` holds the `dlopen` glue for libimobiledevice. Nothing that loads a third-party library belongs in `mullion-helper`.

To try `idevices` from a build, run `.build/debug/mullion-helper idevices --route usb`: it finds `mullion-helper-idevices` next to it. A checkout under a folder that others (or a group other than admin) can write is refused, like a library there would be.

## Adding a command

1. Put its logic in `Sources/MullionHelperCore`, with tests in `Tests/MullionHelperCoreTests`.
2. Put its glue in a new file in `Sources/mullion-helper`, and a `case` in `main.swift` (plus a usage line). A command that loads a third-party library gets its own executable instead, as `idevices` does.
3. Append its feature name to `Capabilities.features`.
4. In the helper script (`devices.zsh` or a file of its own, then `just pin`), run it only when its feature is listed: `[[ -n ${mh_features[<name>]:-} ]]`.
5. Document it here and in `docs/optional-dependencies.md`.

## Release

1. Raise `Capabilities.version` (semantic versioning, separate from the style's version).
2. Tag `helper-v<version>` on that commit and push the tag. `.github/workflows/helper-release.yml` waits for approval in the `release` environment, then builds both binaries. It signs each with its own identifier and entitlements and notarizes them. A separate job with no secrets installs libimobiledevice and checks that the packaged binaries load it. Only then does it attach `mullion-helper-<version>-arm64.tar.gz` (both binaries, LICENSE, README) and its `.sha256` to a GitHub release. A published archive never changes, since the tap pins its SHA-256 and the repository's releases are immutable: a re-run that builds different bytes fails, so raise the version and tag again instead.
3. In `Formula/mullion-helper.rb` in [olujicz/homebrew-tap](https://github.com/olujicz/homebrew-tap), update `url`, `version` and `sha256`. Set `version` by hand: Homebrew would read `64` from `arm64` in the file name.

## Licence

GPL-2.0-only, like Mullion (see [LICENSE](../LICENSE)). libimobiledevice and libplist (LGPL-2.1-or-later) are neither included nor linked: `idevices` loads the copies you installed, at run time.
