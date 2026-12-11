--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Settings for the column map, shown in Settings > Styles & Widgets.
return {
    options = {
        minColumns = {
            type = "number",
            title = "Show from this many columns",
            default = 2,
            min = 1,
            max = 10,
            step = 1,
        },
        perRow = {
            type = "number",
            title = "Columns per row",
            default = 4,
            min = 2,
            max = 6,
            step = 1,
        },
    },
}
