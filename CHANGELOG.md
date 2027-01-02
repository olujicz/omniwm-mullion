# Changelog

## 0.14.0 (2027-01-02)

Needs OmniWM 0.9.8 or later, and with it macOS 27: OmniWM 0.9.7 is the last release for macOS 26.

### After updating

- Approve **Mullion helper** again: its provider changed.
- A tile you had set to **hide** in **Mullion helper**'s options comes back. To hide it again, remove it from the bar.
- Mullion's own widgets have new names that no other widget uses, so they no longer keep you from installing one called `power` or `tray` from Community: `live` is now `mullion-live`, `controls` is `mullion-controls`, `tray` is `mullion-tray`, `columns` is `mullion-columns`, `power` is `mullion-power`, `helper` is `mullion-helper` and `mic` is `mullion-privacy`. The names in **Edit Bar** stay. Change them in your shortcuts: `omniwmctl shell trigger controls volume` is now `omniwmctl shell trigger mullion-controls volume`, and `shell trigger live …` is now `shell trigger mullion-live …`. If you changed a widget's options or the bar's order, your `shell.luau` has the old names too, and they no longer apply. This renames them after you update, and keeps the old file as `shell.luau.bak`. It goes through every profile in the file, so check the ones for other styles. Run it once: a second run replaces that copy with the renamed file:

  ```sh
  perl -0777 -i.bak -pe '
    BEGIN { %n = map { $_ => "mullion-$_" } qw(live controls tray columns power helper); $n{mic} = "mullion-privacy"; $k = join "|", keys %n }
    s/(?<!= )"($k)(\@[^"]*)?"/"$n{$1}$2"/g;
    s/(?<![\w."-])($k)(\s*=\s*\{)/["$n{$1}"]$2/g;
  ' ~/.config/omniwm/shell/shell.luau
  ```

### Added

- The microphone and camera pill also shows screen recording and system audio recording (purple) and location (blue). The tooltips name the apps behind each one, and a use shorter than two seconds still shows briefly. macOS tells OmniWM about recording, location and most app names only in an administrator's account.
- The hidden menu bar items tile can stay on the bar with nothing hidden: **Show even when nothing is hidden**, off by default.
- System Stats has a button at the top that opens **Activity Monitor**. The uptime moved next to the chip's name.
- Mullion has its own picture in OmniWM's redesigned Community window, with the bar in Dark and Light Mode.

### Changed

- The OmniWM, hidden menu bar items and power tiles have **Hide while the menu bar shows it**, on by default, in place of the show or hide choices that **Mullion helper** had for each tile.
- The Live Activity shows the Secure Input lock also while the OmniWM tile shows it. To have it once, turn off **Show Secure Input**.
- Long names in the panels (events, reminders, places, the Mac's name, Control Center's tiles) use all the room beside them before they end in an ellipsis. A panel title's status is never cut short.
- The bar's window level is **Popup** again, OmniWM's own default, so the macOS menu bar no longer covers the bar's top edge while it shows. Tooltips inside panels still show in front of them, as OmniWM has fixed that. A level you set yourself stays.
- The **Microphone and Privacy** widget is now called **Privacy Indicators**, and takes the room of one tile: the microphone, with a colored dot for the camera, recording and location. Hover to see them all with their apps. For a tile each, turn on **Show each indicator separately**.
- The messages about approving the Mullion helper, adding it to the bar and allowing Dimmerly name the pages of OmniWM's redesigned Settings.
- In **Edit Bar**, Mullion's widgets have proper names, such as **Live Activities** and **Wi-Fi, Battery & Sound**, instead of their folders' (**Live**, **Controls**).
- The Live Activity's options have shorter names. Your settings stay as they are.
- The prompts for app volumes and calendar events read as OmniWM's own, such as **Set Up Calendar Events…**.
- The brightness sliders change the display while you drag, like the volume. They used to wait until you let go.

### Fixed

- The Sound panel asks for System Audio Recording also before you have answered, instead of listing apps whose volume it cannot change yet.
- The preview of Mullion in **Edit Bar > Styles** no longer shows the orange orb that asks you to approve the Mullion helper.
- The hidden menu bar items tile shows beside a visible menu bar when OmniWM's own menu bar icon is off. It used to step aside, though nothing in the menu bar opened those items.
- The **More** chevron no longer stays lit when you click it and quickly move to another tile.
- When Dimmerly can't change a monitor's brightness, Control Center says so and why. The slider used to jump back without a word.
- **Connect Dimmerly…** comes back after Dimmerly stops accepting Mullion's key, also when OmniWM can't delete that key.
- **Calendars without meeting alerts** finds a calendar whatever the case of its letters, also for letters such as Ü or Д.
- The Mullion helper keeps its readings and meeting alerts on time while you change noise control many times in a row.
- Connecting Dimmerly survives a dropped connection: Control Center keeps asking until the request runs out instead of giving it up.
- The calendar panel keeps the same height in every month, so the previous, today and next buttons stay in place while you switch months.

## 0.13.1 (2026-12-28)

Needs OmniWM 0.9.7 or later.

### Fixed

- OmniWM builds after 0.9.7 no longer show a yellow warning triangle on the bar because of the workspaces, the clock or Now Playing: Mullion set properties there that OmniWM ignores. Nothing else looks different.

## 0.13.0 (2026-12-28)

Needs OmniWM 0.9.7 or later. Approve **Mullion helper** again after updating: its provider changed.

### Added

- [Set up with an AI agent](docs/ai-setup.md): a prompt to paste into an AI agent, and the instructions it needs to configure Mullion.
- **Join** and the meeting card work without Full Disk Access when [mullion-helper](docs/optional-dependencies.md#call-links-without-full-disk-access-mullion-helper) 0.2.0 or later is installed: it reads call links through OmniWM's Calendars access. With Full Disk Access nothing changes.

### Changed

- The panels share one set of rows, buttons, sliders and cards, so badges, chevrons, header buttons, spacing and "Not Connected" notes have the same size and weight everywhere. The Now Playing and Weather titles match the other panels' titles, background players are list rows with the song first, reminder circles line up with the panel's text, and Sound, Calendar and Displays space their sections like the rest. Small text in Light Mode has more contrast.
- In Control Center's details, only the round Back button lights up under the pointer, not the whole title row. The title still goes back when clicked.
- The microphone slider and the brightness sliders in Displays show their percentage only while you drag them, as the volume slider does.
- The Night Shift row in the Displays panel has the same tooltip as Control Center's Night Shift button.
- Hidden Bar menus draw separators and keyboard shortcuts like the Power menu.
- The battery ring on a vertical bar is a little smaller, so it no longer outweighs the symbols beside it.
- On a vertical bar, the highlight of the Wi-Fi, Bluetooth, keyboard layout, battery and volume tiles is a circle, like the other buttons', not a flattened oval.

### Fixed

- When Calendar can't be read, meeting alerts from the last reading stop after 10 minutes, or as soon as you hide another calendar. They could go on for a cancelled or hidden meeting.
- In Dark Mode the empty part of a battery or meeting ring is easy to see; a nearly full ring looked chipped.
- The notification count on the bar and the rain chance in the weather panel are easier to read, most of all in Light Mode.
- Section labels and other small grey text, overdue reminder times, lyrics already sung and a paused app's name in Sound are easier to read, and so are the equalizer button while the music is paused and Shuffle and Repeat when they are off. Orange and green status text is darker in Light Mode.
- The Now Playing artwork, which opens the player, lifts a little under the pointer.
- On a horizontal bar, the keyboard layout's highlight is as wide as its neighbours'.
- The Secure Input tile no longer lights up under the pointer, as there is nothing to click.
- In Light Mode the exclamation mark on a critical CPU, memory, disk or temperature alert is visible; it was white on white. It also sits in the middle of its dot, in both appearances.
- Double-clicking the arrow beside Other Networks in the Wi-Fi panel no longer joins the network that lands under the pointer.
- The Wi-Fi list no longer cuts through its last row while a network joins or after joining failed.
- Two keyboard layouts of one language have different labels: Serbian is "СР" and Serbian (Latin) "SR", not both "SER".
- In Control Center, the chevron beside a title such as Sound steps right under the pointer, as it was meant to.
- The small equalizer in Now Playing settles low when the music pauses, and its bars follow the sound when audio capture is allowed. They stayed at full height before.
- The More chevron stops glowing when the pointer leaves it in one quick move after a click, and the other tiles light up again.

### mullion-helper 0.2.0

- `mullion-helper meetings` reads today's and upcoming events through OmniWM's Calendars access, so call links work without Full Disk Access.

## 0.12.0 (2026-12-25)

Needs OmniWM 0.9.7 or later.

### Changed

- The meeting card no longer opens by itself a minute before a call, and no notification replaces it. Click the countdown tile for the card, or turn on **Open the meeting card a minute before calls** in the Live Activity options.
- The CPU alert shows from 85 %, once the load has lasted about 15 seconds, and turns red at 95 %. It showed on any single reading of 70 %.
- The bar no longer asks for calendar access with a tile of its own; the calendar panel does.
- On a crowded bar, Control Center stays longer than the OmniWM, notifications and power tiles.
- The hidden menu bar items tile shows only when the Hidden Bar hides something.
- Demo mode leaves owners' names out of device names ("iPhone", not "Ana's iPhone").
- The Batteries docs and the site's gallery show the Batteries panel on a MacBook.
- The mouse wheel over the workspaces or the OmniWM logo switches workspace, as in OmniWM's own bar. Workspaces that don't all fit still scroll to browse them.

### Fixed

- Tooltips inside panels show in front of them: the style sets the bar's window level to Status Bar.
- The install steps say to click Allow for the helper and name Full Disk Access for Join and the meeting card. The docs describe the resting bar and the Bluetooth panel as they are.
- In Dark Mode the bar's text (clock, date, input source, percentages and counts) is drawn without font smoothing, so small letters and digits no longer run together.
- A meeting whose call has started shows people in blue, like the Join buttons, not a green camera that looked like a second camera in use.
- The Now Playing shortcut (`shell trigger live media`) switches an open meeting card or Extras to Now Playing instead of closing it.
- Scratchpad hints on Hyper hold show only for shortcuts that use Hyper.
- In Light Mode the paused-shortcuts chip and small red, orange and green text in Batteries, Wi-Fi, Reminders, System Stats and Extras are dark enough to read.
- In Light Mode the selected workspace's icon is a darker blue that stands out from its background.
- The network graph in System Stats leaves room for its peak speed, so the line no longer runs through the number.
- The Wi-Fi panel asks for "Location access", written like the other panels' prompts.
- Clicking the AirPods error tile sends the failed mode change again instead of only reading the current mode.
- Declined meetings and quiet calendars stay without alerts when Calendar's database was busy as the helper started.
- A calendar whose name starts or ends with a space can be made quiet, and noise control works for AirPods named that way.
- Middle-clicking the volume tile to mute leaves an open Wi-Fi, Bluetooth or Batteries panel as it is instead of switching it to Sound.
- The volume tooltip keeps your locale's percentage format while you scroll.
- Separators and rims are one pixel wide on every display, so they stay sharp on a 1x monitor at the default bar width.
- On a 1x monitor, the line between the time and the date in the clock is sharp instead of smeared over two pixels, and capsule rims are as quiet as on Retina.
- On a 1x monitor, app icons, unread dots, the input source keycap, the Wi-Fi and speaker glyphs and the progress rings sit on whole pixels, so their edges are sharp.
- The helper's readings also arrive in OmniWM Dev (`~/Applications/OmniWM Dev.app`): there it uses that build's `omniwmctl`.
- Meetings in a calendar hidden in OmniWM's settings (**Styles & Widgets**, **Calendars**) no longer open the meeting card.

### Removed

- `tools/autohide.sh`: it could edit the wrong table in `shell.luau`. Set the three settings yourself, as in [Auto-hide](docs/options.md#auto-hide).

## 0.11.0 (2026-12-21)

### Changed

- The meeting card's **Ignore** is now **Hide**: it hides the card and the countdown tile until the meeting ends. When two meetings are due together, the next card shows.
- Now Playing in Control Center sits in a card like Display and Sound.
- On a Mac with a battery, Control Center puts the battery on its own row under the four toggles.
- Percentages in power alerts and System Stats, and the load average, follow your locale (for example "45 %" in German).
- Times left on a battery under an hour read "45m", not "0h 45m".

### Fixed

- In Korean and Chinese, the bar clock draws the meridiem (오후, 下午) before the time, as the locale writes it.
- An empty Outputs or Input Source menu in Controls opens Sound instead of failing the widget.
- Scratchpad slots are sized like the bar's other icons again.
- An instrumental break in synced lyrics no longer lights up a line.
- Demo mode hides the Wi-Fi network name in the Controls popover and tooltip too.
- Join finds the call for a meeting with a very long title.
- Reminders show a plain message when they can't be read or updated, and a failed action no longer clears new ticks.
- System Stats puts Swap on its own line, and permission rows line up with the panel's text.

## 0.10.1 (2026-12-20)

### Changed

- The Bluetooth panel lists paired devices that aren't connected too, after the connected ones. Click a device to connect or disconnect it.
- [Options](docs/options.md) and [Known issues](docs/known-issues.md) recommend the bar's **Status Bar** window level: at **Popup**, OmniWM opens tooltips behind Mullion's panels.

## 0.10.0 (2026-12-20)

Needs OmniWM 0.9.6 or later.

### Added

- Right-click the **Column map** to choose when OmniWM centers the focused column: never, always or on overflow.

### Changed

- The Control Center capsule grows and shrinks smoothly when **More** opens or closes, instead of switching size at once.
- A Live Activity alert always opens System Stats beside the alert you clicked.

## 0.9.1 (2026-12-20)

### Fixed

- A Live Activity alert opens System Stats beside the alert you clicked on OmniWM builds after 0.9.5 (canary 20261220-0412 on). On 0.9.5 it opens where it did before.
- The divider in the System & Connectivity capsule moves with the tiles around it. On OmniWM canaries from 20261220-0412 it slid across them while the capsule grew or shrank.

### Changed

- The style's README is shorter. The shortcut commands have their own page, [Commands for shortcuts](docs/shortcuts.md), which lists every panel's command. Adding and arranging widgets moved to [Options](docs/options.md), and the files taken from OmniWM to [Credits](docs/credits.md).

## 0.9.0 (2026-12-19)

### Changed

- Control Center's **Dim Inactive Windows** shows a window icon instead of a sun, which looked like a brightness control.
- Development tasks run with **just** instead of make: `just` lists them by group, and `just install --approve` replaces `make install APPROVE=1`. A git-ignored `local.env` replaces `local.mk`, and development backups are named `dev-mullion-<date>`.

### Security

- The helper runs system tools only from the system's folders, so a program dropped in `~/.local/bin` or Homebrew can't run with OmniWM's Full Disk Access in their place.
- A stranger's invite can't push your real meetings off the bar with a huge title, or stall the calendar reading with crafted notes.
- The helper uses mullion-helper only when it is signed with Mullion's Developer ID, so a binary swapped into Homebrew's folder can't run with OmniWM's permissions. It says so, with the command to reinstall.
- Call links only count with a plain host, so `evil.com\.zoom.us` isn't taken for Zoom. A program answering on Dimmerly's port can't change the address Mullion sends brightness to, and a track name with a line break can't add a player to Live.

### Added

- **Keep Awake** in Control Center: a tile beside Dim Inactive Windows on desktop Macs, and a round button beside Battery on a MacBook. It shows Off, On, or "Until 22:30" for a timed run, and a click turns it on or off.
- **Demo mode** for screenshots: with `omniwmctl shell set mullion.demo '{}'`, panels show a made-up Wi-Fi name, Mac name, calendar and reminders. `just screenshots` turns it on, and the READMEs, site and Community gallery now open on Control Center, System Stats and the calendar.

### Fixed

- The calendar panel shows "Loading…" again before the calendar arrives, instead of not opening.
- Keep Awake's "Until …" time and the vertical bar clock follow the 12/24-hour setting, including locales that write "p.m.", "오후" or "晚上".
- A device name that isn't valid UTF-8 no longer breaks the Controls tooltip.
- A menu bar reading that times out no longer counts as "autohide off" for 5 minutes, and a busy OmniWM no longer turns the meetings panel into an error.
- A reading that finishes just before the next one starts is no longer lost, and one helper instance no longer removes another's AirPods device file.
- A slow `codesign` at login no longer marks mullion-helper as unsigned until OmniWM restarts. Extras says to reinstall mullion-helper when it isn't signed by Mullion or is incomplete, instead of "too old" or "install libimobiledevice".
- `just uninstall` stops when OmniWM can't switch to the default style, and `just install` stops before copying anything when the approval setting is unusable, so it never prunes the backup holding the approved helper.
- `just switch <branch>` puts Community's copy back when the install fails, and reports `unknown` for an empty `.mullion-source`.
- `just check` again leaves a widget's `style.luau` out of the 64-file count, as OmniWM does.

### Removed

- The hidden **batteries** widget: `omniwmctl shell trigger controls batteries` opens the Batteries panel.
- `mullion-helper idevices` no longer takes `--deadline`; it always waits up to 8 seconds.

### mullion-helper 0.1.7

- The Hyper hints no longer stay on screen when the watcher is stopped while Hyper is held.
- `mullion-helper` refuses bad `idevices` arguments before looking for `mullion-helper-idevices`, and exits 72 when that is missing, so the style can say to reinstall.

### mullion-helper 0.1.6

- Shortcut hints on Hyper hold work again while OmniWM swallows the Hyper key: the helper listens where key events enter macOS.
- `mullion-helper-idevices` starts with none of OmniWM's open files and only a short environment, so a variable such as `USBMUXD_SOCKET_ADDRESS` can't point it at a fake device, and it reads no OpenSSL config.
- omniwmctl, which the Hyper watcher runs on each press, no longer holds OmniWM's permissions.
- A device can't send a huge name, an odd id or call itself a watch: names are cut to 64 characters, ids must look like device ids, and kinds are iPhone, iPad, iPod or device.

## 0.8.0 (2026-12-18)

### Changed

- A **critical** CPU, temperature, disk or memory alert carries an exclamation badge on the vertical bar, and every alert's tooltip says high or critical, so severity never rests on colour alone.
- The site's lightbox has an **Open Original** link, and its arrows and the appearance switch are 44 pt on touch screens.
- **Control Center**'s tiles, sliders and footer buttons are rounded rectangles that nest inside the sheet's corners, and the Now Playing chevron lines up with Display's and Sound's.
- **Lyrics** already sung are easier to read, and only the current line wraps, so the list never cuts a line through its letters.
- The **meeting card**'s buttons are the kit's 24 pt, with a quieter Ignore.
- A battery device's **name** gets the room its percentage leaves, so long names no longer cut short.
- **Light Mode**: dividers and footer lines use the firmer light rule; already-sung lyrics, grey badge symbols and the network graph's scale are darker; "Ready" and an overdue reminder's date use darker green and red; Control Center's tiles have a firmer fill; and a muted speaker shows a white glyph on its red disc rather than red on red.
- **Light Mode** panels have a firmer backing and menus the macOS 27 light menu's, so they hold over dark or busy windows.
- **Light Mode** bar: capsules have a firmer backing over bright wallpaper; an amber alert (CPU, memory) is a soft wash with a dark amber symbol rather than white on solid orange; a paused song's ring keeps a visible track; the overflow chevron is darker; and unread dots drop their shadow.
- Bar hover: the columns map lifts the column under the pointer and the music orb lifts a little; app icons drop their hover plate, like the Dock; and the overflow chevron brightens and steps the way it points instead of filling the capsule's end.
- **Panel hover** is one step everywhere: a filled control (Control Center tiles, cards, round and pill buttons, chips, the meeting card's buttons) deepens by the same amount over its own fill, so clickable cards no longer hover almost invisibly in Light Mode, and accent buttons share one hover and press. Every clickable row's highlight (list, agenda, reminder, lyric and footer rows) now starts 3 pt into the panel's margin with its content on the text edge, rows share one corner radius, a muted speaker no longer fades to a pale wash when pressed, and Control Center's Back header and Dimmerly row hover like the rest. A held control shrinks by one of three amounts, for rows and cards, buttons, or small icons, and the Batteries panel's Mac row matches the other rows.
- The **Bluetooth** header shows only "Off", as Wi-Fi's does. The calendar's month and System Stats' Mac name are bold like other panel titles. The keyboard layout menu is as wide as its longest name. Extras rows keep their badge and button level with the title.
- **Panel corners and fills** follow one scale: cards (the calendar's current event, the Sound group, the Batteries health cells, the noise control list) share Control Center's 12 pt corners, and the Batteries health cells and noise control list get the firmer Light Mode card fill.

### Fixed

- Showing or hiding the tiles behind **More** no longer slides the rest of the capsule: only those tiles grow in or fade out. The open chevron loses its plate, and the tile that takes its place no longer lights up under a pointer still on the chevron.

## 0.7.0 (2026-12-18)

### Added

- A **More** chevron at the start of the System & Connectivity capsule (its top on a vertical bar). Each tile is set to show, more (behind the chevron) or hide; a click shows or hides the tiles behind it. They open beyond the chevron, which stays in place, and its tooltip names them.
- A tile behind More **comes out** while it needs attention: Wi-Fi off or not connected, or a low battery.

### Changed

- **Show / hide** replaces auto / always / never everywhere. On show, a tile steps aside while the macOS menu bar shows the same item: Wi-Fi and Bluetooth go behind More, the helper's tiles leave the bar. The clock and Control Center stay on show. Approve the Mullion helper again after updating.
- **Wi-Fi and Bluetooth** are set in the capsule's settings, no longer in the Mullion helper's.
- The capsule's symbols share one **ink**, the macOS 27 toolbar's, and the More chevron is at least 20 pt tall.
- While a Wi-Fi network **joins**, the other networks dim and Scan waits; a failed join's message is red.
- The Wi-Fi list is calmer: networks handed to Wi-Fi Settings say so in their **tooltip**, not on a line under every name; the header shows only "Off", not a switch-like "On"; Other Networks has space after Known Networks; and the scrolling list ends on a whole row.
- List rows in panels line up with the **section labels**, their highlight reaching into the margin.
- The capsule's **divider** is firmer, so Dark Mode no longer shows only its gap. The closed More chevron sits 2 pt lower on a vertical bar and has a firmer hover.
- The battery and device rings have **round ends**, drawn as one shape so a translucent ink never doubles at the ends.
- The capsule's **divider** shows again between the input tiles and battery and volume: the tile count included the list's own fields, so it was left out. It is a crisp 1 pt line.
- The More chevron uses a quieter ink, shows a faint plate while open, darkens on press, and stays centred as a lone orb.
- **Other Networks** folds away behind a chevron while a known network is at hand, as in macOS, and shows while there is none.
- Polish: a narrower, softer US keycap; the Bluetooth rune and dot centred as one; the low-volume speaker centred, its faint waves firmer; capsules a shade denser and popovers a shade lighter in Dark Mode.
- Wi-Fi drops the **Known Networks** heading when the only known network is the connected one, and says "No Other Networks" when it is all there is.
- Plugging in power flashes **"Power connected"**, and "Charging" only while the battery charges; a device with no level says "Connected".
- The More chevron keeps its **size** when it is the capsule's only tile and opens, and closes again once nothing is behind it.
- A **charging** device no longer comes out from behind More for its low battery.
- The CPU temperature alert's tooltip says **°C**.
- Live Activity alerts' tooltips say a click opens **System Stats**.
- The site's screenshot zoom hint shows on **touch** screens.

### Removed

- The Live Activity's **Wi-Fi alert** (`wifiAlert`): the capsule's Wi-Fi tile comes out instead.
- System Stats' **Show button on the bar** option (`button`): open the stats from Control Center, or from a Live Activity alert.

## 0.6.1 (2026-12-17)

### Added

- A **middle click** on the Now Playing orb, or on the orb of music playing behind a video or call, pauses or plays it without opening the panel.

### Changed

- **Community previews** are wide close-ups that fill the gallery's preview strip: the meeting card, the bar across the top over the menu bar, the bar's four looks, the Sound panel and the workspaces. The tall shots of the whole bar stay in the README.
- The docs say Mullion is made for a side bar and also works across the top or bottom, best 40 points high.

### Fixed

- The **keyboard layout** keycap on a side bar sits as far from the capsule's top as the volume tile does from its bottom, instead of hugging the top.

## 0.6.0 (2026-12-17)

### Changed

- The **power** tile sits last on the bar, under the clock.
- **Control Center** sits between the controls capsule and the clock, as in the macOS menu bar.
- A tile hidden because the macOS menu bar shows it takes no room, so it leaves no gap. Its keyboard shortcut opens the panel at the screen's top-right corner.
- Capsules and orbs over the wallpaper get a hairline rim, light in Dark Mode and dark in Light Mode, so their edges stay visible on any wallpaper. Light-mode dividers, captions, the weekday, minutes, idle Bluetooth and empty workspaces are a step firmer, and the floating-windows marker is larger.
- A paused **Now Playing** orb keeps its cover and darkens it under the pause glyph instead of fading it, and its progress ring stays visible.
- New previews show the bar in auto-hide and the meeting card.

## 0.5.0 (2026-12-17)

Approve **Mullion helper** again after updating: its provider changed.

### Changed

- **Meetings at the same time share one card.** It names the others, and
  **Ignore** goes on to the next one. Until now the others came as macOS
  notifications, even ignored ones or with the card turned off.
- The README is a short install guide. Development notes moved to
  [CONTRIBUTING.md](CONTRIBUTING.md).

### Fixed

- **Join** (`omniwmctl shell trigger live join`) no longer joins a meeting you
  ignored, and the card finds its meeting among three overlapping ones.
- Control Center's **Display** pill sets the main display, also when that is
  an external monitor and the built-in display is on.
- The active workspace stays in view when it grows on a bar too short for
  all workspaces.
- The AirPods orb comes back within seconds after a failed reading, not after
  five minutes, and its menu ticks a mode only once it was asked for.
- A pause by hand shows at once, also when the bar redraws in between.
- A slider goes back to the real level when the display or device refuses the
  new one.
- Shortcut hints no longer stay on when mullion-helper is removed while Hyper
  is held.
- The line above the clock's date is easier to see on a bar that auto-hides.
- `tools/autohide.sh` keeps a linked `shell.luau` a link, keeps its
  permissions, and handles `;` between settings.

### mullion-helper (next release)

- Shortcut hints keep working with Caps Lock as Hyper after OmniWM sets up its
  shortcuts again.

## 0.4.1 (2026-12-16)

### Changed

- **Auto-hide:** a bar shown over app windows is easier to read. Its capsules
  are nearly opaque with a soft shadow, and the active, inactive and empty
  workspaces stand out more. A bar that doesn't auto-hide looks the same.
- The [auto-hide options](docs/options.md#auto-hide) explain how to put a
  frosted strip behind the capsules instead.

### Development

- `tools/autohide.sh` switches auto-hide with the frosted strip on and off in
  `shell.luau`.
- The README lists the release steps for Community.

## 0.4.0 (2026-12-16)

After updating from 0.3.1, approve
**Mullion helper** again: its provider changed.

### Added

- **Meeting card:** a minute before a call, the Live Activity capsule opens a
  card like a macOS Calendar notification, with **Join** and **Ignore**. It
  replaces Signpost's alerts. Options turn off the card and the countdown
  tile separately.
- **Ignore** is on every meeting card, also one opened from the countdown
  tile. It hides that meeting: no tile and no alert for it any more.
- **Join** opens the call and pauses the music or video that is playing.
- Webex, `teams.cloud.microsoft` and Outlook Safe Links meetings get **Join**
  and the card too.
- **Music behind a video or call:** with the new recipe **Mullion Players**,
  Spotifast, Spotify or Music stays in reach when another app takes Now
  Playing ([details](docs/players.md)).
- **External monitor brightness** in Control Center, through
  [Dimmerly](docs/optional-dependencies.md#external-monitor-brightness-dimmerly)'s
  Local Control (needs a Dimmerly newer than 1.5.1). **Connect Dimmerly…** shows
  in Displays when macOS can't dim a monitor.
- **Extras** lists the optional tools, whether each is ready, and what to do
  when it isn't, with a button that copies the command. Open it from
  Control Center or with `shell trigger controls extras`.
- **System Stats** shows each CPU core, the load average, the memory
  breakdown, disk speeds, fans and power draw. It also opens from Control
  Center.
- Two live activities at once split the capsule in two, like the iPhone's
  Dynamic Island.
- Middle-click the volume tile to mute or unmute.
- A button in the calendar panel's header opens the Calendar app. It replaces
  the **Open Calendar…** row.
- Until Mullion helper is approved, or when it stops, an orb on the bar says
  what to approve and opens OmniWM Settings. **Remind me to approve Mullion
  helper** turns it off.
- The workspaces follow OmniWM's option **Hide icons on inactive workspaces**
  (needs an OmniWM canary from 2026-12-16 or later).
- Names cut short in the Wi-Fi, Bluetooth and Sound lists show in full in a
  tooltip.

### Changed

- Scrolling over the workspaces no longer switches workspace; it only browses
  them when they don't all fit.
- The join shortcut is now `shell trigger live join`. It opens only Meet,
  Zoom, Teams and Webex links.
- `quietCalendars` must be a list; the old comma-separated string is ignored.
- A click on the meeting tile opens its card instead of joining the call.
- A click on the Keep Awake tile turns it off, and the Wi-Fi alert opens the
  Wi-Fi panel.
- The active workspace in Dark Mode sits in neutral frosted glass with an
  accent symbol, as in Light Mode.
- Alert tiles in Light Mode use solid colours with white symbols, so they
  stay readable over bright wallpapers.
- The meeting ring shows the minutes left, and meeting colours match on
  vertical and horizontal bars.
- Bluetooth shows a slashed symbol when off, and paused artwork dims with a
  pause symbol.
- Now Playing shows Lyrics for other apps only when lyrics were found.
- Control Center's details keep their title and Back button in place while
  the list scrolls.
- Tooltips say the state and what a click or scroll does.
- pods-control is found within a minute of installing it, not ten.
- The bar redraws less and Mullion helper starts fewer processes.
- Notifications use OmniWM's own widget instead of a copy.

### Fixed

- The meeting tile, the calendar card and the join shortcut agree on the
  current meeting.
- Control Center's Bluetooth list shows AirPods' battery, and its battery
  turns red at 10% or less.
- A switched AirPods noise mode shows at once instead of snapping back.
- Two helper instances no longer drop each other's AirPods device.
- The AirPods recipe also finds pods-control in `~/.local/bin`.
- Hyper hints don't stay up after the helper stops or restarts.
- The helper's temporary files no longer pile up after it is killed.
- Dim Inactive Windows shows "Unknown" once the helper has died.
- A repeating reminder that is still overdue after you complete it shows its
  next date unticked.
- The agenda and Reminders tell today from tomorrow in every region's date
  format, also at the end of a month or year.
- The calendar dims Friday and Saturday where they are the weekend.
- A panel opened with a keyboard shortcut opens on the display with focus,
  and the shortcut of another panel switches to it instead of closing.
- The meeting notification follows your 12- or 24-hour clock.
- A very long calendar invite can't hold up Mullion helper.
- Mullion helper no longer reads your `~/.zshenv`, which could break it.
- The microphone tile stays hidden on a Mac without a microphone.
- Right-clicking the microphone opens Sound settings at Input.

### mullion-helper 0.1.5

- An iPhone or iPad on USB that doesn't trust this Mac is reported, so
  **Extras** can say to unlock it, reconnect the cable and tap Trust.

### mullion-helper 0.1.4

- Battery readings skip iPhones and iPads this Mac doesn't trust, instead of
  asking them to "Trust This Computer?" every minute.
- `mullion-helper-idevices` clears `OPENSSL_*` variables before loading
  libimobiledevice.

### Development

- `provider.zsh` is split into a file per reading, each pinned by its
  SHA-256; `make pin` updates those after an edit, and
  `make install APPROVE=1` shows the diff of every file that changed.
- `make install` runs only the style's checks, installs the recipes too,
  refuses to overwrite a copy installed from Community, and reports a failed
  profile reload.
- CI checks OmniWM 0.9.5 as well as the latest canary tested.

## 0.3.1 (2026-12-13)

Approve **Mullion helper** again after updating, under **Settings > Network
& Permissions > Programs**: its provider changed.

### Fixed

- Mullion's bar tiles no longer redraw every second: OmniWM counts reading
  the time as reading the clock, so each widget now declares how often its
  timed content needs redrawing (once a minute; Live Activity every 5 s).
- Join never opens the call of another event with the same title and start.
- A meeting in both a quiet and an audible calendar still alerts.
- Dim Inactive Windows shows "Unknown" without the helper, instead of
  guessing.
- Brightness sliders keep a dragged or released level to their own display,
  the Displays sliders no longer snap back on release, and scrolling changes
  the Overview's brightness only over the slider.
- Muting and unmuting the microphone quickly no longer drops the second
  press.
- Two devices with the same name (two iPhones, say) each get a battery
  entry.
- Hyper hints show when Hyper is already held as the helper starts.
- The helper's protocol error clears once a matching mullion-helper is
  found.
- `make install` fails when healing the profile fails.

### Release

- Helper releases never replace a published archive (the Homebrew tap pins
  its checksum), and the libimobiledevice load check runs in its own job,
  away from the signing and notary secrets.

## 0.3.0 (2026-12-13)

Needs OmniWM 0.9.5 or later. After every update, OmniWM asks you to approve
**Mullion helper** again under **Settings > Network & Permissions >
Programs**. Until you do, every menu bar tile shows, and the helper's
batteries, meetings and noise control stay idle.

### Changed

- Control Center is one page. Wi-Fi, Bluetooth, Sound, Now Playing and
  Displays open in place from their module, with a Back button.
- Rings show how much is left or done, with no numeral. Amber means "needs
  attention" only.
- Every action has a plain click. Text is 10 pt or more at every bar size.
- Menu bar apps (OmniWM 0.9.5) sit in Mullion's round tiles.
- The README is one page with a table of gestures; every option moved to
  `docs/options.md`.
- New Dark and Light previews.

### Removed (breaking)

Remove these keys from your `shell.luau`; OmniWM ignores them, so stale
ones do nothing.

- The `brightness` widget. Brightness is in Control Center's Displays.
- Control Center's Calendar, Weather and System tabs, and its initial-tab
  option.
- `controls`: `mainLayout` and `batteryPercent`. `mic`: `camera`.
- `live`: `cpuAlert`, `temperatureAlert`, `diskAlert` and `memoryAlert`,
  replaced by one `systemAlerts` switch.
- `alwaysShow` in `notifications`, `control-center`, `omniwm`, `tray` and
  `power`, and `alwaysShowBluetooth` in `controls`. Set the tile to
  **Always** in the helper's options instead.
- Numerals in rings and the volume HUD; the CPU, temperature, disk,
  meeting and weather rings; the headphones' ring on the volume tile; the
  play/pause badge on Now Playing.
- Gestures: middle-click to mute, right-click on Now Playing to play or
  pause, a click on the keycap to switch layouts (it opens the Input Source
  menu), right-click on Control Center's Dark Mode tile, and right-click on
  a workspace overflow cue.
