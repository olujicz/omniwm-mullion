-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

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
        iconColor = {
            type = "string",
            title = "Icon color",
            default = "#B66545FF",
            maxLength = 9,
        },
    },
}
