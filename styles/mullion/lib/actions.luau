-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
-- Copyright (C) 2026 olujicz
--
-- OmniWM's Default lib/actions.luau with two local changes:
-- * action rows are recorded in lib/mullion/marks.luau, so look.panel can
--   draw one line above a run of them (Open Calendar…, Battery Settings…,
--   Wi-Fi Settings…);
-- * like the footers of macOS menu bar panels, a row is its text alone, with
--   no symbol in front (the text's ellipsis says it opens something).

local look = require("./look")
local marks = require("./mullion/marks")

local actions = {}

-- `symbol` is kept for the Default libs that pass one, and not drawn.
function actions.row(_symbol: string, text: string, command: string, width: number, wrap: boolean?)
    local row = ui.row(look.pressable({ w = width, pad = 6, radius = look.radius(10), hover = look.hover,
        onClick = command,
        look.text{ text = text, size = 13, maxWidth = if wrap then width - 12 else nil, lines = if wrap then 2 else nil } }, 0.98))
    marks.actions[row] = width
    return row
end

function actions.notice(text: string, width: number)
    return look.text{ text = text, size = 13, color = "secondaryForeground", maxWidth = width }
end

return table.freeze(actions)
