-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- A panel's footer row ("Wi-Fi Settings…", "Open Calendar…"), for
-- lib/actions.luau and the Bluetooth and Wi-Fi panels. Like the footers of
-- macOS menu bar panels it is its text alone, with no symbol in front (the
-- text's ellipsis says it opens something), sized like the macOS 27 UI Kit's
-- menu row: 24 pt high, SF Pro Medium 13. Its text lines up with the panel's
-- other rows (their symbols sit 3 pt in), as macOS lines its footer up with
-- the header. A wrapped row grows to fit its second line. Each row is
-- recorded in marks.luau, so look.panel sets the footer apart.

local marks = require("./marks")

local footer = {}

local ROW_H, INSET = 24, 3

-- L: the look table (lib/look.luau), passed in since look requires this.
function footer.row(L, text: string, command: string, width: number, wrap: boolean?)
    local row = ui.row(L.pressable({ w = width, h = if wrap then nil else ROW_H, gap = 0,
        pad = if wrap then INSET else 0, radius = L.radius(8), hover = L.hover, onClick = command,
        ui.box{ w = if wrap then 0 else INSET, h = 1 },
        L.text{ text = text, size = 13, weight = "medium", maxWidth = width - 2 * INSET,
            lines = if wrap then 2 else 1 } }, 0.98))
    marks.actions[row] = width
    return row
end

return table.freeze(footer)
