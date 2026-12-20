--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- The pieces every pop-up panel repeats, so they keep one size and spacing
-- everywhere; look.luau hands them out as look.panelTitle,
-- look.sectionLabel and look.listRow:
-- * a panel's title, with its status on the right ("Bluetooth … On");
-- * a section's grey label ("Output", "Network", a calendar day);
-- * a list row: a round badge, a name (and a line under it), and whatever
--   sits on the right (Bluetooth devices, Wi-Fi networks, sound outputs);
-- * a permission prompt ("Allow Bluetooth access to list devices").
-- The panel's footer rows are in footer.luau.

local glass = require("./glass")
-- The finished look (glass.look): lib/look.luau requires this file, so
-- it cannot be required back.
local L = glass.look

local parts = {}

-- Room the status text on a title's right may take.
local STATUS_ROOM = 80

-- Titles and section labels use the kit's menu Header weight (Bold 13), as
-- in macOS 27's own Bluetooth, Wi-Fi and Sound menus.
function parts.panelTitle(text: string, width: number, status: string?)
    if not status then
        return L.text { text = text, size = 13, weight = "bold", maxWidth = width }
    end
    return ui.row {
        w = width,
        gap = 8,
        L.text { text = text, size = 13, weight = "bold", grow = 1, maxWidth = width - STATUS_ROOM - 8 },
        L.text { text = status, size = 12, color = "secondaryForeground", maxWidth = STATUS_ROOM },
    }
end

function parts.sectionLabel(text: string, width: number?, grow: number?)
    return L.text {
        text = text,
        size = 13,
        weight = "bold",
        color = "secondaryForeground",
        maxWidth = width,
        grow = grow,
    }
end

-- The badge's width and the gap after it, taken off the name's room.
local BADGE_ROOM = 42

export type ListRow = {
    w: number,
    badge: any,
    title: string,
    -- The row in use (the default output, a connected device); its badge
    -- shows it, and every name is Medium 13 as in the kit's menus.
    selected: boolean?,
    subtitle: string?,
    subtitleLines: number?,
    -- Elements on the right, and the width they take from the name.
    trailing: { any }?,
    reserve: number?,
    key: string?,
    help: string?,
    -- A command, or a handler (noise-control.luau runs a Flex command).
    onClick: (string | (any) -> ())?,
    -- Below 1 dims the row (Wi-Fi's other networks while one joins).
    opacity: number?,
    -- The subtitle's colour, "secondaryForeground" by default ("error" when
    -- joining a network failed).
    subtitleColor: string?,
}

function parts.listRow(ctx: Context, props: ListRow)
    local room = math.max(1, props.w - BADGE_ROOM - (props.reserve or 0))
    local name = L.text {
        text = props.title,
        size = 13,
        grow = if props.subtitle then nil else 1,
        weight = "medium",
        color = "foreground",
        maxWidth = room,
    }
    local help = props.help
    if help == nil and glass.textWidth(ctx, props.title, 13, "medium") > room then
        help = props.title
    end
    -- The row reaches PAD into the panel's margin on both sides, so its
    -- badge lines up with the section labels and its highlight still has room.
    local row: { [any]: any } = {
        key = props.key,
        w = props.w + 2 * glass.ROW_BLEED,
        gap = 10,
        pad = glass.ROW_BLEED,
        radius = glass.RADIUS.row,
        opacity = props.opacity,
        props.badge,
    }
    if props.subtitle then
        row[#row + 1] = ui.column {
            gap = 1,
            grow = 1,
            center = false,
            name,
            L.text {
                text = props.subtitle,
                size = 11,
                color = props.subtitleColor or "secondaryForeground",
                maxWidth = room,
                lines = props.subtitleLines,
            },
        }
    else
        row[#row + 1] = name
    end
    for _, element in props.trailing or {} do
        row[#row + 1] = element
    end
    -- OmniWM offsets (dx) only a stack's children.
    row.align, row.dx = "leading", -glass.ROW_BLEED
    if props.onClick then
        row.hover, row.onClick = glass.HOVER, props.onClick
        glass.pressable(row, glass.PRESS_ROW)
    end
    return ui.stack { w = props.w, help = help, ui.row(row) }
end

-- The lock and the gap after it, taken off the prompt's text.
local PROMPT_ROOM = 23

-- A row asking for a permission OmniWM lacks, run by command when clicked:
-- an accent lock (or symbol) and up to two lines of text. Like listRow it
-- reaches glass.ROW_BLEED into the margin, so the lock sits on the panel's
-- text edge (it sat 6 pt in), and its text is a row title's 13 pt.
function parts.promptRow(text: string, command: string, width: number, symbol: string?)
    return glass.bleed(
        glass.pressable({
            gap = 8,
            pad = glass.ROW_BLEED,
            radius = glass.RADIUS.row,
            hover = glass.HOVER,
            onClick = command,
            L.glyph { name = symbol or "lock.fill", w = 15, h = 15, color = "accent" },
            L.text { text = text, size = 13, grow = 1, maxWidth = width - PROMPT_ROOM, lines = 2 },
        }, glass.PRESS_ROW),
        width
    )
end

return table.freeze(parts)
