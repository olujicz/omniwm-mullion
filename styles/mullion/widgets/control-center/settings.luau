-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Adds Mullion's "show" option to OmniWM's own control-center widget (a folder with
-- only settings.luau adds options to the widget it borrows; OmniWM canary
-- 20261202 or later). lib/mullion/menubar.luau reads it.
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
    },
}
