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
    },
}
