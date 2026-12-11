-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- A panel's footer row ("Wi-Fi Settings…", "Bluetooth Settings…"), for
-- lib/actions.luau and the Bluetooth and Wi-Fi panels. Like the footers of
-- macOS menu bar panels it is its text alone, with no symbol in front (the
-- text's ellipsis says it opens something), sized like the macOS 27 UI Kit's
-- menu row: 24 pt high, SF Pro Medium 13. Its text lines up flush with the
-- panel header and hairline above it; look.panel widens extracted footer rows
-- symmetrically into the panel's margin so hover highlights have side padding
-- without indenting the text. Each row is recorded in marks.luau.

local marks = require("./marks")

local footer = {}

local ROW_H, WRAP_PAD_Y = 24, 4

-- L: the look table (lib/look.luau), passed in since look requires this.
function footer.row(L, text: string, command: string, width: number, wrap: boolean?)
    local label = L.text{ text = text, size = 13, weight = "medium", maxWidth = width,
        lines = if wrap then 2 else 1 }
    local content = if wrap
        then ui.column{ gap = 0, center = false,
            ui.box{ w = 1, h = WRAP_PAD_Y }, label, ui.box{ w = 1, h = WRAP_PAD_Y } }
        else label
    -- Leading and trailing spacers start at 0 so standalone rows fit `width`;
    -- look.panel expands both into the panel's horizontal inset when extracting
    -- the footer so the text stays flush with the header while hover bleeds out.
    local row = ui.row(L.pressable({ w = width, h = if wrap then nil else ROW_H, gap = 0,
        pad = 0, radius = L.radius(8), hover = L.hover, onClick = command,
        ui.box{ w = 0, h = 1 },
        content,
        ui.box{ w = 0, h = 1 } }, 0.98))
    marks.actions[row] = width
    return row
end

-- Widens a footer row by `bleed` on each side, into the panel's margin, by
-- growing its leading and trailing spacers: its text stays where it was
-- while its hover highlight reaches out (look.panel, for a panel's footer).
function footer.widen(row, bleed: number)
    local width = marks.actions[row]
    if not width or bleed <= 0 or type(row.w) ~= "number" then
        return
    end
    row.w = width + 2 * bleed
    if type(row[1]) == "table" and type(row[1].w) == "number" then
        row[1].w = bleed
    end
    if type(row[3]) == "table" and type(row[3].w) == "number" then
        row[3].w = bleed
    end
end

return table.freeze(footer)
