--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Settings for the center-lane Live Activity capsule, shown in
-- Settings > Styles & Widgets.
return {
    options = {
        -- CPU, CPU temperature and disk from the levels below, and memory
        -- pressure (widgets/live/init.luau, ALERTS).
        systemAlerts = {
            type = "boolean",
            title = "Alert on high CPU, temperature, disk or memory pressure",
            default = true,
        },
        cpuAlert = {
            type = "number",
            title = "CPU alert from (%)",
            default = 70,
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
            title = "Countdown tile, minutes before (0: off)",
            default = 15,
            min = 0,
            max = 60,
            step = 1,
        },
        meetingCard = {
            type = "boolean",
            title = "Meeting card a minute before calls (needs Mullion helper)",
            default = true,
        },
        helperPrompt = {
            type = "boolean",
            title = "Remind me to approve Mullion helper",
            default = true,
        },
        wifiAlert = {
            type = "boolean",
            title = "Alert when Wi-Fi is off or not connected",
            default = true,
        },
        keepAwake = {
            type = "boolean",
            title = "Show when Keep Awake is on",
            default = true,
        },
        secureInput = {
            type = "boolean",
            title = "Show when Secure Input pauses shortcuts",
            default = true,
        },
        -- power.flash in lib/mullion/power.luau.
        flashes = {
            type = "boolean",
            title = "Show connected devices and charging for a moment",
            default = true,
        },
    },
}
