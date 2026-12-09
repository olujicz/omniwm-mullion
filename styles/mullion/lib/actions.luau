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

-- The macOS 27 UI Kit's menu row: 24 pt high, SF Pro Medium 13. The text
-- lines up with the panel's other rows (their symbols sit 3 pt in), as
-- macOS lines its footer up with the header. A wrapped row grows to fit its
-- second line. `symbol` is kept for the Default libs that pass one, and not
-- drawn.
local ROW_H, INSET = 24, 3
function actions.row(_symbol: string, text: string, command: string, width: number, wrap: boolean?)
    local row = ui.row(look.pressable({ w = width, h = if wrap then nil else ROW_H, gap = 0,
        pad = if wrap then INSET else 0, radius = look.radius(8), hover = look.hover, onClick = command,
        ui.box{ w = if wrap then 0 else INSET, h = 1 },
        look.text{ text = text, size = 13, weight = "medium", maxWidth = width - 2 * INSET,
            lines = if wrap then 2 else 1 } }, 0.98))
    marks.actions[row] = width
    return row
end

function actions.notice(text: string, width: number)
    return look.text{ text = text, size = 13, color = "secondaryForeground", maxWidth = width }
end

return table.freeze(actions)
