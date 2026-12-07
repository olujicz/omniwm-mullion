-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Vertical workspace bar on the left of every display. Look: lib/look.luau.
return {
    theme = "native",
    widgets = {
        workspaces = { occupiedBackground = true, showColumnGroups = true, compact = false },
        -- The controls pill's settings (alerts, main keyboard layout) are
        -- declared in widgets/controls/settings.luau and edited in Settings,
        -- like those of the clock, power, brightness, tray and column map.
    },
    -- Every entry is its own widget: remove, add or reorder them in Settings >
    -- Styles & Widgets > Bar, or right-click one on the bar. Also there to
    -- add: Mullion's weather, brightness and column map (columns), and
    -- OmniWM's own widgets (Calendar, World Clock, Active Window…), all on
    -- the same glass tile (lib/look.luau). Tiles that repeat a menu bar item
    -- (OmniWM, tray, Wi-Fi, Bluetooth, Control Center, notifications, power)
    -- show only while the menu bar doesn't; see "helper" below.
    leading = {
        -- OmniWM menu, with the layout mark while Show Layout is on.
        "omniwm",
        "workspaces",
        "scratchpads",
    },
    center = {},
    trailing = {
        -- Hidden anchors for the controls pill's panels; listed first so
        -- their spacing sits above the pill, not under it.
        "system-stats",
        -- Batteries panel (Mac and Bluetooth devices), opened from the controls pill.
        "batteries",
        -- Mullion's helper, one approval: what the macOS menu bar shows, so
        -- tiles that repeat it show only while it doesn't (its options set
        -- each to auto, always or never), and the iPhone, iPad, Apple Watch
        -- (libimobiledevice) and Logitech (OpenLogi) batteries for that panel.
        "helper",
        -- Hidden menu bar items, while OmniWM's Hidden Bar is on.
        "tray",
        "wifi",
        "bluetooth",
        "control-center",
        "notifications",
        "volume",
        "media",
        -- AirPods (battery, volume, noise control): a pill above the
        -- controls pill while AirPods are connected.
        "airpods",
        -- Microphone in use, with mute: a pill while an app records.
        "mic",
        "controls",
        -- Hours over minutes and the date; click for the calendar.
        "clock",
        -- Lock, sleep, log out, restart, shut down.
        "power",
    },
    -- On a crowded bar the last ones give way first.
    priority = {
        "workspaces",
        "controls",
        "clock",
        "scratchpads",
        "mic",
        "airpods",
        "omniwm",
        "notifications",
        "power",
        "control-center",
        "wifi",
        "bluetooth",
        "brightness",
        "weather",
        "tray",
        "columns",
    },
    workspaceBar = {
        position = "left",
        fullWidth = true,
        height = 44,
        reserveLayoutSpace = true,
        -- A faint frosted bar behind the glass capsules (lib/look.luau): the
        -- blur smooths the wallpaper, and 5% keeps it from turning into a grey
        -- slab, which it did from about 15%.
        transparentBackground = false,
        backgroundOpacity = 0.05,
        -- No bar outline: its square corners clashed with the rounded panels.
        -- barBorder = "border",
        showItemBackgrounds = true,
        -- Off: it put an accent glow behind the focused app icon. The look
        -- (lib/look.luau) colours the active workspace itself.
        showAccentHighlights = false,
        showLabels = true,
        xOffset = 0,
        yOffset = 0,
        systemStatsButton = true,
        inactiveIconOpacity = 0.55,
    },
}
