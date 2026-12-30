--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Vertical workspace bar on the left of every display. Look: lib/look.luau.
return {
    theme = "native",
    widgets = {
        -- "label" is the name Edit Bar shows for a widget. Without it OmniWM
        -- makes one from the folder's name ("Tray"), also for a component with
        -- a title in its manifest. The names are docs/options.md's; the
        -- widgets themselves never read them.
        mic = { label = "Privacy Indicators" },
        live = { label = "Live Activity" },
        controls = { label = "System & Connectivity" },
        tray = { label = "Hidden Menu Bar Items" },
        columns = { label = "Column Map" },
        power = { label = "Power Menu" },
        workspaces = { occupiedBackground = true, showColumnGroups = false, compact = false },
        -- OmniWM's own notifications widget (Mullion ships none), so its
        -- interval is set here: the bell checks the helper's reading for staleness
        -- with os.time() (lib/mullion/menubar.luau), which would otherwise
        -- redraw it every second. Its relative times change once a minute.
        notifications = { interval = 60 },
        -- The helper's AirPods orb hides while noise control is in the sound
        -- panel, which it judges by the age of the Flex recipe's
        -- mullion.airpodsCommands (lib/mullion/listening.luau, os.time()):
        -- without an interval the orb would redraw every second while
        -- AirPods are the output. Mode changes still redraw it at once.
        helper = { label = "Mullion Helper", interval = 60 },
        -- The alerts' and meetings' settings are declared in
        -- widgets/live/settings.luau and edited in Settings, like those of
        -- power, tray and the column map.
    },
    -- Every entry is its own widget: remove, add or reorder them with
    -- Edit Bar (right-click the bar), or right-click one of them. Also there to
    -- add: Mullion's weather and column map (columns), and
    -- OmniWM's own widgets (Calendar, World Clock, Active Window…), all on
    -- the same glass tile (lib/look.luau). Tiles that repeat a menu bar item
    -- (OmniWM, tray, Wi-Fi, Bluetooth, notifications, power) step aside while
    -- the menu bar shows it; see "helper" below.
    leading = {
        -- OmniWM menu, with the layout mark while "The layout" is on.
        "omniwm",
        "workspaces",
        "scratchpads",
    },
    center = {
        -- Vertical Live Activity zone (hidden at rest, iPhone Duo Dynamic
        -- Island model): active mic/camera, meeting countdown, Now Playing,
        -- window mode, system alerts, and the helper's AirPods noise control
        -- orb without shifting the top or bottom capsules.
        "mic",
        "live",
        -- Mullion's helper, one approval. Reads what the macOS menu bar shows,
        -- reads iPhone/iPad/Watch and Logitech batteries, and draws the
        -- AirPods noise control orb here while AirPods play. Otherwise draws
        -- nothing.
        "helper",
        -- Hidden 1x1 anchor for OmniWM's own System Stats panel: the Live
        -- Activity's alerts open it beside themselves, and "shell toggle
        -- system-stats" at this slot. Last in the lane: its 1 pt still takes a
        -- lane gap on each side, which between two tiles left a 17 pt hole.
        "system-stats",
    },
    trailing = {
        -- Wi-Fi, Bluetooth, Batteries and Sound open through controls'
        -- triggers ("shell trigger controls <name>") and Now Playing through
        -- live ("shell trigger live media"), so they need no anchor widgets.
        -- Hidden menu bar items, while OmniWM's Hidden Bar is on.
        "tray",
        -- Notifications bell (hidden while in the macOS menu bar).
        "notifications",
        -- Unified System & Connectivity capsule (Wi-Fi, Bluetooth, keyboard
        -- layout, batteries, volume).
        "controls",
        -- Control Center, by the clock as in the macOS menu bar. It always
        -- shows.
        "control-center",
        -- Hours over minutes and the date; click for the calendar.
        "clock",
        -- Lock, sleep, log out, restart, shut down, last on the bar.
        "power",
    },
    -- On a crowded bar the last ones give way first.
    priority = {
        "workspaces",
        "controls",
        "clock",
        "mic",
        "live",
        -- The way to System Stats, Extras and the display controls.
        "control-center",
        "scratchpads",
        "helper",
        "omniwm",
        "notifications",
        "tray",
        "power",
        "weather",
        "columns",
    },
    workspaceBar = {
        position = "left",
        -- OmniWM's own default. At status, the macOS menu bar covers the bar's
        -- top edge while it shows.
        windowLevel = "popup",
        fullWidth = true,
        height = 48,
        reserveLayoutSpace = true,
        -- Transparent bar: the Liquid Glass capsules (lib/mullion/glass.luau)
        -- float directly over the wallpaper with no frosted strip behind them.
        transparentBackground = true,
        -- No bar outline (barBorder): its square corners clashed with the
        -- rounded panels.
        showItemBackgrounds = true,
        -- Off: it put an accent glow behind the focused app icon. The look
        -- (lib/look.luau) colours the active workspace itself.
        showAccentHighlights = false,
        showLabels = true,
        xOffset = 0,
        yOffset = 0,
        systemStatsButton = true,
        inactiveIconOpacity = 1,
    },
}
