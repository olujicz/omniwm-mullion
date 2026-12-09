-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Settings for the bottom System & Connectivity capsule, shown in
-- Settings > Styles & Widgets. Alert and meeting settings live on the
-- center-lane Live Activity widget (widgets/live/settings.luau).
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
        volumeWithAirPods = {
            type = "boolean",
            title = "Show volume while AirPods are connected",
            default = true,
        },
    },
}
