-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
-- Copyright (C) 2026 olujicz
--
-- OmniWM's Default lib/actions.luau with one local change: action rows are
-- recorded in lib/mullion/marks.luau, so look.panel can draw one line above
-- a run of them (Open Calendar, Battery Settings…, Wi-Fi Settings…).

local look = require("./look")
local marks = require("./mullion/marks")

local actions = {}

function actions.row(symbol: string, text: string, command: string, width: number, wrap: boolean?)
    local row = ui.row(look.pressable({ w = width, gap = 8, pad = 6, radius = look.radius(10), hover = look.hover,
        onClick = command,
        look.glyph{ name = symbol, w = 16, h = 16, color = "secondaryForeground" },
        look.text{ text = text, size = 13, maxWidth = if wrap then width - 40 else nil, lines = if wrap then 2 else nil } }, 0.98))
    marks.actions[row] = width
    return row
end

function actions.notice(text: string, width: number)
    return look.group{ w = width, look.text{ text = text, size = 13, color = "secondaryForeground", maxWidth = width - 24 } }
end

return table.freeze(actions)
