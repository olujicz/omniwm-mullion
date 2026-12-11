--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Settings for the brightness button, shown in Settings > Styles & Widgets.
return {
    options = {
        percent = {
            type = "boolean",
            title = "Show brightness percentage",
            default = true,
        },
        step = {
            type = "number",
            title = "Brightness step per scroll (%)",
            default = 5,
            min = 1,
            max = 25,
            step = 1,
        },
    },
}
