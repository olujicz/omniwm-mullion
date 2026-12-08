-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Settings for the hidden menu bar items button, shown in Settings > Styles & Widgets.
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
        count = {
            type = "boolean",
            title = "Show how many items are hidden",
            default = true,
        },
    },
}
