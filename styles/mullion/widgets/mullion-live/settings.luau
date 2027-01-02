--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Settings for the center-lane Live Activity capsule, shown in
-- Edit Bar.
return {
    options = {
        -- CPU, CPU temperature and disk from the levels below, and memory
        -- pressure (widgets/mullion-live/init.luau, ALERTS).
        systemAlerts = {
            type = "boolean",
            title = "Show system alerts",
            default = true,
        },
        cpuAlert = {
            type = "number",
            title = "CPU alert from (%)",
            default = 85,
            min = 50,
            max = 100,
            step = 5,
        },
        thermalAlert = {
            type = "number",
            title = "Temperature alert from (°C)",
            default = 95,
            min = 70,
            max = 105,
            step = 1,
        },
        diskAlert = {
            type = "number",
            title = "Disk alert from (% full)",
            default = 90,
            min = 50,
            max = 99,
            step = 1,
        },
        meetingMinutes = {
            type = "number",
            title = "Meeting countdown, minutes before (0: off)",
            default = 15,
            min = 0,
            max = 60,
            step = 1,
        },
        meetingCard = {
            type = "boolean",
            title = "Open the meeting card before calls",
            default = false,
        },
        helperPrompt = {
            type = "boolean",
            title = "Remind me to approve Mullion helper",
            default = true,
        },
        keepAwake = {
            type = "boolean",
            title = "Show Keep Awake",
            default = true,
        },
        secureInput = {
            type = "boolean",
            title = "Show Secure Input",
            default = true,
        },
        -- power.flash in lib/mullion/power.luau.
        flashes = {
            type = "boolean",
            title = "Show connected devices and charging",
            default = true,
        },
    },
}
