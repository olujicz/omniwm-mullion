--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Settings for the hidden menu bar items button, shown in Edit Bar.
return {
    options = {
        count = {
            type = "boolean",
            title = "Show how many items are hidden",
            default = true,
        },
        showEmpty = {
            type = "boolean",
            title = "Show even when nothing is hidden",
            default = false,
        },
        stepAside = {
            type = "boolean",
            title = "Hide while the menu bar shows it",
            default = true,
        },
    },
}
