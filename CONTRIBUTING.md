# Developing Mullion

How to build, test and install Mullion from a checkout, and how releases reach OmniWM Community. To install Mullion as a user, see the [README](README.md).

## Layout

The style lives in `styles/mullion/`; `just install` installs that folder, and the OmniFlex recipes in `flex/` where Community would. The optional helper programs, `mullion-helper` and `mullion-helper-idevices`, live in `helper/` (Swift; see [helper/README.md](helper/README.md)) and are installed together with Homebrew.

`flex/mullion-airpods/` is an OmniFlex recipe with a Community entry of its own, **Mullion AirPods**. It puts AirPods noise control in the sound panel (see [docs/noise-control.md](docs/noise-control.md)). Raise its `version` in `package.luau` to publish a change.

`flex/mullion-players/` is the same kind of recipe, listed as **Mullion Players**. It keeps Spotifast, Spotify or Music in reach after a video or call app took Now Playing (see [docs/players.md](docs/players.md)).

## Tools and checks

The tools `just check` and `just test` use (just itself, luau, luau-lsp, stylua, selene, shellcheck, actionlint, swiftlint) are pinned in `mise.toml`, with checksums in `mise.lock`; `mise install` sets them up. `swift format` comes from Xcode, and without Xcode the Swift checks are skipped. The tasks in the `justfile` call the tools by name, so run them through mise, or activate mise in your shell first:

```sh
mise exec -- just ci
```

`just` on its own lists every command by group. `just help <command>` shows a command's options, for example `just help install`. The main ones:

```sh
just ci               # every check, then every test, as CI runs them
just check            # lint, type-check the style and OmniWM's widgets against the libs it replaces, build the helper
just check style      # one part: scripts, style, lua, swift, or community
just format           # format the Luau (StyLua) and the helper's Swift in place
just test             # unit tests: all of tests/ (zsh and Luau, needs luau) plus swift test for the helper
just test scripts     # one part: scripts (zsh and Luau), zsh, luau, or swift
just hooks            # once per clone: run just check before each push
just check community  # before a push: would OmniWM Community accept the last commit? Publishes nothing
just install          # check, back up the installed copy, then update ~/.config/omniwm/shell/mullion in place, and flex/ recipes in ~/.config/omniwm/flex
just render           # draw the installed widgets and panels to PNGs, to look them over
just uninstall        # switch to the default style if this one is in use, then move it to ~/.config/omniwm/shell/.backups/dev-mullion-<date>, and the recipes to ~/.config/omniwm/flex/.backups
```

`check` and `test` are groups: their parts follow after a space, and a group's own name runs every part. The group files live in `just/`.

`just hooks` installs `tools/pre-push.sh` as this clone's pre-push hook, worktrees included; run it again after that file changes. It runs `just check` before you push a branch, and all of `just ci` when the push changes the `version` of the style or a recipe. A failure stops the push. It runs the checked-out branch's own recipes, so a branch you push from elsewhere is left to CI. `git push --no-verify` skips the hook, which you want for someone else's branch you have not read.

`just check style` (`tools/check.sh`) type-checks the style laid over OmniWM's default style, the way OmniShell loads it, against OmniWM's `omniwm.d.luau`, and the Flex recipes in strict mode against `omniwm-config.d.luau`. It reads those from `~/.config/omniwm/shell` (`OMNIWM_SHELL` overrides it) and `omniwm-config.d.luau` beside that folder (`OMNIWM_CONFIG_DEFINITIONS`); without them it checks only the syntax. A check whose tool is missing is skipped with a warning.

`just check lua` checks the Luau format with [StyLua](https://github.com/JohnnyMorganz/StyLua) (`stylua.toml`; `just format` fixes it) and lints it with [selene](https://kampfkarren.github.io/selene/) (`selene.toml`, with OmniWM's globals in `omniwm.yml`). Both leave out `lib/audio.luau` and `lib/calendar.luau`, OmniWM's own files, so they stay easy to compare with upstream. To silence one selene finding, put `-- selene: allow(<lint>)` above the statement with the reason.

`just install` refuses a copy installed from OmniWM's gallery. It keeps the newest five development backups, plus the one that holds the approved helper.

How the tests work, the fake OmniShell they load widgets with, and the rules for new tests: [tests/README.md](tests/README.md).

## Checking the meeting card

To check the meeting card on screen without a real meeting, turn on **Open the meeting card before calls** in the Live Activities options. Then `tools/scenario.sh alert` publishes one starting in 2 minutes and opens the card; `tools/scenario.sh clear` takes it away. After a change to the card or the Live widget, check by hand:

- the card opens with music playing and with nothing playing
- Join opens the call and pauses the music; Hide closes the card and removes the meeting's tile, and shows the next card when two meetings are due together
- a click outside closes the card, and the panel then shows Now Playing
- a click on the meeting tile opens its card, with Hide, and Calendar for an event; a click on the media orb then shows Now Playing

## Pictures of the widgets

`just render` draws every widget on Mullion's bar, and its panel, to a PNG with `omniwmctl shell render`. Look through them after a change to a layout. It draws the installed style, so run `just install` first, and it needs an OmniWM newer than 0.9.7. It fails when a widget doesn't draw or OmniWM reports a mistake in it, such as a misspelled property.

The pictures use OmniWM's sample data, the current light or dark appearance and a clear background instead of glass. What has nothing to show with that data is listed at the end. The capsule with Wi-Fi, Bluetooth, batteries and volume opens several panels; only Sound is drawn. The PNGs go to `$TMPDIR/mullion-widgets`, or `just render --out <dir>`.

## Screenshots

`just screenshots` retakes the bar and panel shots from the installed style. For about a minute it takes over the screen, so it asks first (`just --yes screenshots` skips the question). It switches to an empty workspace with Calculator, and puts two Apple apps on another empty workspace to show how an inactive one looks. It hides desktop icons and desktop widgets, shows a made-up meeting, and turns on demo mode, so panels show a made-up Wi-Fi name, Mac name, calendar and reminders. Your other workspaces show their app icons. Then it puts everything back. Set `VIDEO` to a video you may publish (NASA footage is public domain) and it plays muted in Now Playing instead of your music. It takes wide 2:1 crops, because the Community gallery shows each preview in a strip 160 points high. It stops first if a window would show beside the bar, or if **Open the meeting card before calls** is off. The PNGs go to `$TMPDIR/mullion-screenshots`, or `just screenshots --out <dir>`. Look through each one before you commit it: the clock and the bar's tiles are real.

`previews/block-large.png` is Mullion's block in Community, put together by hand from `panels.png`. It must be a still PNG of exactly 760 × 500 pixels. Community takes the block's header colour from the top edge and may crop the sides, so keep the bar and panels in the middle.

## Documentation site

The site at <https://olujicz.github.io/omniwm-mullion/> is built from this repository by `site/` (Astro Starlight). `site/scripts/sync-docs.mjs` copies the pages it lists (the README's install steps, the style's README, the public `docs/*.md` and the changelog) into the site, so `docs/` stays the only copy. It also writes `llms.txt`, an index of those pages for AI tools. A new doc shows up once you add it to that list and to the sidebar in `site/astro.config.mjs`. The look, after Mullion's own glass, is `site/src/styles/macos.css`. Run it locally with `cd site && npm install && npm run dev`. `.github/workflows/pages.yml` builds and publishes it from `main` on a Linux runner; the other checks skip pushes that change only the site or Markdown.

## CI

CI runs the same checks against OmniWM's own sources at the commits listed under `matrix.omniwm` in `.github/workflows/check.yml`. That is 0.9.7, the oldest release Mullion supports. When you install and test a newer release or canary, add it as a second entry. Mullion needs 0.9.7 or later (`minOmniWM` in `styles/mullion/style.luau`): it uses shell API added in 0.9.7. `develop` needs canary 20261228-0414 or later: its panels fit their text with `wrap`, which 0.9.7 accepts in the checks but ignores on screen, so long names run over there. Raise `minOmniWM` before this reaches `main`, once a stable OmniWM has it; canaries report 0.9.7 too, so it can't be raised yet.

GitHub is short of macOS runners, so CI uses them only where it must:

- `check.yml` runs the lints, type checks and Luau tests on Linux, and the zsh tests on an Intel Mac, because the scripts they test use macOS's own tools.
- `helper.yml` builds and tests `mullion-helper` on an Apple Silicon Mac, only when `helper/` or its build setup changes.
- `rerun.yml` starts jobs again that were cancelled because no runner was free. It leaves a run with a real failure alone, and GitHub runs it from `main` only.

After changing a version in `mise.toml`, run `mise lock --platform macos-arm64,macos-x64,linux-x64`, because CI installs only what `mise.lock` lists.

## Helper approval after an install

OmniWM runs the helper's `provider.zsh` only while it approves the script's exact contents (by its SHA-256, under `shellPermissions` in `~/.config/omniwm/settings.luau`). When an install changes the script, the helper stops until you approve it again in **Settings**, and `just install` says so. To carry your approval forward instead, run:

```sh
just install --approve
```

It shows how `provider.zsh` and every file it loads differ from the approved copy, and asks before it writes the new SHA-256. The approved copy comes from the install backups; when none holds it, you see the whole script. It needs a terminal to ask; without one it only tells you, as a plain `just install` does.

For automated updates, such as a script or a scheduled job, say so explicitly:

```sh
mise exec -- just install --unattended
```

It approves without asking and prints the diff for the log. It refuses when no install backup holds the approved copy, so it never approves a script it cannot show the change for. Pruning keeps that backup for this reason.

To make that your default, put it in a `local.env` next to the `justfile` (git-ignored). `APPROVE` in your environment wins over the file, and a mode on the command line wins over both:

```sh
APPROVE=unattended
```

Both only carry forward an approval you already gave from this install folder. The first approval, a denied helper, and a style installed from OmniWM's gallery are left to OmniWM. Only use `unattended` on a checkout you trust, since whatever `provider.zsh` it installs then runs with OmniWM's permissions.

## Recipes from a checkout

`just install` puts each recipe in `flex/` into `~/.config/omniwm/flex/<name>/<version>/`, with an install receipt, and lists it in `flex/recipes.json`, on unless you turned it off. OmniWM runs it only once this Mac has reviewed that exact version. After a change, `just install` says so, and you choose **Review…** in **Community** on your copy, the entry named after the folder (`mullion-airpods` or `mullion-players`). Don't use the catalog's **Mullion AirPods** or **Mullion Players**: their **Replace…** would swap your copy for Community's. When nothing changed, `just install` writes nothing. It never touches a recipe installed from Community.

`just install` does not select the style. Choose it from the style's name at the top of **Settings > Bar** (**Settings > Styles & Widgets** in OmniWM 0.9.7), or run `omniwmctl shell profile mullion`.

## Branches

- **`main`** holds only what works with the latest stable OmniWM. Community publishes from it.
- **`develop`** holds work that needs an OmniWM canary: a new command, setting or shell API that no stable release has yet. Branch from `develop` for such work. Whenever `main` changes and is pushed, run `just sync-develop`, so `develop` stays `main` plus its canary commits. It rebases `develop` in its worktree, runs `just ci` and force-pushes. When it stops, for example at a conflict in the changelog, fix that and run it again.
- `just switch main`, `just switch develop` or `just switch community` installs that branch, or puts back the version from OmniWM's Community gallery; `just status` says which one is installed (`tools/switch.sh`).
- When OmniWM releases a stable version, fast-forward `main` to `develop` (`git merge --ff-only develop`), then raise `minOmniWM` in `styles/mullion/style.luau` and the oldest commit in CI's `matrix.omniwm` to that release.

GitHub refuses a force-push to `main` or its deletion, and moving or deleting a `v*` or `helper-v*` tag. Direct pushes to `main` are allowed.

## Versions and releases

`version` in `styles/mullion/style.luau` follows [semantic versioning](https://semver.org); raising it offers gallery users an update. Pushing to `main` does not need a new version: changes collect there and go out together, only once they are worth an update:

- **Minor** (0.3.0): a batch of new features or visible changes. Before 1.0.0 a minor may also remove settings or widgets; the changelog lists what went.
- **Patch** (0.3.1): only a fix that cannot wait for the next batch.
- **Major** (1.0.0 and later): from 1.0.0 on, any change that breaks an existing setup.

Raising `version` on `main` is the release. Community publishes whatever `main` holds under a version it hasn't listed yet. It ignores tags, doesn't wait for CI, and never changes a published version. So raise it last:

1. Collect changes on `main` under the old version.
2. Wait for CI to pass, and check the changes on screen.
3. In one last commit, raise `version` and add the dated notes to [CHANGELOG.md](CHANGELOG.md).
4. Run `just check community`. It runs Community's own checker on that commit and gives the reason for any rejection. Push only when it says `ok`.
5. Tag that commit `v<version>`.
6. Check that [Community's catalog](https://github.com/OmniNull/OmniWM-Community/tree/index) lists it; `skipped` in `index.json` gives the reason when it doesn't.

The recipes in `flex/` have versions of their own and publish the same way. `mullion-helper` is released separately, with a `helper-v<version>` tag.
