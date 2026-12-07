-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Vertical workspace bar on the left of every display. Look: lib/look.luau.
return {
    theme = "native",
    widgets = {
        workspaces = { occupiedBackground = true, showColumnGroups = true, compact = false },
        -- The controls pill's settings (main keyboard layout) are declared in
        -- widgets/controls/settings.luau and edited in Settings.
    },
    leading = {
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
        -- iPhone, iPad and Apple Watch batteries for that panel (libimobiledevice, optional).
        "idevices",
        -- Logitech batteries for that panel (OpenLogi, optional).
        "logitech",
        "volume",
        "media",
        -- AirPods (battery, volume, noise control): a pill above the
        -- controls pill while AirPods are connected.
        "airpods",
        -- Microphone in use, with mute: a pill while an app records.
        "mic",
        "controls",
    },
    workspaceBar = {
        position = "left",
        fullWidth = true,
        height = 40,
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
