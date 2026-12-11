--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Column map: the active workspace's scrolling strip in miniature, on a
-- glass tile. Each Niri column is a bar, left to right and wrapping every
-- few columns; windows stacked in a column split it, a tabbed column stays
-- whole. The focused column is accent-tinted. Click a column to focus it.
-- Hidden on Dwindle workspaces and below the minimum number of columns.
-- Settings (settings.luau): minColumns, perRow.
--
-- Side effect: to see columns it reads ctx.data.barWindowLayout, which
-- switches the bar data every widget shares to one item per column member
-- (context-data: "Workspace and bar snapshots"). With the column map on
-- the bar, the workspaces widget therefore shows each window of a stacked
-- Niri column instead of one icon per app. On a display whose active
-- workspace OmniWM reports as Dwindle (bar.layout, while Show Layout is on)
-- it does not ask, so that display keeps the ordinary icons.

local look = require("../lib/look")
local util = require("../lib/mullion/util")

local setting = util.setting

local CELL_HEIGHT = 18
local GAP = 2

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
    local byColumn: { [number]: { any } } = {}
    for _, item in workspace.windows do
        if item.column ~= nil and not item.floating then
            local list = byColumn[item.column] or {}
            list[#list + 1] = item
            byColumn[item.column] = list
        end
    end
    local result: { Column } = {}
    for index, items in byColumn do
        result[#result + 1] = { index = index, items = items }
    end
    table.sort(result, function(a: Column, b: Column) return a.index < b.index end)
    return result
end

local function cell(column: Column, w: number, cellHeight: number?)
    local cellH = cellHeight or CELL_HEIGHT
    local focused, tabbed, target = false, false, column.items[1]
    for _, item in column.items do
        focused = focused or item.focused
        if item.activeTab ~= nil then
            tabbed = true
            if item.activeTab then
                target = item
            end
        end
        if item.focused then
            target = item
        end
    end
    local fill = if focused then "accent" else "foreground/0.35"
    -- Focused column spans full height; unfocused columns recede slightly so
    -- focus is conveyed by height/shape as well as colour.
    local bodyHeight = if focused then cellH else cellH - 2
    -- Cap segments so every stacked pane stays at least 2 pt tall (even on slim
    -- horizontal bars); the tooltip still names every window.
    local maxSegments = math.max(1, math.min(7, math.floor((bodyHeight + 1) / 3)))
    local segments = if tabbed then 1 else math.min(#column.items, maxSegments)
    local names = {}
    for _, item in column.items do
        names[#names + 1] = item.name
    end
    local radius = math.min(1.5, w / 2)
    local props = look.pressable({ key = "column-" .. tostring(column.index), w = w, h = cellH, gap = 1,
        center = true, radius = 3, hover = look.controlHover, onClick = "window focus " .. target.id,
        help = string.format("Column %s: %s", tostring(column.index), table.concat(names, ", ")) })
    if tabbed and #column.items > 1 then
        -- Tabbed column: thin tab bar cap over the active pane.
        props[#props + 1] = ui.box{ w = w, h = 2, radius = 1, fill = if focused then "accent/0.65" else "foreground/0.55" }
        props[#props + 1] = ui.box{ w = w, h = bodyHeight - 3, radius = radius, fill = fill }
    else
        local h = (bodyHeight - (segments - 1)) / segments
        local segRadius = math.min(radius, h / 2)
        for _ = 1, segments do
            props[#props + 1] = ui.box{ w = w, h = h, radius = segRadius, fill = fill }
        end
    end
    return ui.column(props)
end

function render(ctx: Context)
    local list = columns(ctx)
    if #list < setting(ctx, "minColumns", 2) or #list == 0 then
        return ui.box{ w = 0, h = 0 }
    end
    if not look.isVertical(ctx) then
        local cellH = math.clamp(look.pillWidth(ctx) - 8, 12, CELL_HEIGHT)
        local colW = math.clamp(math.floor(cellH * 0.38), 4, 7)
        local row: { [any]: any } = { gap = GAP }
        for _, column in list do
            row[#row + 1] = cell(column, colW, cellH)
        end
        return look.bar(ctx, { fit = true, side = 5, gap = 0, help = string.format("%s columns", tostring(#list)),
            ui.row(row) })
    end
    local inner = look.pillWidth(ctx) - 8
    local maxPerRow = math.max(2, math.floor((inner + GAP) / (2 + GAP)))
    local perRow = math.clamp(setting(ctx, "perRow", 4), 2, math.min(6, maxPerRow))
    local w = math.max(2, math.floor((inner - (perRow - 1) * GAP) / perRow))
    local lines = {}
    for index, column in list do
        if (index - 1) % perRow == 0 then
            lines[#lines + 1] = { gap = GAP }
        end
        local line = lines[#lines]
        line[#line + 1] = cell(column, w)
    end
    local rows = { gap = 3 }
    for _, line in lines do
        rows[#rows + 1] = ui.row(line)
    end
    -- Equal 1 pt spacers top and bottom keep the tile symmetric while letting
    -- barButton size the capsule to the rows instead of fixed tileHeight.
    return look.bar(ctx, { gap = 0, help = string.format("%s columns", tostring(#list)),
        ui.box{ w = 1, h = 1 }, ui.column(rows), ui.box{ w = 1, h = 1 } })
end
