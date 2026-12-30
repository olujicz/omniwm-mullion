# Options

Each Mullion widget's options, and how to set up workspace labels and the bar's edge. To change them, right-click the bar, choose **Edit Bar…** and click a widget. Changes save by themselves. In OmniWM 0.9.7, select the widget under **Settings > Styles & Widgets > Bar** instead, and click **Save**. Or set the options in `~/.config/omniwm/shell/shell.luau` under `profiles.<profile>.widgets.<widget>`, with the keys below.

## Add, remove or reorder widgets

Right-click a tile to remove it, add a widget or move one. On a tile that uses right-click itself, hold Option while you right-click. To drag widgets into order, right-click the bar and choose **Edit Bar…**. In OmniWM 0.9.7, the list is under **Settings > Styles & Widgets > Bar**.

**Add Widget** also offers widgets that are off by default: **Weather**, the **Column Map** of the active workspace, **Menu bar apps** (any running app's menu bar item), and OmniWM's own widgets such as Calendar, World Clock and Active Window.

Some of OmniWM's own widgets repeat what Mullion already shows, so you can skip them:

- **Wi-Fi**, **Wi-Fi Networks**, **Bluetooth**, **Battery**, **Battery Details**, **Volume** and **Input Source**: in [Wi-Fi, Battery & Sound](#wi-fi-battery--sound-mullion-controls).
- **Media**: Now Playing, in [Live Activities](#live-activities-mullion-live).
- **Calendar**: click the [clock](#clock-clock).
- **Privacy**: Privacy Indicators.
- **Stats**: System Stats, in Control Center.

If your `shell.luau` sets its own `leading` or `trailing` list, it replaces Mullion's, so new widgets appear only once you add them.

## Clock (`clock`)

- **Show date** (`date`, on): the weekday and day under the time.
- **Show calendar icon** (`icon`, off).
- **Upcoming events shown** (`agendaEvents`, 6): events listed by day in the calendar panel.
- **Reminders shown (0: off)** (`reminders`, 2): Reminders that are overdue or due today, under the events. The first time, click **Allow Reminders access**.

![The calendar panel in Light Mode: the month, the next meeting on a card, the coming events and two reminders](../styles/mullion/previews/calendar.png)

Click the clock for the calendar. It shows the month, then the next event within 12 hours on a card, then the coming events by day with their start and end. The calendar button beside the month's buttons opens the Calendar app, and the **+** next to Reminders opens the Reminders app (press ⌘N there). Click a reminder's round checkbox to complete it.

The card has a **Join** button from 30 minutes before a Google Meet, Zoom, Teams or Webex call, also when Outlook wrapped the link (Safe Links). A meeting without an end time keeps it for 15 minutes after it starts. The Mullion helper reads the call links from macOS Calendar, through OmniWM's Full Disk Access, or [without it with mullion-helper](optional-dependencies.md#call-links-without-full-disk-access-mullion-helper). When it cannot, the panel says so under the events.

Want the card to open by itself? Turn on **Open the meeting card before calls** in the **Live Activities** options. It is off by default. A minute before each call, the Live Activity capsule then opens it like a Calendar notification, with **Join** and **Hide**, on the focused display. A click elsewhere closes it, as with any popover, and the capsule's panel is Now Playing again; the meeting tile keeps the countdown. Meetings starting at the same time share the card: it shows one and names the others, and **Hide** goes on to the next.

Click the meeting tile for its card at any time: **Join** when the meeting has a call, **Calendar** to open the event. **Hide** hides the meeting: its tile goes away and no alert comes for it, unless it moves to another time. The calendar panel still lists it, with **Join**.

**Join**, on the card or the calendar panel, opens the call and pauses music or a video playing in Now Playing. It also pauses music playing behind it ([Music behind a video or call](players.md)). If the card should open by itself but OmniWM can't show it, a macOS notification comes instead, and with [terminal-notifier](https://github.com/julienXX/terminal-notifier) installed, clicking it joins the call. Cancelled and all-day events and meetings you declined get no alert.

## Live Activities (`mullion-live`)

- **Show system alerts** (`systemAlerts`, on): high CPU, temperature and disk use from the levels below, and memory pressure as macOS reports it. Off, those levels do nothing. An alert stays until the value drops a little below its level, so it doesn't flicker.
- **CPU alert from (%)** (`cpuAlert`, 85), **Temperature alert from (°C)** (`thermalAlert`, 95) and **Disk alert from (% full)** (`diskAlert`, 90): when each alert shows. The CPU alert waits until the load has lasted about 15 seconds. An alert turns red at 95 % CPU, 100 °C or 97 % full, or at your level if that is higher.
- **Meeting countdown, minutes before (0: off)** (`meetingMinutes`, 15): the meeting countdown. On a vertical bar it is a ring that empties as the start nears, with the minutes left inside it.
- **Open the meeting card before calls** (`meetingCard`, off): the card with **Join** and **Hide** opens by itself a minute before a call. It needs the Mullion helper. Off, no card opens and Mullion sends no notification (Calendar's own alerts stay); the countdown tile and a card opened from it still work.
- **Show Keep Awake** (`keepAwake`, on): a tile while Keep Awake is on.
- **Show Secure Input** (`secureInput`, on): a lock while Secure Input pauses shortcuts.
- **Remind me to approve Mullion helper** (`helperPrompt`, on): the orb that opens **Extras**, with the way to Settings, until the helper is approved.
- **Show connected devices and charging** (`flashes`, on): when a Bluetooth device such as AirPods connects or the charger goes in, the capsule shows it for about 2 seconds, with the battery on a horizontal bar.

With the recipe `mullion-players`, music playing behind a video or call app gets its own orb beside Now Playing. It also gets a row in the Now Playing panel to pause or play it; see [Music behind a video or call](players.md).


## Wi-Fi, Battery & Sound (`mullion-controls`)

Each tile is set to **show** (in the capsule), **more** (behind the **More** chevron at the capsule's start, its top on a vertical bar) or **hide**. Click the chevron to show the tiles behind it: they open beyond it (above, on a vertical bar), so the chevron stays under the pointer and parts them from the rest, pointing the way they fold back. Click again to tuck them away. With nothing behind it there is no chevron.

The tiles are **Wi-Fi tile** (`wifi`), **Bluetooth tile** (`bluetooth`), **Keyboard layout tile** (`layout`), **Batteries tile** (`batteries`, with the low-device tiles) and **Volume tile** (`volume`). All show by default except Bluetooth, which starts behind More, as you need it less often. Its panel lists devices with their batteries; click one to connect or disconnect it.

Wi-Fi and Bluetooth on **show** go behind More while the macOS menu bar shows them, so no icon shows twice. That follows the menu bar's auto-hide, the item's own switch and the Hidden Bar, through the Mullion helper; without the helper they stay in the capsule. A tile behind More comes out while it needs attention: Wi-Fi off or not connected, or a low battery.

`omniwmctl shell trigger mullion-controls more` shows or hides them from a shortcut, and each panel's own trigger opens it even while its tile is tucked away.

## Mullion helper (`mullion-helper`)

The helper watches the macOS menu bar, so no icon shows twice. The OmniWM, notifications, hidden items and power tiles step aside while the menu bar shows theirs. Wi-Fi and Bluetooth go behind [More](#wi-fi-battery--sound-mullion-controls) instead. The menu bar shows an item unless the bar hides itself (**System Settings > Menu Bar > Automatically hide and show the menu bar**), the Hidden Bar hides it, or it is off in the menu bar (OmniWM's icon, which also stands for the hidden items tile). Changes show within a few seconds. The clock and Control Center always show, since macOS can't turn its own off.

To keep a tile beside the menu bar, turn off **Hide while the menu bar shows it** (`stepAside`, on) in the OmniWM, hidden items or power tile's options. The notifications tile is OmniWM's own widget and has no such option. To take a tile away altogether, remove it from the bar.

The helper's options:

- **Calendars without meeting alerts** (`quietCalendars`, empty): a shared team calendar, say. With the meeting card set to open by itself, its meetings get no alert but keep their **Join** button. To hide a calendar altogether, turn it off in OmniWM under **Settings > Bar > Calendars**. In OmniWM 0.9.7, that is **Settings > Styles & Widgets > Bar > Calendars**, under **All styles**. Its events leave the calendar panel and the meeting tile, and its meetings get no card.
- **Show AirPods noise control** (`noiseControl`, on): while AirPods are the sound output, their modes in the sound panel, or the orb in the middle of the bar without the recipe **Mullion AirPods**. It needs [pods-control](optional-dependencies.md#airpods-noise-control-pods-control); see [AirPods noise control](noise-control.md).
- **Show shortcut hints on Hyper hold** (`shortcutHints`, on): see [Workspace labels](#workspace-labels).

Approve **Mullion helper** under **Settings > Permissions > Programs that come with widgets** (**Settings > Network & Permissions > Programs** in OmniWM 0.9.7). Until then, and whenever the helper is off the bar, every tile shows, so a hidden menu bar never takes them away. The Live Activity shows an orb that opens **Extras**, with the way to Settings, until the helper is approved, and when it stops publishing. A helper you took off the bar shows none. To hide the orb, turn off **Remind me to approve Mullion helper** (`helperPrompt`). The helper also reads the iPhone, iPad, Apple Watch and Logitech batteries ([Batteries](batteries.md)). If your own `shell.luau` lists the bar's widgets, keep `mullion-helper` in `center`, after `mullion-live`.

## Other widgets

- **Control Center** (`control-center`) has no options. With a monitor macOS can't dim, **Display** offers **Connect Dimmerly…**; see [External monitor brightness](optional-dependencies.md#external-monitor-brightness-dimmerly).
- **Notifications** (`notifications`): **Click opens Notification Center** (`native`, off). While it is on, right-click the bell for Mullion's list.
- **OmniWM** (`omniwm`): **Icon color** (`iconColor`) sets the logo's colour, and **Hide while the menu bar shows it** (`stepAside`, on) is [explained above](#mullion-helper-mullion-helper). The layout (Niri or Dwindle) shows under the logo while **The layout** is on in **Settings > Menu Bar** (**Show Layout** in OmniWM 0.9.7).
- **Hidden Icons** (`mullion-tray`): **Show how many items are hidden** (`count`, on) and **Show even when nothing is hidden** (`showEmpty`, off), and **Hide while the menu bar shows it** (`stepAside`, on). The tile shows while OmniWM's Hidden Bar is on and hides at least one item, or always with the second option (**Settings > Menu Bar > Icons of other apps > Tuck them away**, or **Enable Hidden Bar** in OmniWM 0.9.7; needs macOS 27 and Full Disk Access).
- **Privacy Indicators** (`mullion-privacy`): **Show each indicator separately** (`separate`, off). One tile shows while an app uses the microphone, the camera, screen or system audio recording, or your location. It has the microphone's symbol, or else that of the first one in use, with a dot under it for the others: green for the camera, purple for recording, blue for location. Hover to see which apps use what. Click it to mute or unmute the microphone; right-click for the Sound settings. With the option on, each one has its own tile.
- **Power Menu** (`mullion-power`): **Show Lock Screen** (`lock`), **Show Sleep** (`sleep`), **Show Log Out** (`logout`), **Show Restart** (`restart`) and **Show Shut Down** (`shutdown`), all on, and **Hide while the menu bar shows it** (`stepAside`, on).
- **System Stats** (`system-stats`) has no options. Open the stats from Control Center. The Live Activity's alerts open the System Stats panel beside the alert. `omniwmctl shell toggle system-stats` opens it at this widget's hidden slot, or at the screen's top right while the System Stats button is off.
- **Workspaces** (`workspaces`): **Hide icons on inactive workspaces** (`hideInactiveIcons`, off) leaves only the name or symbol of every workspace but the active one; hover for its apps. It is OmniWM's own option.
- **Column Map** (`mullion-columns`): **Show from this many columns** (`minColumns`, 2) and **Columns per row** (`perRow`, 4). Right-click it to choose when OmniWM centers the focused column: never, always or on overflow. While it is on the bar, the workspaces show each window of a stacked Niri column, not one icon per app.
- **Weather** (`weather`): set a city in its options.

## Workspace labels

Workspaces show their name as text. A number or a short name shows in full; a longer name is smaller and cut to fit (hover for all of it). A text colour set in **Settings > Bar > Look** (**Settings > Styles & Widgets > Bar** in OmniWM 0.9.7) applies to idle labels. To give them SF Symbols, copy `styles/mullion/lib/mullion/workspaces.luau` to `~/.config/omniwm/shell/lib/mullion/workspaces.luau` and fill it in:

```lua
return {
    ["💬"] = { symbol = "bubble.left.and.bubble.right.fill", hint = "1", shortcut = "Hyper+1" },
    Web = { symbol = "globe", hint = "2" },
}
```

Your copy wins over the style's and survives updates.

While you hold Hyper, or OmniWM is in a keyboard mode, each symbol turns into its `hint`. Each scratchpad's symbol turns into the key of its `toggleScratchpad` shortcut from `settings.luau`, if that shortcut uses Hyper. A shortcut set in `init.luau` isn't found. Add the hint to `workspaces.luau` yourself, under the scratchpad's name: `Files = { symbol = "folder.fill", hint = "C" }`. Hints on Hyper hold need the optional [mullion-helper](optional-dependencies.md#shortcut-hints-mullion-helper) and Caps Lock or F18 as the Hyper trigger, or all of Hyper's modifiers held; without the helper, hints show only in keyboard modes.

## Bar on the right

The bar sits on the left. For the right edge, set the position in your profile in `~/.config/omniwm/shell/shell.luau`; panels then open to the left of the bar:

```lua
profiles = { mullion = { workspaceBar = { position = "right" } } },
```

For another width on one display, see [Bar size per display](bar-size.md).

## Bar at the top or bottom

Mullion is made for a bar on the side, and that's where it's tested most. It also works across the top, over the macOS menu bar (`overlappingMenuBar`) or below it (`belowMenuBar`), and across the bottom (`bottom`). Across the screen it reads best 40 points high, a little taller than a MacBook's menu bar beside the notch. Lower than 40, the capsules fill the bar to its edges and small symbols get cramped:

```lua
profiles = { mullion = { workspaceBar = { position = "overlappingMenuBar", height = 40 } } },
```

For the bottom, use `position = "bottom"`. The panels open toward the middle of the screen: below a bar at the top, above one at the bottom. With the bar off the menu bar, tiles the menu bar already shows step aside as usual ([Mullion helper](#mullion-helper-mullion-helper)).

![The bar across the top, 40 points high, with the Sound panel open](../styles/mullion/previews/menu-bar.png)

## Auto-hide

The bar can hide at the screen edge and show when the pointer touches it. Turn it on in your profile in `~/.config/omniwm/shell/shell.luau`. With `revealModifier`, holding Hyper shows the bar too, with its shortcut hints:

```lua
profiles = { mullion = { workspaceBar = {
    autoHide = true,
    transparentBackground = false,
    backgroundOpacity = 0.05,
    -- Hold Hyper to show the bar; leave out for the edge only.
    revealModifier = "controlOptionCommandShift",
} } },
```

A hidden bar reserves no space, so windows take the full width, and a shown bar covers their edge. The two background lines put a frosted strip behind the capsules, so tabs and sidebars don't show through the gaps. Leave them out to keep the gaps clear: the capsules then turn nearly opaque, with a shadow and stronger workspace contrast.

OmniWM's **Wait before showing** and **Wait before hiding** settings (**Auto-Hide Reveal Delay** and **Auto-Hide Hide Delay** in OmniWM 0.9.7) keep the bar from flashing when the pointer only passes the edge; 150 ms and 400 ms suit the left edge. With **Mouse Warp** taking the same edge to another display, pause at the edge to show the bar and keep pushing to cross.

While the bar is hidden:

- Panels opened by a shortcut or `omniwmctl shell toggle` show at the screen's top right instead of next to the bar ([OmniWM bugs to report](upstream-bugs.md#a-panel-toggled-while-the-bar-is-auto-hidden-opens-at-the-top-right)).
- The Live Activity zone (privacy indicators, meeting countdown, alerts) is hidden with the bar. macOS still shows its own privacy indicators in the menu bar.

## OmniWM settings that suit Mullion

- **Workspace slides** (`general.workspaceSlideDirection = "vertical"`) move up and down, as the workspaces stack on a side bar.
- **Workspace pills in the menu bar** (`statusBar.pillStyle`) repeat Mullion's workspaces. Leave them off, above all with the bar across the top.
- **Place of the tabs** (**Tab Rail Position** in OmniWM 0.9.7, `appearance.tabRailPosition = "top"`) shows grouped windows as titled tabs across the top of the group, instead of a rail on its left edge, next to Mullion's bar. The tabs take 32 points above the windows. Titles need OmniWM's Screen Recording permission; without it, tabs usually show the app's name.
- **Level** (**Window Level** in OmniWM 0.9.7, `workspaceBar.windowLevel`): Mullion sets **Popup** (`"popup"`), as OmniWM does. At **Status Bar**, the macOS menu bar covers the bar's top edge while it shows.
