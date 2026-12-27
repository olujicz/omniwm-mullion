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
-- Its options choose whether each tile that repeats a menu bar item shows:
-- "show" only while the menu bar does not show that item (it hides itself,
-- or the item is turned off in System Settings > Menu Bar or concealed by
-- OmniWM's Hidden Bar), so no icon shows twice, or "hide". The clock and
-- Control Center show on "show" whatever the menu bar shows. Without a reading from the helper
-- (not approved, stopped, or off the bar), "show" tiles show, as if the
-- menu bar showed nothing. Wi-Fi and Bluetooth live in the System capsule,
-- whose own settings choose them (widgets/controls/settings.luau).
return {
    title = "Mullion helper",
    icon = "menubar.rectangle",
    views = { "bar" },
    capabilities = {
        provider = true,
        -- Shown in the approval prompt. At most 300 characters.
        purpose = "Reads the menu bar settings, meeting links from macOS Calendar (through OmniWM's Full Disk Access, or its Calendars access with mullion-helper) and device batteries, and sends readings to the bar with omniwmctl. Optional tools: mullion-helper, libimobiledevice, OpenLogi, pods-control.",
    },
    provider = {
        command = { "provider.zsh" },
    },
    options = {
        clock = {
            type = "choice",
            title = "Clock tile",
            default = "show",
            choices = { "show", "hide" },
        },
        notifications = {
            type = "choice",
            title = "Notifications tile",
            default = "show",
            choices = { "show", "hide" },
        },
        controlCenter = {
            type = "choice",
            title = "Control Center tile",
            default = "show",
            choices = { "show", "hide" },
        },
        omniwm = {
            type = "choice",
            title = "OmniWM button tile",
            default = "show",
            choices = { "show", "hide" },
        },
        tray = {
            type = "choice",
            title = "Hidden menu bar items tile",
            default = "show",
            choices = { "show", "hide" },
        },
        power = {
            type = "choice",
            title = "Power tile",
            default = "show",
            choices = { "show", "hide" },
        },
        -- Meetings in these calendars keep their Join button but get no
        -- alert (the meeting card or a notification). A list, so a name may
        -- hold a comma.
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
        -- while holding Hyper or in a keyboard mode (lib/mullion/workspace-marks.luau).
        shortcutHints = {
            type = "boolean",
            title = "Show shortcut hints on Hyper hold",
            default = true,
        },
    },
}
