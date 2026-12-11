--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
-- Copyright (C) 2026 olujicz
--
-- Modified by olujicz: 2026-12-07 to 2026-12-11. OmniWM's Default
-- widgets/omniwm/settings.luau with one local change: the icon colour
-- defaults to empty (the bar's monochrome tint, look.controlTint) in place
-- of "#B66545FF".

return {
    options = {
        iconColor = {
            type = "string",
            title = "Icon color",
            default = "",
            maxLength = 9,
        },
    },
}
