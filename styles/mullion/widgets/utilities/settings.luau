--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Settings for the consolidated menu-bar utilities capsule, shown in
-- Settings > Styles & Widgets.
return {
    options = {
        trayCount = {
            type = "boolean",
            title = "Show how many menu bar items are hidden",
            default = true,
        },
        nativeNotifications = {
            type = "boolean",
            title = "Open macOS Notification Center on click",
            default = false,
        },
        lock = {
            type = "boolean",
            title = "Show Lock Screen in Power menu",
            default = true,
        },
        sleep = {
            type = "boolean",
            title = "Show Sleep in Power menu",
            default = true,
        },
        logout = {
            type = "boolean",
            title = "Show Log Out in Power menu",
            default = true,
        },
        restart = {
            type = "boolean",
            title = "Show Restart in Power menu",
            default = true,
        },
        shutdown = {
            type = "boolean",
            title = "Show Shut Down in Power menu",
            default = true,
        },
    },
}
