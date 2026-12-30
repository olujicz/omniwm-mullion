# Optional dependencies

Mullion needs only OmniWM. The extras below are optional, and most take one command in Terminal:

| You want | Run in Terminal |
| --- | --- |
| [AirPods noise control](#airpods-noise-control-pods-control) | `brew trust --formula raulgg/tap/pods-control; brew install raulgg/tap/pods-control` |
| [iPhone, iPad and Apple Watch batteries](#iphone-ipad-and-apple-watch-batteries-mullion-helper) | `brew trust --formula olujicz/tap/mullion-helper; brew install olujicz/tap/mullion-helper` |
| [Shortcut hints while holding Hyper](#shortcut-hints-mullion-helper) | The same `mullion-helper` |
| [Call links without Full Disk Access](#call-links-without-full-disk-access-mullion-helper) | The same `mullion-helper`, 0.2.0 or later |
| [Logitech batteries](#logitech-batteries-openlogi) | `brew install --cask openlogi` |
| [Brightness of monitors macOS can't dim](#external-monitor-brightness-dimmerly) | No command: [download Dimmerly](https://github.com/olujicz/Dimmerly/releases/latest) 1.6.0 or later |
| [Pause music behind a video or call](players.md) | No command: [install the recipe **Mullion Players**](players.md#install) |

Before version 7, Homebrew doesn't know `brew trust`. You see an error for it, and the install still runs.

## See what is ready

1. Approve **Mullion helper** under **Settings > Permissions > Programs that come with widgets** (**Settings > Network & Permissions > Programs** in OmniWM 0.9.7). Until you do, an orb on the bar leads there.
2. Open Control Center on the bar and click **Extras**. You can also open it with `omniwmctl shell trigger mullion-controls extras`.

**Extras** marks each tool as Ready, Not installed or Needs attention, and says what to do next. Click **Copy**, then paste the command in Terminal. Mullion never installs anything itself. After you install a tool, the list updates within a minute, without a restart.

## AirPods noise control (pods-control)

While AirPods are the sound output, click their row in the sound panel to pick a mode. That needs the recipe **Mullion AirPods**; see [AirPods noise control](noise-control.md). Without the recipe, an orb in the middle of the bar switches the mode instead. To turn noise control off, turn off the helper's option **Show AirPods noise control** (`noiseControl`).

## iPhone, iPad and Apple Watch batteries (mullion-helper)

1. Connect the iPhone or iPad by USB once, unlock it and tap **Trust**.
2. To read its battery without the cable, select it in Finder and turn on **Show this iPhone when on Wi-Fi**.
3. When macOS asks to let **Mullion helper** find devices on your local network, choose **Allow**. To change it later: **System Settings > Privacy & Security > Local Network**.

Mullion reads the battery every minute over USB. Over Wi-Fi it reads every three minutes, because each read wakes the device. An Apple Watch shows while its iPhone is reachable, with the level it last reported to the iPhone.

Homebrew installs [libimobiledevice](https://libimobiledevice.org) along with mullion-helper. If **Extras** says it can't be loaded, run `brew install libimobiledevice`.

## Shortcut hints (mullion-helper)

While you hold Hyper, workspace and scratchpad symbols turn into their shortcut keys (see [Workspace labels](options.md#workspace-labels)). This works when OmniWM's Hyper trigger is Caps Lock or F18, or when you hold all of Hyper's modifiers. With any other trigger key or mouse button, holding it shows no hints. Allow **OmniWM** under **System Settings > Privacy & Security > Input Monitoring**. Hints also work without it, but the helper then checks the keyboard every 25 ms. To turn hints off, use the helper's option **Show shortcut hints on Hyper hold** (`shortcutHints`).

## Call links without Full Disk Access (mullion-helper)

Mullion reads meetings' call links from Calendar's database, which needs **Full Disk Access** for OmniWM. Without that access, mullion-helper 0.2.0 or later reads them through the **Calendars** access OmniWM already has for the calendar panel.

Calendar keeps some conference links in a field only the database has. If a call has no **Join** button and its link isn't in the event's URL, location or notes, turn on Full Disk Access.

## Logitech batteries (OpenLogi)

Open OpenLogi once and grant **Accessibility** and **Input Monitoring** when macOS asks. Keep it running; it can start at login.

OpenLogi replaces Logi Options+. Quit and remove Logi Options+, because both control the same devices.

Some Logitech devices report their battery over Bluetooth, and those show without OpenLogi. Most don't, including the MX Master mice.

## External monitor brightness (Dimmerly)

macOS can set the brightness of only the built-in display and Apple displays. With Dimmerly, other monitors get a slider in Control Center too:

1. Install the direct download of [Dimmerly](https://github.com/olujicz/Dimmerly), 1.6.0 or later. Earlier versions and the App Store edition have no Local Control.
2. In Dimmerly, turn on **Settings > General > Allow approved apps to control display brightness**.
3. Open Control Center, click **Display**, then **Connect Dimmerly…**. You see it only with a monitor macOS can't dim.
4. The first time, OmniWM asks to let Control Center connect to `127.0.0.1`, which is this Mac itself. Allow it and click **Connect Dimmerly…** again.
5. Dimmerly asks about an app called Mullion. Choose **Allow** within two minutes. The first click on its window only brings it forward, so you may need to click twice.

[How Mullion uses Dimmerly](dimmerly.md) says what Mullion sends, where its key is kept and how to end its access.

## What the approval covers

You approve the exact contents of the helper's script, `provider.zsh`. The script lists the SHA-256 (a fingerprint) of every other file it loads, so OmniWM asks again only when an update changes one of them.

The helper reads what the menu bar shows (see [Mullion helper](options.md#mullion-helper-mullion-helper)), meetings' call links from macOS Calendar, and the batteries above. It also runs AirPods noise control and watches the Hyper key.

The approval doesn't cover the tools, which run because you installed them. Mullion uses `mullion-helper` only when it is signed with Mullion's Developer ID. A copy built or changed elsewhere is refused, and the bar says to run `brew reinstall olujicz/tap/mullion-helper`. The formula installs two programs:

- `mullion-helper` watches the Hyper key and can read call links from Calendar. macOS counts it as part of OmniWM, so you allow Input Monitoring and Calendars for OmniWM. It loads no outside library.
- `mullion-helper-idevices` reads the batteries. It runs without OmniWM's permissions. Before it loads libimobiledevice, it checks every library that one brings in.

---

Meeting alerts need no extra tool. They are off by default: turn on **Open the meeting card before calls** in the Live Activities options, and the card opens on the bar a minute before a call. When OmniWM can't show the card, you get a macOS notification instead. Clicking it joins the call only if you have [terminal-notifier](https://github.com/julienXX/terminal-notifier) (`brew install terminal-notifier`). If no notification shows, allow notifications for Script Editor or terminal-notifier in **System Settings > Notifications**.
