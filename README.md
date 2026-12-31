# Mullion for OmniWM

Mullion is a style for [OmniWM](https://github.com/OmniNull/OmniWM). It puts a slim, vertical bar of Liquid Glass along the edge of your screen, in native macOS colours. It's made for a side bar, and also works [across the top or bottom](docs/options.md#bar-at-the-top-or-bottom).

![Control Center and System Stats in Dark Mode, and the calendar in Light Mode, open beside the bar](styles/mullion/previews/panels.png)

![The bar docked and in auto-hide, in Dark and Light Mode](styles/mullion/previews/appearances.png)

Docked or in auto-hide, in Dark and Light Mode.

The bar shows your workspaces, Wi-Fi, Bluetooth, batteries, volume and a clock. When something is happening, such as music, a call or a meeting soon, it shows that too. See [what's on the bar](styles/mullion/README.md).

![A meeting card beside the bar, with Hide and Join](styles/mullion/previews/meeting-card.png)

![The bar across the top, over the menu bar, with the Sound panel open](styles/mullion/previews/menu-bar.png)

## Install

You need **OmniWM 0.9.7** or later, on an Apple Silicon Mac with macOS 27 or later.

1. In OmniWM, open **Community**. It's in the status menu and the command palette.
2. Search for **Mullion**. If it isn't there, choose **… > Add from GitHub…**, paste `https://github.com/olujicz/omniwm-mullion` and click **Show Them** (**Load** in OmniWM 0.9.7).
3. Open Mullion's block, click **Add Mullion…** and check what it can do. Once it's added, click **Use Mullion**. In OmniWM 0.9.7, click **Install**, then **Use Style**.
4. When OmniWM asks about **Mullion helper**, click **Allow** (Return means **Deny**). If you missed it, approve it under **Settings > Permissions > Programs that come with widgets** (**Settings > Network & Permissions > Programs** in OmniWM 0.9.7).
5. For the calendar, click the clock and choose **Allow Calendar access**. For **Join** and the meeting card, also turn on OmniWM in macOS **System Settings > Privacy & Security > Full Disk Access**, or install [mullion-helper](docs/optional-dependencies.md#call-links-without-full-disk-access-mullion-helper).

The helper powers meeting links and device batteries. It also hides bar tiles your menu bar already shows. Without it the rest of the bar still works, and an orb on the bar takes you to the approval.

## Extras

Mullion needs nothing but OmniWM. A few extras need a device and one more tool:

- AirPods noise control
- iPhone, iPad, Apple Watch and Logitech batteries
- brightness for monitors macOS can't dim
- shortcut hints while you hold Hyper (only the tool)

To see what's ready, open **Control Center** on the bar, then **Extras**. It gives you the command to copy for each missing tool. The steps are also in [Optional dependencies](docs/optional-dependencies.md).

## Update or remove

- **Update:** when a new version is out, **Installed** in **Community** shows an update for **Mullion**.
- **Remove:** open **Installed** in **Community** and click **Remove** beside Mullion. If it was your style, OmniWM goes back to its default. **Undo** brings it back. Recipes and tools you installed for Mullion stay until you remove them too.

## Help and docs

All of it is also on the [Mullion site](https://olujicz.github.io/omniwm-mullion/).

- Using Mullion: [what's on the bar](styles/mullion/README.md), [options](docs/options.md), [commands for shortcuts](docs/shortcuts.md), [bar size per display](docs/bar-size.md), [set up with an AI agent](docs/ai-setup.md)
- Features: [batteries](docs/batteries.md), [AirPods noise control](docs/noise-control.md), [music behind a video or call](docs/players.md), [Dimmerly](docs/dimmerly.md)
- When something's wrong: [known issues](docs/known-issues.md), [OmniWM bugs to report](docs/upstream-bugs.md), [report a bug in Mullion](https://github.com/olujicz/omniwm-mullion/issues/new/choose), [report a security problem](SECURITY.md)
- Project: [changelog](CHANGELOG.md), [credits](docs/credits.md), [developing Mullion](CONTRIBUTING.md)

## Licence

GPL-2.0-only. See [LICENSE](LICENSE).
