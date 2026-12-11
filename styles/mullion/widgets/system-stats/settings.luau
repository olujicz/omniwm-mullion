--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Settings for System Stats, shown in Settings > Styles & Widgets. Off, the
-- button stays hidden and the panel opens from Live Activity alerts or
-- "shell toggle system-stats" (lib/look.luau, systemStatsButton).
return {
    options = {
        button = {
            type = "boolean",
            title = "Show button on the bar",
            default = false,
        },
    },
}
