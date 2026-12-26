--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- The pieces every pop-up panel repeats, so they keep one size and spacing
-- everywhere; look.luau hands them out as look.panelTitle,
-- look.sectionLabel and look.listRow:
-- * the bold 13 pt text of titles (look.headline), and a panel's title with
--   its status on the right ("Bluetooth … On");
-- * a section's grey label ("Output", "Network", a calendar day);
-- * a list row: a round badge, a name (and a line under it), and whatever
--   sits on the right (Bluetooth devices, Wi-Fi networks, sound outputs);
-- * a permission prompt ("Allow Bluetooth access to list devices");
-- * the settings commands and permission prompts several panels offer
--   (parts.ACTIONS), and an on/off button's tooltip (parts.switchHelp);
-- * a note where a list or control would be ("Not Connected", "Unavailable"), and a warning line;
-- * the round header button, the push button and the disclosure chevron.
-- The panel's footer rows are in footer.luau, sliders in controls-ui.luau.

local glass = require("./glass")
-- The finished look (glass.look): lib/look.luau requires this file, so
-- it cannot be required back.
local L = glass.look

local parts = {}

-- Room the status text on a title's right may take.
local STATUS_ROOM = 80

-- Titles and section labels use the kit's menu Header weight (Bold 13), as
-- in macOS 27's own Bluetooth, Wi-Fi and Sound menus. `props` are look.text's.
function parts.headline(props: any)
    props.size = 13
    props.weight = "bold"
    return L.text(props)
end

function parts.panelTitle(text: string, width: number, status: string?)
    if not status then
        return parts.headline { text = text, maxWidth = width }
    end
    return ui.row {
        w = width,
        gap = 8,
        parts.headline { text = text, grow = 1, maxWidth = width - STATUS_ROOM - 8 },
        L.text { text = status, size = 12, color = "secondaryForeground", maxWidth = STATUS_ROOM },
    }
end

function parts.sectionLabel(text: string, width: number?, grow: number?)
    return parts.headline {
        text = text,
        color = "secondaryForeground",
        maxWidth = width,
        grow = grow,
    }
end

-- What more than one panel offers, in the same words: a settings row's text
-- and command, and the prompt that asks for Bluetooth access.
parts.ACTIONS = table.freeze({
    wifiSettings = table.freeze({ text = "Wi-Fi Settings…", command = "wifi settings" }),
    bluetoothSettings = table.freeze({ text = "Bluetooth Settings…", command = "bluetooth settings" }),
    bluetoothAccess = table.freeze({
        text = "Allow Bluetooth access to list devices",
        command = "bluetooth authorize",
    }),
})

-- The tooltip of a button that turns `name` on and off: its state, or a
-- longer one ("Until 22:30"), then what a click does.
function parts.switchHelp(name: string, on: boolean, state: string?): string
    return name .. ": " .. (state or if on then "On" else "Off") .. ". Click to turn " .. (if on then "off" else "on")
end

-- What a panel says where a list or a control would be: "Not Connected",
-- "Unavailable", "Loading…".
function parts.note(text: string, width: number?, lines: number?)
    return L.text { text = text, size = 13, color = "secondaryForeground", maxWidth = width, lines = lines }
end

-- What a panel says when something failed or its data is old.
function parts.warning(text: string, width: number)
    return ui.row {
        w = width,
        gap = 6,
        L.glyph { name = "exclamationmark.triangle.fill", size = 11, color = "warning" },
        L.caption { text = text, maxWidth = width - 20, lines = 2 },
    }
end

-- The chevron at the end of a row that opens something.
function parts.chevron()
    return L.glyph {
        name = "chevron.right",
        size = 10,
        weight = "semibold",
        w = 12,
        h = 12,
        color = "secondaryForeground",
    }
end

-- The round button in a header (glass.HEADER_H): a 10 pt symbol on a faint
-- disc. Without an action it is disabled and dims. props adds its key and help.
function parts.headerButton(symbol: string, action: any, props: { [any]: any })
    props.size = 10
    L.smallButton(glass.circle(glass.HEADER_H, props))
    if action == nil then
        props.opacity, props.hover, props.pressFill = 0.5, nil, nil
    end
    return L.button(symbol, action, props)
end

export type PushButton = {
    label: string,
    onClick: (string | (any, any) -> ())?,
    key: string?,
    help: string?,
    symbol: string?,
    -- As wide as its label without a width; 24 pt high without a height.
    w: number?,
    h: number?,
    -- The one default action: solid accent.
    primary: boolean?,
    -- A fill and ink for a state of its own (Copied, Failed).
    fill: string?,
    ink: string?,
    -- Dimmed and dead when false.
    enabled: boolean?,
}

-- Between a push button's ends and its symbol and label.
local PUSH_PAD, PUSH_GAP = 8, 4

-- A capsule with a label: the kit's Regular push button, 24 pt high and SF
-- Pro Medium 13.
function parts.pushButton(props: PushButton)
    local h = props.h or 24
    local ink = props.ink or (if props.primary then "accentForeground" else nil)
    local symbolW = if props.symbol then 14 else 0
    local function side()
        return if props.w then ui.box { grow = 1, h = 1 } else ui.box { w = PUSH_PAD, h = 1 }
    end
    local row: { [any]: any } = {
        key = props.key,
        w = props.w,
        h = h,
        gap = PUSH_GAP,
        radius = h / 2,
        fill = props.fill or (if props.primary then "accent" else glass.FILL.strong),
        help = props.help,
        side(),
    }
    if props.symbol then
        row[#row + 1] = L.glyph { name = props.symbol, size = 11, weight = "semibold", color = ink }
    end
    row[#row + 1] = L.rowTitle {
        text = props.label,
        color = ink,
        maxWidth = if props.w then props.w - 2 * PUSH_PAD - symbolW else nil,
    }
    row[#row + 1] = side()
    if props.enabled == false then
        row.opacity = 0.4
        return ui.row(row)
    end
    row.onClick = props.onClick
    return ui.row(glass.pressable(glass.raised(row), glass.PRESS_BUTTON))
end

-- The badge's width and the gap after it, taken off the name's room.
parts.BADGE_ROOM = 42

export type ListRow = {
    w: number,
    badge: any,
    title: string,
    -- The row in use (the default output, a connected device); its badge
    -- shows it, and every name is Medium 13 as in the kit's menus.
    selected: boolean?,
    subtitle: string?,
    subtitleLines: number?,
    -- A state between the two ("Not installed"), in its own colour.
    status: { text: string, color: string }?,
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
    -- Keeps the badge and the trailing elements level with the title when
    -- the lines under it wrap.
    top: boolean?,
}

function parts.listRow(ctx: Context, props: ListRow)
    local room = math.max(1, props.w - parts.BADGE_ROOM - (props.reserve or 0))
    local name = L.text {
        text = props.title,
        size = 13,
        grow = if props.subtitle or props.status then nil else 1,
        weight = "medium",
        color = "foreground",
        maxWidth = room,
    }
    local help = props.help
    if help == nil and glass.textWidth(ctx, props.title, 13, "medium") > room then
        help = props.title
    end
    -- glass.bleed lines the badge up with the section labels and leaves the
    -- highlight its room.
    local row: { [any]: any } = {
        key = props.key,
        gap = 10,
        pad = glass.ROW_BLEED,
        radius = glass.RADIUS.row,
        opacity = props.opacity,
        center = if props.top then false else nil,
        props.badge,
    }
    if props.subtitle or props.status then
        local lines: { [any]: any } = { gap = 1, grow = 1, center = false, name }
        if props.status then
            lines[#lines + 1] = L.text {
                text = props.status.text,
                size = 11,
                weight = "medium",
                color = props.status.color,
                maxWidth = room,
            }
        end
        if props.subtitle then
            lines[#lines + 1] = L.caption {
                text = props.subtitle,
                color = props.subtitleColor,
                maxWidth = room,
                lines = props.subtitleLines,
            }
        end
        row[#row + 1] = ui.column(lines)
    else
        row[#row + 1] = name
    end
    for _, element in props.trailing or {} do
        row[#row + 1] = element
    end
    if props.onClick then
        row.hover, row.onClick = glass.HOVER, props.onClick
        glass.pressable(row, glass.PRESS_ROW)
    end
    local node = glass.bleed(row, props.w)
    node.help = help
    return node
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
