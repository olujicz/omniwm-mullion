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
-- not connected, a low battery). Metadata only: Community lists a settings
-- file that is a bare return { ... }.
return {
    options = {
        wifi = {
            type = "choice",
            title = "Wi-Fi tile",
            default = "show",
            choices = { "show", "more", "hide" },
        },
        bluetooth = {
            type = "choice",
            title = "Bluetooth tile",
            default = "show",
            choices = { "show", "more", "hide" },
        },
        layout = {
            type = "choice",
            title = "Keyboard layout tile",
            default = "show",
            choices = { "show", "more", "hide" },
        },
        batteries = {
            type = "choice",
            title = "Batteries tile",
            default = "show",
            choices = { "show", "more", "hide" },
        },
        volume = {
            type = "choice",
            title = "Volume tile",
            default = "show",
            choices = { "show", "more", "hide" },
        },
    },
}
