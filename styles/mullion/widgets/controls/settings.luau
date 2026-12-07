-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Settings for the controls pill, shown in Settings > Styles & Widgets.
return {
    options = {
        mainLayout = {
            type = "string",
            title = "Main keyboard layout (input source ID; empty: the first one)",
            default = "",
            maxLength = 200,
        },
        batteryPercent = {
            type = "boolean",
            title = "Show battery percentage",
            default = true,
        },
        cpuAlert = {
            type = "number",
            title = "CPU alert from (%; 0: off)",
            default = 70,
            min = 0,
            max = 100,
            step = 5,
        },
        temperatureAlert = {
            type = "number",
            title = "CPU temperature alert from (°C; 0: off)",
            default = 95,
            min = 0,
            max = 110,
            step = 1,
        },
        diskAlert = {
            type = "number",
            title = "Disk alert from (% full; 0: off)",
            default = 90,
            min = 0,
            max = 100,
            step = 1,
        },
        memoryAlert = {
            type = "boolean",
            title = "Alert on memory pressure",
            default = true,
        },
        meetingMinutes = {
            type = "number",
            title = "Meeting reminder, minutes before (0: off)",
            default = 15,
            min = 0,
            max = 60,
            step = 1,
        },
        wifiAlert = {
            type = "boolean",
            title = "Alert when Wi-Fi is off or not connected",
            default = true,
        },
        volumeWithAirPods = {
            type = "boolean",
            title = "Show volume while AirPods are connected",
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
    },
}
