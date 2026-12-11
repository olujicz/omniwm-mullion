--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Mullion's helper: one program (provider.zsh), so there is one approval.
-- It tells the bar what the macOS menu bar shows, reads iPhone, iPad and
-- Apple Watch batteries (mullion-helper with libimobiledevice, optional) and
-- Logitech batteries (OpenLogi, optional) for the batteries panel, runs
-- pods-control (optional) for the AirPods noise control orb it draws on the
-- bar, and watches the Hyper key (mullion-helper, optional).
--
-- Its options choose when each tile that repeats a menu bar item shows:
-- "auto" only while the menu bar does not show that item (it hides itself,
-- or the item is turned off in System Settings > Menu Bar or concealed by
-- OmniWM's Hidden Bar), "always", or "never". Without a reading from the
-- helper (not approved, stopped, or off the bar), "auto" tiles show, as if
-- the menu bar showed nothing; remove a tile in Settings to drop it.
return {
    title = "Mullion helper",
    icon = "menubar.rectangle",
    views = { "bar" },
    capabilities = {
        provider = true,
        -- Shown in the approval prompt. At most 300 characters.
        purpose = "Reads the menu bar settings, macOS Calendar's database (through OmniWM's Full Disk Access) for meeting links, and device batteries, and sends readings to the bar with omniwmctl. Optional tools: mullion-helper, libimobiledevice, OpenLogi, pods-control.",
    },
    provider = {
        command = { "provider.zsh" },
    },
    options = {
        clock = {
            type = "choice",
            title = "Clock tile",
            default = "always",
            choices = { "auto", "always", "never" },
        },
        notifications = {
            type = "choice",
            title = "Notifications tile",
            default = "auto",
            choices = { "auto", "always", "never" },
        },
        wifi = {
            type = "choice",
            title = "Wi-Fi tile",
            default = "auto",
            choices = { "auto", "always", "never" },
        },
        bluetooth = {
            type = "choice",
            title = "Bluetooth tile",
            default = "auto",
            choices = { "auto", "always", "never" },
        },
        controlCenter = {
            type = "choice",
            title = "Control Center tile",
            default = "auto",
            choices = { "auto", "always", "never" },
        },
        omniwm = {
            type = "choice",
            title = "OmniWM button tile",
            default = "auto",
            choices = { "auto", "always", "never" },
        },
        tray = {
            type = "choice",
            title = "Hidden menu bar items tile",
            default = "auto",
            choices = { "auto", "always", "never" },
        },
        power = {
            type = "choice",
            title = "Power tile",
            default = "auto",
            choices = { "auto", "always", "never" },
        },
        -- System Stats repeats no menu bar item: "auto" keeps its button
        -- hidden, so the panel opens only from Live Activity alerts and
        -- "shell toggle system-stats"; "always" draws the button
        -- (lib/look.luau, systemStatsButton).
        systemStats = {
            type = "choice",
            title = "System Stats button",
            default = "auto",
            choices = { "auto", "always" },
        },
        -- Meetings in these calendars keep their Join button but get no
        -- alert (Signpost's card or a notification). A list, so a name may
        -- hold a comma; the provider still reads the comma-separated
        -- string earlier versions stored.
        quietCalendars = {
            type = "strings",
            title = "Calendars without meeting alerts",
            default = {},
            maxLength = 100,
        },
        -- The AirPods noise control orb on the bar (lib/mullion/airpods.luau).
        noiseControl = {
            type = "boolean",
            title = "Show AirPods noise control",
            default = true,
        },
        -- Morph workspace and scratchpad symbols into their shortcut hints
        -- while holding Hyper or in a keyboard mode (lib/mullion/workspace-hooks.luau).
        shortcutHints = {
            type = "boolean",
            title = "Show shortcut hints on Hyper hold",
            default = true,
        },
    },
}
