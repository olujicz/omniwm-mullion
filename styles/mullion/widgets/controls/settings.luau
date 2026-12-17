--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Settings for the System & Connectivity capsule, shown in Settings >
-- Styles & Widgets: where each tile sits (widgets/controls/init.luau,
-- PLACES). "show" keeps it in the capsule, "more" puts it behind the More
-- chevron at the capsule's start, "hide" leaves it out. A Wi-Fi or Bluetooth
-- tile on "show" waits behind More while the macOS menu bar shows the same
-- item; a tile behind More comes out while it needs attention (Wi-Fi off or
-- not connected, a low battery).
local function place(title: string, default: string)
    return {
        type = "choice",
        title = title,
        default = default,
        choices = { "show", "more", "hide" },
    }
end

return {
    options = {
        wifi = place("Wi-Fi tile", "show"),
        bluetooth = place("Bluetooth tile", "show"),
        layout = place("Keyboard layout tile", "show"),
        batteries = place("Batteries tile", "show"),
        volume = place("Volume tile", "show"),
    },
}
