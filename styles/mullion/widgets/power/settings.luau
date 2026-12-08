-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Settings for the power button, shown in Settings > Styles & Widgets.
return {
    options = {
        -- When the tile shows: "auto" only while the macOS menu bar does not
        -- show this item (lib/mullion/menubar.luau).
        show = {
            type = "choice",
            title = "Show tile",
            default = "auto",
            choices = { "auto", "always", "never" },
        },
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
    },
}
