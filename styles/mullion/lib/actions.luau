--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
-- Copyright (C) 2026 olujicz
--
-- Modified by olujicz: 2026-12-07 to 2026-12-11.
-- OmniWM's Default lib/actions.luau with one local change: an action row
-- is Mullion's footer row (lib/mullion/footer.luau), text alone and sized
-- like a macOS menu row, which look.panel sets apart with a hairline
-- (Wi-Fi Settings…, Bluetooth Settings…).

local look = require("./look")
local footer = require("./mullion/footer")

local actions = {}

-- `symbol` is kept for the Default libs that pass one, and not drawn.
function actions.row(_symbol: string, text: string, command: string, width: number, wrap: boolean?)
    return footer.row(look, text, command, width, wrap)
end

function actions.notice(text: string, width: number)
    return look.text{ text = text, size = 13, color = "secondaryForeground", maxWidth = width }
end

return table.freeze(actions)
