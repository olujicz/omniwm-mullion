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
-- A tile that repeats a menu bar item steps aside while the menu bar shows
-- it (lib/mullion/menubar.luau); the tiles' own settings say so, not these.
-- The options here are the ones the program needs: OmniWM hands it no other
-- widget's.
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
