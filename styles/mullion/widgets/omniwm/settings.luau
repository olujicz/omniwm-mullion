--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
-- Copyright (C) 2026 olujicz
--
-- Modified by olujicz: 2026-12-07 to 2026-12-30. OmniWM's Default
-- widgets/omniwm/settings.luau with two local changes: the icon colour
-- defaults to empty (the bar's monochrome tint, look.idleSymbol) in place
-- of "#B66545FF", and stepAside (lib/mullion/menubar.luau).

return {
    options = {
        iconColor = {
            type = "string",
            title = "Icon color",
            default = "",
            maxLength = 9,
        },
        stepAside = {
            type = "boolean",
            title = "Hide while the menu bar shows it",
            default = true,
        },
    },
}
