-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Skin hooks for the workspaces and scratchpads on the vertical bar: one
-- tall glass capsule, the active workspace's selection lens sliding between
-- groups, SF Symbol or text labels, and the window icons, badges and floating
-- windows inside the groups. lib/look.luau passes them into skin().

local glass = require("./glass")
local util = require("./util")
-- Workspace labels by name; see lib/mullion/workspaces.luau to customize them.
local WORKSPACES = require("./workspaces")

local RADIUS = glass.RADIUS
-- The vertical bar's selection: the symbol in accent on a light accent lens.
local SEL_SYMBOL, SEL_HINT = glass.SIDEBAR_SYMBOL, glass.SIDEBAR_SYMBOL
local IDLE_SYMBOL, IDLE_HINT = glass.IDLE_SYMBOL, glass.IDLE_HINT
local inner, panel, paintGroup = glass.inner, glass.panel, glass.paintGroup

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
local MARKER = "symbol"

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

-- The active workspace's lens as one shape behind the groups, which glides
-- (and stretches a little) to the next active workspace instead of fading
-- out on one group and in on another. cells gives each group's length along
-- the bar; gap is the space between groups.
local SLIDE = table.freeze({ response = 0.28, bounce = 0.10 })

local function slidingSelection(ctx, cells, pills, m)
    local offset, active, activeIndex, activeAway, measured = 0, nil, nil, false, true
    for index, cell in cells do
        local length = cell.length
        if cell.workspace.focused then
            activeAway = not displayHasFocus(ctx, cell.workspace)
            active = { start = offset, length = length, away = activeAway }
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
        -- selection fill itself, without the slide, keeping the unfocused
        -- display's grey fill so secondary monitors do not flash accent blue.
        local pill = activeIndex and pills[activeIndex]
        if pill then
            paintGroup(pill, true, activeAway, ctx, true)
        end
        return nil
    end
    -- The same neutral lens on every display; the symbol inside turns grey
    -- where keys don't go (workspaceMarker), so only one display shows accent.
    return ui.box{ key = "selection", align = "top", dy = active.start, w = inner(m), h = active.length,
        radius = RADIUS, fill = glass.sidebarSelectionFill(ctx),
        animate = SLIDE, trail = true,
        -- Only paint: the pointer goes through to the workspace under it.
        decorative = true }
end

-- Background tabs: windows of a tabbed column other than its active tab, by
-- window ID. A column is tabbed when one of its windows is the active tab.
-- windowIcon gets no ctx, so workspaceMetrics, which runs first in the same
-- render, fills this from the bar's workspaces; rebuilt on every render.
-- Column members are only listed apart while a widget reads
-- barWindowLayout (widgets/columns); otherwise this stays empty.
local backgroundTab: { [string]: boolean } = {}
local currentCtx: any = nil
local currentDisplayFocused: boolean = true

local function findBackgroundTabs(ctx)
    currentCtx = ctx
    currentDisplayFocused = true
    table.clear(backgroundTab)
    local bar = ctx.data.bar
    for _, workspace in (bar and bar.workspaces) or {} do
        if workspace.focused then
            currentDisplayFocused = displayHasFocus(ctx, workspace)
        end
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

function hooks.workspaceGroup(ctx, pills, cells, _style, m)
    if not m.vertical then
        return nil
    end
    pills.gap = 4
    -- Scroll over the panel to step through this display's workspaces:
    -- up for the previous one, down for the next.
    pills.onScroll = scrollWorkspaces
    local selection = slidingSelection(ctx, cells, pills, m)
    if not selection then
        return panel(pills, ctx)
    end
    local column = { onScroll = scrollWorkspaces,
        ui.stack{ align = "top", selection, ui.column(pills) } }
    return panel(column, ctx)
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
    local color = if workspace.focused and not soft then SEL_SYMBOL elseif soft then "foreground" else idle
    -- Symbols in accent on every row of the display with keyboard focus, as
    -- the macOS 27 UI Kit colours a sidebar's symbols in the active window
    -- (text labels stay monochrome, like the kit's row titles). The other
    -- displays keep grey symbols, like an inactive window's sidebar.
    local symbolColor = if not workspace.focused and currentDisplayFocused and style.textColor == nil
        then SEL_SYMBOL else color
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
        -- Symbol and hint side by side, centred together; shrink slightly
        -- for multi-character hints or a slim bar so both fit inside inner(m).
        local multi = (utf8.len(info.hint) or #info.hint) > 1
        local symScale = if multi then 0.72 else 0.82
        local hintSize = if compact then 8 elseif multi or inner(m) < 30 then 9 else 10
        frame[1] = ui.row{ gap = if multi then 1 else 2, center = true,
            ui.symbol{ name = info.symbol, size = size * symScale, weight = weight, color = symbolColor },
            ui.text{ text = info.hint, size = hintSize, weight = "semibold", color = hint,
                maxWidth = math.max(8, inner(m) - math.round(size * symScale) - 4) } }
    elseif MARKER == "corner" and info.hint then
        -- Symbol, with the hint tucked into the corner clear of it.
        frame[1] = ui.symbol{ name = info.symbol, size = size * 0.85, weight = weight, color = symbolColor, dx = -3 }
        frame[2] = ui.text{ text = info.hint, size = if compact then 7 else 8, weight = "bold",
            align = "topTrailing", dx = -1, dy = 0, color = hint }
    else
        frame[1] = ui.symbol{ name = info.symbol, size = size, weight = weight, color = symbolColor }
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
    -- On the vertical bar the active workspace's selection lens is the sliding
    -- box behind the groups (slidingSelection), not the group's own.
    paintGroup(pill, workspace.focused and not style.vertical, false, currentCtx)
    pill.gap = 4
    -- Empty workspaces stay in place but recede, brightening on hover.
    pill.opacity = if occupied or workspace.focused then 1 else 0.45
    pill.hoverOpacity = 1
end

-- Scratchpads: same panel, group shape, spacing and icon hover as workspaces.
function hooks.scratchpadMetrics(ctx, style, m)
    currentCtx = ctx
    if style.vertical then
        -- Match workspaces' slot sizing and padding; focusCue suppresses
        -- OmniWM's accent outline border so paintGroup owns the selection look.
        return { slot = m.icon + 4, edge = 6, gap = 4, focusCue = true }
    end
    return nil
end

function hooks.scratchpadGroup(ctx, items, style, _m)
    if not style.vertical or #items == 0 then
        return nil -- no empty frame when nothing is in a scratchpad
    end
    items.gap = 4
    return panel(items, ctx)
end

function hooks.scratchpadPill(node, scratchpad, style, m)
    if not style.vertical then
        return
    end
    node.w = inner(m)
    paintGroup(node, scratchpad.revealed or scratchpad.focused, false, currentCtx, true)
end

-- App icons keep still under the pointer, like the Dock without
-- magnification (the macOS 27 UI Kit's Dock and toolbars have no hover state).
function hooks.scratchpadIcon(slot, _glyph, _member, _scratchpad, _style, _m)
    slot.radius = 7
end

function hooks.scratchpadLabel(scratchpad, style, m, _text, _width)
    if not style.vertical then
        return nil
    end
    local active = scratchpad.revealed or scratchpad.focused
    return ui.stack{ w = inner(m), h = math.round(m.icon * 0.8),
        ui.symbol{ name = "tray.fill", size = math.round(m.icon * 0.6),
            weight = if active then "semibold" else "medium",
            -- Accent on the light lens when open, like the active workspace symbol.
            color = if active or currentDisplayFocused then SEL_SYMBOL else IDLE_SYMBOL } }
end

function hooks.scratchpadCount(text, scratchpad, _style, m)
    local active = scratchpad.revealed or scratchpad.focused
    local size = math.max(13, math.round(m.icon * 0.52))
    local textSize = if size >= 14 then 10 else 9
    return ui.stack{ h = size, radius = size / 2,
        fill = if active then "accent/0.18" else "foreground/0.12",
        ui.box{ w = size, h = 1 },
        ui.row{
            ui.box{ w = 3, h = 1 },
            ui.text{ text = text, size = textSize, weight = "semibold", style = "rounded",
                color = if active then SEL_SYMBOL else "foreground" },
            ui.box{ w = 3, h = 1 } } }
end

-- App badges (unread etc.) sit inside the icon's top-right corner like the
-- Dock, lifted with a soft shadow rather than a heavy opaque outline ring.
-- The focused app shows none: you are already looking at it. Dots are small
-- (about 7 pt on a 44 pt bar) so a column of badged apps doesn't read as an alarm.
function hooks.notificationBadge(item, mode, m)
    if item.focused then
        return nil
    end
    if mode == "dot" then
        local size = math.max(6, math.round(m.icon * 0.22))
        -- 3 pt in from the corner, so the dot stays inside the workspace tile.
        return ui.box{ align = "topTrailing", dx = -3, dy = 3, w = size, h = size, radius = size / 2, fill = "badge",
            shadow = "#00000040", shadowRadius = 2 }
    end
    local height = math.max(13, math.round(m.icon * 0.52))
    local textSize = if height >= 14 then 10 else 9
    return ui.stack{ align = "topTrailing", dy = -2, h = height, radius = height / 2, fill = "badge",
        shadow = "#00000040", shadowRadius = 2,
        ui.box{ w = height, h = 1 },
        ui.row{
            ui.box{ w = 3, h = 1 },
            ui.text{ text = item.badge, size = textSize, weight = "bold", style = "rounded", color = "#FFFFFFFF",
                maxWidth = m.slot - 6 },
            ui.box{ w = 3, h = 1 } } }
end

-- Window-count badge as a small neutral disc/capsule: it is information, not
-- an alert, so it stays neutral and leaves the accent to the active workspace.
function hooks.countBadge(text, m)
    local size = math.max(13, math.round(m.icon * 0.52))
    local textSize = if size >= 14 then 10 else 9
    -- Bottom-right, so it never covers an app badge (top-right).
    return ui.stack{ align = "bottomTrailing", dx = 1, dy = 1, h = size, radius = size / 2,
        fill = "background/0.85", shadow = "#00000040", shadowRadius = 2,
        ui.box{ w = size, h = 1 },
        ui.row{
            ui.box{ w = 3, h = 1 },
            ui.text{ text = text, size = textSize, weight = "bold", style = "rounded", color = "foreground" },
            ui.box{ w = 3, h = 1 } } }
end

-- Hidden-window badge (Cmd+H): sits at bottom-left so it never collides with
-- notification badges (top-right) or count badges (bottom-right), lifted with
-- a soft shadow instead of a nested material or fractional border.
function hooks.hiddenIndicator(item, m)
    local full = item.count > 0 and item.hidden == item.count
    local size = math.max(12, math.round(m.icon * 0.48))
    local glyph = math.max(7, math.round(m.icon * 0.28))
    return ui.stack{ align = "bottomLeading", dx = -1, dy = 1, w = size, h = size, radius = size / 2,
        fill = if full then "badge" else "background/0.85", shadow = "#00000040", shadowRadius = 2,
        ui.symbol{ name = if full then "eye.slash.fill" else "eye.slash", size = glyph, weight = "semibold",
            color = if full then "#FFFFFFFF" else "secondaryForeground" } }
end

-- Floating windows: a small, quiet marker instead of a full-size glyph and tray.
function hooks.floatingGroup(icons, style, m)
    if not style.vertical then
        return nil
    end
    local symbol = math.max(9, math.round(m.icon * 0.42))
    local group = { gap = 3, w = inner(m),
        ui.box{ w = 1, h = 2 },
        ui.symbol{ name = "macwindow.on.rectangle", size = symbol, w = symbol, h = symbol, weight = "medium",
            color = IDLE_SYMBOL, help = omniwm.l10n("Floating windows") } }
    for _, icon in ipairs(icons) do
        group[#group + 1] = icon
    end
    group[#group + 1] = ui.box{ w = 1, h = 2 }
    return ui.column(group), 4 + symbol + #icons * m.slot + (#icons + 2) * 3
end

-- The focused app gets a Dock-style dot on the outer side of the icon (like
-- the vertical macOS Dock indicator) instead of a box colliding with the
-- workspace pill and column group outline. Icons don't grow on hover, as in
-- the Dock without magnification.
function hooks.windowIcon(icon, _glyph, item, style, _m)
    -- No pressScale here: on this inner node it takes the click, so the
    -- slot's "window focus" never ran. OmniWM's slot has no press motion.
    icon.radius = 7
    if style.vertical and item.focused then
        local right = style.position == "right"
        -- The macOS 27 Dock's indicator: a 4 pt grey dot beside the icon on
        -- the outer edge (UI Kit: #707070), inset 2.5 pt so it stays inside the
        -- 32 pt selection lens under OmniWM's 1.1x focus zoom. Brighter on the
        -- display with keyboard focus.
        local dotColor = if currentDisplayFocused then "foreground/0.7" else "foreground/0.45"
        icon[#icon + 1] = ui.box{ align = if right then "trailing" else "leading",
            dx = if right then -2.5 else 2.5, w = 4, h = 4, radius = 2, fill = dotColor, decorative = true }
    end
    -- A tab behind the active one recedes, so a tabbed column reads apart
    -- from a stacked one; hovering brings it back, as clicking shows it.
    -- Inactive icons stay at full opacity, like the Dock (inactiveIconOpacity
    -- in shell.luau), so only background tabs recede; the container dims
    -- their badge slightly too.
    if backgroundTab[item.id] then
        icon.opacity = 0.72
        icon.hoverOpacity = 1
    end
end

return table.freeze(hooks)
