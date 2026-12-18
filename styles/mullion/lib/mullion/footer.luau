--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- A panel's footer row ("Wi-Fi Settings…", "Bluetooth Settings…"), for
-- lib/actions.luau and the Bluetooth and Wi-Fi panels. Like the footers of
-- macOS menu bar panels it is its text alone, with no symbol in front (the
-- text's ellipsis says it opens something), sized like the macOS 27 UI Kit's
-- menu row: 24 pt high, SF Pro Medium 13. Its text lines up flush with the
-- panel header and hairline above it; footer.layout (for look.panel) widens
-- extracted footer rows symmetrically into the panel's margin so hover
-- highlights have side padding without indenting the text.

local glass = require("./glass")

local footer = {}

-- Footer rows made this render, by node, with their width, so a panel can
-- draw one hairline above a run of them. Weak keys: they go with the render.
local rows = setmetatable({}, { __mode = "k" }) :: { [any]: number }

local ROW_H, WRAP_PAD_Y = 24, 4

-- L: the look table (lib/look.luau), passed in since look requires this.
-- command: what a click runs, an OmniWM command or a function.
function footer.row(L: any, text: string, command: any, width: number, wrap: boolean?)
    local label = L.text{ text = text, size = 13, weight = "medium", maxWidth = width,
        lines = if wrap then 2 else 1 }
    local content = if wrap
        then ui.column{ gap = 0, center = false,
            ui.box{ w = 1, h = WRAP_PAD_Y }, label, ui.box{ w = 1, h = WRAP_PAD_Y } }
        else label
    -- Leading and trailing spacers start at 0 so standalone rows fit `width`;
    -- footer.layout expands both into the panel's horizontal inset when extracting
    -- the footer so the text stays flush with the header while hover bleeds out.
    local row = ui.row(L.pressable({ w = width, h = if wrap then nil else ROW_H, gap = 0,
        pad = 0, radius = L.radius(8), hover = L.hover, onClick = command,
        ui.box{ w = 0, h = 1 },
        content,
        ui.box{ w = 0, h = 1 } }, glass.PRESS_ROW))
    rows[row] = width
    return row
end

-- Widens a footer row by `bleed` on each side, into the panel's margin, by
-- growing its leading and trailing spacers: its text stays where it was
-- while its hover highlight reaches out (footer.layout and footer.inline).
function footer.widen(row: any, bleed: number)
    local width = rows[row]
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

-- The hairlines separateActions drew, so footerOf can take one along.
local separators: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any

-- One hairline above each run of footer action rows (lib/actions.luau) that
-- follows other content, as macOS sets its settings rows apart.
local function separateActions(column: any, hairline: number, color: string)
    local index = 2
    while column[index] ~= nil do
        local width = rows[column[index]]
        if width and not rows[column[index - 1]] and not separators[column[index - 1]] then
            local line = ui.box{ w = width, h = hairline, fill = color }
            separators[line] = true
            table.insert(column, index, line)
            index += 1
        end
        index += 1
    end
end

local function separateIn(node: any, hairline: number, color: string, depth: number)
    separateActions(node, hairline, color)
    if depth <= 1 then
        return
    end
    for _, child in ipairs(node) do
        if type(child) == "table" and not rows[child] then
            separateIn(child, hairline, color, depth - 1)
        end
    end
end

-- Takes the run of footer rows that ends a panel, with its hairline, out of
-- the panel's last child chain (columns without their own padding or
-- scrolling, `depth` deep), and returns it; nil when the panel does not end
-- with one.
local function footerOf(node: any, depth: number): { any }?
    local last = node[#node]
    if type(last) ~= "table" then
        return nil
    end
    if not rows[last] then
        if depth <= 1 or (last.pad or 0) ~= 0 or last.scroll then
            return nil
        end
        return footerOf(last, depth - 1)
    end
    local first = #node
    while first > 1 and rows[node[first - 1]] do
        first -= 1
    end
    if first > 1 and separators[node[first - 1]] then
        first -= 1
    end
    local taken: { any } = {}
    for index = first, #node do
        taken[#taken + 1] = node[index]
    end
    for _ = first, #node do
        table.remove(node)
    end
    return taken
end

-- How far a footer row's highlight reaches into the panel's margin: as far
-- as every other clickable row's.
footer.BLEED = glass.ROW_BLEED

-- Sets apart and widens the footer rows of `column` (and of the columns in
-- it) where they are, for content that scrolls (Control Center's details):
-- they stay with it rather than move to the panel's edge. The scrolling
-- column clips, so it must leave footer.BLEED free on both sides of `column`.
function footer.inline(column: any, hairline: number, color: string)
    separateIn(column, hairline, color, 2)
    local function widenIn(node: any, depth: number)
        for index, child in ipairs(node) do
            local width = rows[child]
            if width then
                footer.widen(child, footer.BLEED)
                -- OmniWM offsets (dx) only a stack's children.
                child.align, child.dx = "leading", -footer.BLEED
                node[index] = ui.stack{ w = width, h = child.h, child }
            elseif depth > 1 and type(child) == "table" then
                widenIn(child, depth - 1)
            end
        end
    end
    widenIn(column, 2)
end

-- Space around a panel's footer, from the macOS 27 UI Kit's menus: 6 pt
-- under the last row and 5 pt between the hairline and the first.
local FOOTER_BOTTOM, FOOTER_GAP = 6, 5

-- Lays out a pop-up panel's props (look.panel, with its pad and gap set) in
-- place: a `hairline` thick line above each run of footer rows that follows
-- other content, and the footer that ends the panel set closer to its edge.
function footer.layout(props: any, hairline: number, color: string)
    separateIn(props, hairline, color, 3)
    -- A footer sits closer to the panel's edge than the content above
    -- it, as in macOS menus: the panel keeps FOOTER_BOTTOM padding, the
    -- content the rest of it.
    local taken = if props.pad > FOOTER_BOTTOM then footerOf(props, 3) else nil
    if not taken then
        return
    end
    local inset = props.pad - FOOTER_BOTTOM
    local bleed = math.min(footer.BLEED, inset)
    local body: { [any]: any } = { pad = inset, gap = props.gap, center = false }
    for index, child in ipairs(props) do
        body[index] = child
    end
    for index = #props, 1, -1 do
        props[index] = nil
    end
    -- Rows follow each other with no gap, as menu rows do; only the
    -- hairline keeps FOOTER_GAP from the first one. Footer rows widen
    -- symmetrically by `bleed` into the panel margin so their text
    -- lines up flush with the panel header and hairline while hover
    -- highlights still keep comfortable horizontal padding.
    local aligned: { [any]: any } = { gap = 0, center = false }
    for index, child in ipairs(taken) do
        if separators[child] then
            aligned[#aligned + 1] = ui.row{ gap = 0, center = false,
                ui.box{ w = inset, h = 1 }, child }
            if index == 1 then
                aligned[#aligned + 1] = ui.box{ w = 1, h = FOOTER_GAP }
            end
        else
            footer.widen(child, bleed)
            aligned[#aligned + 1] = ui.row{ gap = 0, center = false,
                ui.box{ w = inset - bleed, h = 1 }, child }
        end
    end
    props.pad, props.gap = FOOTER_BOTTOM, 0
    props[1] = ui.column(body)
    props[2] = ui.column(aligned)
end

return table.freeze(footer)
