-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Mullion's helper: one program (provider.zsh), so there is one approval.
-- It tells the bar what the macOS menu bar shows, reads iPhone, iPad and
-- Apple Watch batteries (libimobiledevice, optional) and Logitech batteries
-- (OpenLogi, optional) for the batteries panel, and draws the AirPods pill,
-- whose noise control (pods-control, optional) it runs.
--
-- Its options choose when each tile that repeats a menu bar item shows:
-- "auto" only while the menu bar does not show that item (it hides itself,
-- or the item is turned off in System Settings > Menu Bar or concealed by
-- OmniWM's Hidden Bar), "always", or "never". Without the helper approved,
-- "auto" counts the menu bar as showing everything. Take the helper off
-- the bar and every tile shows; remove a tile in Settings to drop it.
return {
    title = "Mullion helper",
    icon = "menubar.rectangle",
    views = { "bar" },
    capabilities = {
        provider = true,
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
        -- Meetings in these calendars keep their Join button but get no
        -- alert (Signpost's card or a notification).
        quietCalendars = {
            type = "string",
            title = "Calendars without meeting alerts (comma-separated)",
            default = "",
            maxLength = 200,
        },
        -- The AirPods pill (lib/mullion/airpods.luau), above the controls
        -- pill while AirPods are connected.
        airpods = {
            type = "boolean",
            title = "Show AirPods",
            default = true,
        },
        airpodsPercent = {
            type = "boolean",
            title = "Show AirPods battery percentage",
            default = true,
        },
        noiseControl = {
            type = "boolean",
            title = "Show AirPods noise control",
            default = true,
        },
    },
}
