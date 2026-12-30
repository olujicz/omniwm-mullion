--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Column map: the active workspace's scrolling strip in miniature, on a
-- glass tile. Each Niri column is a bar, left to right and wrapping every
-- few columns; windows stacked in a column split it, a tabbed column stays
-- whole. The focused column is accent-tinted; in a stacked one, only the
-- focused window's pane is. Click a column to focus it; right-click for
-- when OmniWM centers the focused column (CENTERING).
-- Hidden on Dwindle workspaces and below the minimum number of columns.
-- Settings (settings.luau): minColumns, perRow.
--
-- Side effect: to see columns it reads ctx.data.barWindowLayout, which
-- switches the bar data every widget shares to one item per column member
-- (context-data: "Workspace and bar snapshots"). With the column map on
-- the bar, the workspaces widget therefore shows each window of a stacked
-- Niri column instead of one icon per app. On a display whose active
-- workspace OmniWM reports as Dwindle (bar.layout, while "The layout" is on)
-- it does not ask, so that display keeps the ordinary icons.

local look = require("../lib/look")
local parts = require("../lib/mullion/parts")
local util = require("../lib/mullion/util")

local setting = util.setting

-- Each column is a pane BAR wide on a hit area BAR + SPACE wide; rows
-- of columns sit ROW_GAP apart. A row of columns is HEIGHT of the tile's
-- width tall, a symbol's height, so the tile is a round glass button like
-- the bar's other one-symbol tiles; more rows make it a taller capsule.
local BAR, SPACE, ROW_GAP = 6, 2, 4
-- Panes are small windows: wide, with window corners, and outlined when
-- idle. Two filled round-ended bars read as a pause glyph, right below the
-- paused Now Playing orb.
local PANE_RADIUS = 2
local HEIGHT, ROWS_HEIGHT = 0.36, 0.3
-- How far a row's corners stay inside the round tile's rim.
local RIM_CLEARANCE = 2
-- Unfocused columns, and the other windows of the focused stacked column.
-- Idle outlines keep 3:1 on a capsule over a white wallpaper.
local IDLE, STACKED = "foreground/0.56", "accent/0.4"

-- One window pane: filled in accent, outlined when idle.
local function pane(w: number, h: number, color: string): Element
    local radius = math.min(PANE_RADIUS, h / 2)
    if color == IDLE then
        return ui.box { w = w, h = h, radius = radius, border = IDLE, borderWidth = 1 }
    end
    return ui.box { w = w, h = h, radius = radius, fill = color }
end

-- OmniWM's global Center Focused Column setting (set-center-focused-column,
-- OmniWM 0.9.6). A display with its own override keeps it. Widgets
-- cannot read the setting, so no choice is checked.
local CENTERING = table.freeze({
    { mode = "never", title = "Never Center Focused Column" },
    { mode = "always", title = "Always Center Focused Column" },
    { mode = "on-overflow", title = "Center Focused Column on Overflow" },
})
local HELP = "%s columns. Right-click to choose when the focused one is centered"

-- A column of the focused workspace: its index and its windows.
type Column = { index: number, items: { any } }

-- The focused workspace's tiled windows, grouped by column in order.
-- Reading barWindowLayout asks OmniWM for one item per column member (not
-- one per app), each with its column; until it is true, there is no map.
local function columns(ctx: Context): { Column }
    local bar = ctx.data.bar
    -- Dwindle has no columns: do not switch the shared bar data for nothing.
    if bar and bar.layout == "dwindle" then
        return {}
    end
    if ctx.data.barWindowLayout ~= true then
        return {}
    end
    local workspace
    for _, entry in (bar and bar.workspaces) or {} do
        if entry.focused then
            workspace = entry
            break
        end
    end
    if not workspace then
        return {}
    end
    -- OmniWM numbers only the windows that share a column (stacked or
    -- tabbed). The rest come without a number, each alone in its column, in
    -- layout order: such a window is the column after the one before it.
    -- With Deduplicate App Icons on, OmniWM merges an app's lone windows
    -- into one item, so their columns show as one.
    local result: { Column } = {}
    local last, numbered = 0, false
    for _, item in workspace.windows do
        if not item.floating then
            local column = result[#result]
            if item.column ~= nil and numbered and column.index == item.column then
                column.items[#column.items + 1] = item
            else
                local index = item.column or last + 1
                result[#result + 1] = { index = index, items = { item } }
                last, numbered = index, item.column ~= nil
            end
        end
    end
    return result
end

local function cell(column: Column, w: number, cellH: number)
    local focused, tabbed, target = false, false, column.items[1]
    for _, item in column.items do
        focused = focused or item.focused
        -- OmniWM sends activeTab for every column member, false in a
        -- stacked column; only a tabbed column has a true one.
        if item.activeTab == true then
            tabbed = true
            target = item
        end
        if item.focused then
            target = item
        end
    end
    local fill = if focused then "accent" else IDLE
    -- Cap segments so every stacked pane stays at least 3 pt tall; the
    -- tooltip still names every window.
    local maxSegments = math.max(1, math.min(6, math.floor((cellH + 1.5) / 4.5)))
    local segments = if tabbed then 1 else math.min(#column.items, maxSegments)
    local names = {}
    for _, item in column.items do
        names[#names + 1] = item.name
    end
    local props = look.pressable({
        key = "column-" .. tostring(column.index),
        w = w + SPACE,
        h = cellH,
        gap = 1.5,
        center = true,
        radius = (w + SPACE) / 2,
        hover = look.controlHover,
        -- The pane covers nearly all of its cell, hiding the hover fill: the
        -- pointed-at column lifts instead.
        hoverScale = 1.15,
        onClick = "window focus " .. target.id,
        onRightClick = ui.popout,
        help = string.format("Column %s: %s", tostring(column.index), table.concat(names, ", ")),
    })
    if tabbed and #column.items > 1 then
        -- Tabbed column: a thin tab bar over the active pane.
        props[#props + 1] = ui.box { w = w, h = 2, radius = 1, fill = if focused then STACKED else IDLE }
        props[#props + 1] = pane(w, cellH - 3.5, fill)
    else
        local h = (cellH - (segments - 1) * 1.5) / segments
        -- In the focused stacked column only the focused window's pane is
        -- accent; its siblings stay a softer accent. Past the segment cap,
        -- the last segment stands for the windows below it.
        local focusedSegment = 0
        if focused and segments > 1 then
            for index, item in column.items do
                if item.focused then
                    focusedSegment = math.min(index, segments)
                    break
                end
            end
        end
        for segment = 1, segments do
            local segmentFill = if focusedSegment == 0
                then fill
                elseif segment == focusedSegment then "accent"
                else STACKED
            props[#props + 1] = pane(w, h, segmentFill)
        end
    end
    return ui.column(props)
end

function render(ctx: Context)
    local list = columns(ctx)
    if #list < setting(ctx, "minColumns", 2) or #list == 0 then
        return ui.box { w = 0, h = 0 }
    end
    local size = look.pillWidth(ctx)
    local help = string.format(HELP, tostring(#list))
    -- The margin a lone row of columns leaves above and below it: the same
    -- around more rows, or along a horizontal bar.
    local cellH = math.round(size * HEIGHT)
    local margin = size - cellH
    if not look.isVertical(ctx) then
        local row: { [any]: any } = { gap = 0 }
        for _, column in list do
            row[#row + 1] = cell(column, BAR, cellH)
        end
        return look.bar(
            ctx,
            { w = math.max(size, #list * (BAR + SPACE) + margin), help = help, onRightClick = ui.popout, ui.row(row) }
        )
    end
    -- As many columns to a row as fit in the round tile, up to perRow: the
    -- lone row's corners stay RIM_CLEARANCE inside the circle. A wrapped
    -- row's top sits as far from the capsule's end, so the same count fits.
    local reach = size / 2 - RIM_CLEARANCE
    local chord = 2 * math.sqrt(math.max(0, reach * reach - (cellH / 2) ^ 2))
    local fit = math.max(2, math.floor((chord + SPACE) / (BAR + SPACE)))
    local perRow = math.clamp(setting(ctx, "perRow", 4), 2, math.min(6, fit))
    if #list > perRow then
        cellH = math.round(size * ROWS_HEIGHT)
    end
    local lines: { { [any]: any } } = {}
    for index, column in list do
        if (index - 1) % perRow == 0 then
            lines[#lines + 1] = { gap = 0 }
        end
        local line = lines[#lines]
        line[#line + 1] = cell(column, BAR, cellH)
    end
    -- Pad the last row so it starts at the left like the rows above: a
    -- centred short row put a column under one it doesn't follow.
    local tail = lines[#lines]
    for _ = #tail + 1, if #lines > 1 then perRow else 0 do
        tail[#tail + 1] = ui.box {
            key = "column-pad-" .. tostring(#tail + 1),
            w = BAR + SPACE,
            h = cellH,
            decorative = true,
        }
    end
    local rows: { [any]: any } = { gap = ROW_GAP }
    for _, line in lines do
        rows[#rows + 1] = ui.row(line)
    end
    local h = math.max(size, #lines * cellH + (#lines - 1) * ROW_GAP + margin)
    return look.bar(ctx, { h = h, help = help, onRightClick = ui.popout, ui.column(rows) })
end

-- The right-click menu: when to center the focused column.
function popout(ctx: Context)
    local items = {}
    for _, choice in CENTERING do
        items[#items + 1] = {
            key = "center-" .. choice.mode,
            title = choice.title,
            onClick = "set-center-focused-column " .. choice.mode,
        }
    end
    return parts.menu(ctx, items)
end
