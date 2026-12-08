-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Skin hooks for the workspaces and scratchpads on the vertical bar: one
-- tall glass capsule, the active workspace's glass sliding between groups,
-- SF Symbol or text labels, and the window icons, badges and floating
-- windows inside the groups. lib/look.luau passes them into skin().

local glass = require("./glass")
local util = require("./util")
-- Workspace labels by name; see lib/mullion/workspaces.luau to customize them.
local WORKSPACES = require("./workspaces")

local RADIUS = glass.RADIUS
local SELECTED, FOCUSED = glass.SELECTED, glass.FOCUSED
local SEL_SYMBOL, SEL_HINT = glass.SEL_SYMBOL, glass.SEL_HINT
local IDLE_SYMBOL, IDLE_HINT = glass.IDLE_SYMBOL, glass.IDLE_HINT
local SPRING = glass.SPRING
local inner, hairline, panel, paintGroup = glass.inner, glass.hairline, glass.panel, glass.paintGroup

-- The label for a workspace: its configured symbol, or else its name as text
-- (a number, or a name). nil keeps the default label.
local function workspaceLabel(name: string)
    local info = WORKSPACES[name]
    -- An entry needs a symbol (or text); anything else keeps the default label.
    if type(info) == "table" and (type(info.symbol) == "string" or type(info.text) == "string") then
        return info
    end
    if string.match(name, "^%d+$") then
        return { text = name }
    end
    -- Any other name as text: short ones in full at the label size, longer
    -- ones smaller and cut to the group's width (the tooltip has it all).
    if name ~= "" then
        return { text = name, long = utf8.len(name) ~= nil and utf8.len(name) > 3 }
    end
    return nil
end

-- How a symbol label shows its hint: "corner", "row" or "symbol" (hint in the tooltip only).
local MARKER = "row"

-- Trackpad points per workspace step; a mouse wheel notch is one step.
local SCROLL_POINTS = 30

-- Scrolling steps through this bar's own workspaces, in bar order, and
-- stops at either end. It names the target workspace, so it works on the
-- display under the pointer, not only the one with keyboard focus.
local function scrollWorkspaces(ctx, event)
    local steps = util.scrollSteps(ctx, "workspaceScroll", event, SCROLL_POINTS)
    if steps == 0 then
        return
    end
    local list = ctx.data.bar.workspaces
    local current
    for index, workspace in list do
        if workspace.focused then
            current = index
        end
    end
    if not current then
        return
    end
    -- Up (positive) goes to the previous workspace, down to the next.
    local target = list[math.clamp(current - steps, 1, #list)]
    if target and not target.focused then
        omniwm.run("switch-workspace " .. target.id)
    end
end

-- Whether a workspace's display has keyboard focus. The bar marks each
-- display's active workspace focused; ctx.data.workspaces marks only the one
-- that has keyboard focus. Worked out afresh wherever it is needed (both
-- callers get ctx), so it is never stale: OmniWM calls workspaceMarker only
-- for some workspaces (labels on, or no window icons), so state handed over
-- from it went stale with labels off.
local function displayHasFocus(ctx, workspace): boolean
    if not workspace.focused then
        return true
    end
    for _, entry in ctx.data.workspaces or {} do
        if entry.id == workspace.id and entry.focused then
            return true
        end
    end
    return false
end

-- How much smaller than its slot windowIcon draws the focused window.
local FOCUSED_SHRINK = 2

-- The active workspace's glass as one shape behind the groups, which glides
-- (and stretches a little) to the next active workspace instead of fading
-- out on one group and in on another. cells gives each group's length along
-- the bar; gap is the space between groups. Calmer than SPRING, as a jump
-- from the first workspace to the last crosses most of the bar.
local SLIDE = table.freeze({ response = 0.36, bounce = 0.14 })

local function slidingSelection(ctx, cells, pills, style, m)
    local offset, active, activeIndex, measured = 0, nil, nil, true
    for index, cell in cells do
        local length = cell.length
        if length then
            -- windowIcon draws a focused window 2 pt shorter than the slot
            -- OmniWM counted for it.
            for _, item in cell.workspace.windows do
                if item.focused and not m.compact then
                    length -= FOCUSED_SHRINK
                end
            end
        end
        if cell.workspace.focused then
            active = { start = offset, length = length, away = not displayHasFocus(ctx, cell.workspace) }
            activeIndex = index
        end
        if length == nil then
            measured = false
        else
            offset += length + pills.gap
        end
    end
    if not measured then
        active = nil
    end
    if not active then
        -- No lengths (or no active workspace here): the group carries the
        -- glass itself, without the slide.
        local pill = activeIndex and pills[activeIndex]
        if pill then
            paintGroup(pill, true, style)
        end
        return nil
    end
    -- The active workspace of a display without keyboard focus: a plain
    -- frost, so only one display shows the accent.
    local away = active.away
    return ui.box{ key = "selection", align = "top", dy = active.start, w = inner(m), h = active.length,
        radius = RADIUS, material = "glass", fill = if away then "foreground/0.14" else SELECTED,
        border = if away then nil else "foreground/0.28", borderWidth = if away then nil else hairline(style),
        animate = SLIDE, trail = true }
end

-- Background tabs: windows of a tabbed column other than its active tab, by
-- window ID. A column is tabbed when one of its windows is the active tab.
-- windowIcon gets no ctx, so workspaceMetrics, which runs first in the same
-- render, fills this from the bar's workspaces; rebuilt on every render.
-- Column members are only listed apart while a widget reads
-- barWindowLayout (widgets/columns); otherwise this stays empty.
local backgroundTab: { [string]: boolean } = {}

local function findBackgroundTabs(ctx)
    table.clear(backgroundTab)
    local bar = ctx.data.bar
    for _, workspace in (bar and bar.workspaces) or {} do
        local tabbed = {}
        for _, item in workspace.windows do
            if item.column ~= nil and item.activeTab then
                tabbed[item.column] = true
            end
        end
        for _, item in workspace.windows do
            if item.column ~= nil and tabbed[item.column] and not item.activeTab then
                backgroundTab[item.id] = true
            end
        end
    end
end

local hooks = {}

function hooks.workspaceGroup(ctx, pills, cells, style, m)
    if not m.vertical then
        return nil
    end
    pills.gap = 4
    -- Scroll over the panel to step through this display's workspaces:
    -- up for the previous one, down for the next.
    pills.onScroll = scrollWorkspaces
    local selection = slidingSelection(ctx, cells, pills, style, m)
    if not selection then
        return panel(pills, style)
    end
    local column = { onScroll = scrollWorkspaces,
        ui.stack{ align = "top", selection, ui.column(pills) } }
    return panel(column, style)
end

-- SF Symbols instead of emoji for workspace labels (HIG: sidebars use
-- familiar SF Symbols, tinted with the accent color when selected).
function hooks.workspaceMarker(ctx, workspace, style, m, occupied)
    if not style.vertical then
        return nil
    end
    local displayFocused = displayHasFocus(ctx, workspace)
    local info = workspaceLabel(workspace.name)
    if not info then
        return nil
    end
    -- Active workspace on a display without keyboard focus: grey, like a
    -- Finder selection in an inactive window, so blue means "keys go here".
    local soft = workspace.focused and not displayFocused
    -- Empty workspaces get a compact row so they take less room.
    local compact = not occupied and not workspace.focused
    local size = math.round(m.icon * (if compact then 0.5 else 0.7))
    -- A text colour chosen in Settings > Bar replaces the idle grey.
    local idle = if style.textColor ~= nil then "foreground" else IDLE_SYMBOL
    local color = if workspace.focused then SEL_SYMBOL else idle
    local hint = if workspace.focused and not soft then SEL_HINT
        elseif soft then "secondaryForeground" elseif style.textColor ~= nil then "foreground" else IDLE_HINT
    local weight = if workspace.focused then "semibold" else "medium"
    local h = if compact then math.round(m.icon * 0.55) else math.round(m.icon * 0.8)
    local help = omniwm.l10n("Focus workspace %@", workspace.name)
    if info.shortcut then
        help ..= " (" .. info.shortcut .. ")"
    end
    local frame = { w = inner(m), h = h, target = "workspace " .. workspace.id, help = help }
    if info.text then
        -- A number or a short name, sized like a symbol; a longer name
        -- smaller, cut to fit.
        frame[1] = ui.text{ text = info.text, weight = weight, color = color,
            size = if info.long then math.max(9, math.round(size * 0.6)) else size,
            maxWidth = inner(m) - 4 }
    elseif MARKER == "row" and info.hint then
        -- Symbol and hint side by side, centred together.
        frame[1] = ui.row{ gap = 2, center = true,
            ui.symbol{ name = info.symbol, size = size * 0.85, weight = weight, color = color },
            ui.text{ text = info.hint, size = if compact then 8 else 10, weight = "semibold", color = hint } }
    elseif MARKER == "corner" and info.hint then
        -- Symbol, with the hint tucked into the corner clear of it.
        frame[1] = ui.symbol{ name = info.symbol, size = size * 0.85, weight = weight, color = color, dx = -3 }
        frame[2] = ui.text{ text = info.hint, size = if compact then 7 else 8, weight = "bold",
            align = "topTrailing", dx = -1, dy = 0, color = hint }
    else
        frame[1] = ui.symbol{ name = info.symbol, size = size, weight = weight, color = color }
    end
    return ui.stack(frame)
end

-- No hairlines between the workspace label and its app icons.
function hooks.workspaceMetrics(ctx, style, _m)
    findBackgroundTabs(ctx)
    if style.vertical then
        -- "pills" pads each group 6 pt top and bottom, room for the focus
        -- zoom; focusCue skips its accent border (paintGroup draws the look).
        return { separator = false, indicator = "pills", focusCue = true }
    end
    return nil
end

function hooks.workspacePill(pill, workspace, style, m, occupied)
    if style.vertical then
        pill.w = inner(m)
    end
    -- On the vertical bar the active workspace's glass is the sliding
    -- selection behind the groups (slidingSelection), not the group's own.
    paintGroup(pill, workspace.focused and not style.vertical, style)
    pill.gap = 4
    -- Empty workspaces stay in place but recede.
    pill.opacity = if occupied or workspace.focused then 1 else 0.45
end

-- Scratchpads: same panel, group shape and symbol style as the workspaces.
function hooks.scratchpadGroup(_ctx, items, style, _m)
    if not style.vertical or #items == 0 then
        return nil -- no empty frame when nothing is in a scratchpad
    end
    items.gap = 4
    return panel(items, style)
end

function hooks.scratchpadPill(node, scratchpad, style, m)
    if not style.vertical then
        return
    end
    node.w = inner(m)
    paintGroup(node, scratchpad.revealed or scratchpad.focused, style)
end

function hooks.scratchpadLabel(scratchpad, style, m, _text, _width)
    if not style.vertical then
        return nil
    end
    local active = scratchpad.revealed or scratchpad.focused
    return ui.stack{ w = inner(m), h = math.round(m.icon * 0.8),
        ui.symbol{ name = "tray.fill", size = math.round(m.icon * 0.6),
            weight = if active then "semibold" else "medium",
            -- White on the blue tile when open, like the active workspace symbol.
            color = if active then SEL_SYMBOL else "secondaryForeground" } }
end

-- App badges (unread etc.) sit inside the icon's top-right corner like the
-- Dock, ringed in the glass capsule's dark tint so they read against any icon.
function hooks.notificationBadge(item, mode, m)
    local ring = "background"
    if mode == "dot" then
        local size = math.max(7, math.round(m.icon * 0.32))
        -- 2 pt in from the corner, so the dot stays inside the workspace tile.
        return ui.box{ align = "topTrailing", dx = -2, dy = 2, w = size, h = size, radius = size / 2, fill = "badge",
            border = ring, borderWidth = 1.5 }
    end
    local height = math.max(12, math.round(m.icon * 0.5))
    return ui.row{ align = "topTrailing", dy = -2, h = height, radius = height / 2, fill = "badge",
        border = ring, borderWidth = 1,
        ui.box{ w = 3, h = 1 },
        ui.text{ text = item.badge, size = 9, weight = "bold", color = "#FFFFFFFF", maxWidth = m.slot - 6 },
        ui.box{ w = 3, h = 1 } }
end

-- Window-count badge as a small grey capsule: it is information, not an
-- alert, so it stays neutral and leaves the accent to the active workspace.
function hooks.countBadge(text, m)
    local size = math.max(12, math.round(m.icon * 0.5))
    -- Bottom-right, so it never covers an app badge (top-right).
    return ui.row{ align = "bottomTrailing", dx = 1, dy = 1, h = size, radius = size / 2,
        fill = "secondaryForeground", border = "background", borderWidth = 1,
        ui.box{ w = 3, h = 1 },
        ui.text{ text = text, size = 9, weight = "bold", color = "background" },
        ui.box{ w = 3, h = 1 } }
end

-- Floating windows: a small, quiet marker instead of a full-size glyph and tray.
function hooks.floatingGroup(icons, style, m)
    if not style.vertical then
        return nil
    end
    local symbol = math.max(9, math.round(m.icon * 0.42))
    local group = { gap = 3, w = inner(m),
        ui.box{ w = 1, h = 2 },
        ui.symbol{ name = "macwindow.on.rectangle", size = symbol, w = symbol, h = symbol, weight = "regular",
            color = "mutedForeground", help = omniwm.l10n("Floating windows") } }
    for _, icon in ipairs(icons) do
        group[#group + 1] = icon
    end
    group[#group + 1] = ui.box{ w = 1, h = 2 }
    return ui.column(group), 4 + symbol + #icons * m.slot + (#icons + 2) * 3
end

-- Dock-like hover growth; the focused app sits on a grey selection tile,
-- 2 pt smaller than the slot so the focus zoom (1.1x) stays in the group.
-- Radius 8: 1 pt inside the 9 pt group corner, so the two stay concentric.
function hooks.windowIcon(icon, _glyph, item, style, m)
    icon.hoverScale = 1.14
    icon.hoverAnimate = SPRING
    -- No pressScale here: on this inner node it takes the click, so the
    -- slot's "window focus" never ran. OmniWM's slot has no press motion.
    icon.radius = 8
    if style.vertical and item.focused then
        icon.w = m.slot - FOCUSED_SHRINK
        icon.h = m.slot - FOCUSED_SHRINK
        icon.fill = FOCUSED
    end
    -- A tab behind the active one recedes, so a tabbed column reads apart
    -- from a stacked one; hovering brings it back, as clicking shows it.
    if backgroundTab[item.id] then
        icon.opacity = 0.55
        icon.hoverOpacity = 1
    end
end

return table.freeze(hooks)
