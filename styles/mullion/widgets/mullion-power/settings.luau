--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Settings for the power button, shown in Edit Bar.
return {
    options = {
        lock = {
            type = "boolean",
            title = "Show Lock Screen",
            default = true,
        },
        sleep = {
            type = "boolean",
            title = "Show Sleep",
            default = true,
        },
        logout = {
            type = "boolean",
            title = "Show Log Out",
            default = true,
        },
        restart = {
            type = "boolean",
            title = "Show Restart",
            default = true,
        },
        shutdown = {
            type = "boolean",
            title = "Show Shut Down",
            default = true,
        },
        stepAside = {
            type = "boolean",
            title = "Hide while the menu bar shows it",
            default = true,
        },
    },
}
