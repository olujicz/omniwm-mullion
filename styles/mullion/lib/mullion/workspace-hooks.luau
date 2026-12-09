-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Skin hooks for the workspaces and scratchpads on the vertical bar: one
-- tall glass capsule, the active workspace's selection lens sliding between
-- groups, SF Symbol or text labels, and the window icons, badges and floating
-- windows inside the groups. lib/look.luau passes them into skin().

local glass = require("./glass")
local util = require("./util")
local vars = require("./vars")
-- Workspace labels by name; see lib/mullion/workspaces.luau to customize them.
local WORKSPACES = require("./workspaces")

-- The vertical bar's idle monochrome tones.
local IDLE_SYMBOL, IDLE_HINT = "foreground/0.82", glass.IDLE_HINT
-- Label tones: inactive labels in Duo, the active one on a display without
-- keyboard focus, and a shown shortcut hint.
local QUIET_SYMBOL, SOFT_SYMBOL, HINT_TONE = "foreground/0.76", "foreground/0.88", "foreground/0.92"
-- Label symbol sizes and frame heights, as parts of the icon size; quiet
-- ones for inactive labels in Duo.
local LABEL_SIZE, QUIET_LABEL_SIZE = 0.62, 0.56
local LABEL_H, QUIET_LABEL_H = 0.80, 0.68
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
        return { text = name, numeric = true }
    end
    -- Any other name as text: short ones in full at the label size, longer
    -- ones smaller and cut to the group's width (the tooltip has it all).
    if name ~= "" then
        local length = utf8.len(name)
        return { text = name, long = length ~= nil and length > 3 }
    end
    return nil
end

-- Layout of the vertical workspace bar:
--   "duo"     — iPhone Duo adaptive compression: active workspace expands with
--               full macOS 27 Dock icons; inactive occupied workspaces compress
--               to compact mini-icons (single 16 pt icon or 2x2 folder cluster)
--               inside the same unified glass capsule
--   "unified" — every workspace shows full-size app icons in one tall capsule
--   "split"   — compact workspace switcher capsule + separate Dock capsule for
--               the active workspace's apps
local LAYOUT: "duo" | "unified" | "split" = "duo"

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
    -- Steps build on the workspace last switched to while the bar may not
    -- show it yet (until the redraw after switch-workspace), so a quick
    -- flick of several steps is not counted as one. The target counts only
    -- while the bar shows a workspace on the way from where the flick
    -- started to it (the bar may catch up one step at a time), for at most
    -- a second (os.clock: sub-second, unlike os.time); once the bar
    -- reached it, or moved anywhere else, it is dropped.
    local base = current
    local state = ctx.state
    local pending, from, at = state.workspaceTarget, state.workspaceTargetFrom, state.workspaceTargetAt
    if pending ~= nil then
        local fromIndex, pendingIndex
        for index, workspace in list do
            if workspace.id == from then
                fromIndex = index
            end
            if workspace.id == pending then
                pendingIndex = index
            end
        end
        local onTheWay = fromIndex ~= nil and pendingIndex ~= nil and current ~= pendingIndex
            and (current - fromIndex) * (pendingIndex - current) >= 0
        if onTheWay and type(at) == "number" and os.clock() - at <= 1 then
            base = pendingIndex
        else
            state.workspaceTarget, state.workspaceTargetFrom, state.workspaceTargetAt = nil, nil, nil
        end
    end
    -- Up (positive) goes to the previous workspace, down to the next.
    local index = math.clamp(base - steps, 1, #list)
    local target = list[index]
    if target and index ~= base then
        -- A flick still under way keeps the workspace it started from.
        local start = if state.workspaceTarget ~= nil then state.workspaceTargetFrom else list[current].id
        state.workspaceTarget, state.workspaceTargetFrom, state.workspaceTargetAt = target.id, start, os.clock()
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

-- Whether this bar's display has keyboard focus (true when it shows no
-- active workspace).
local function barDisplayFocused(ctx): boolean
    local bar = ctx.data.bar
    for _, workspace in (bar and bar.workspaces) or {} do
        if workspace.focused then
            return displayHasFocus(ctx, workspace)
        end
    end
    return true
end

-- The active workspace's lens as one shape behind the groups, which glides
-- (and stretches a little) to the next active workspace instead of fading
-- out on one group and in on another. cells gives each group's length along
-- the bar; stepGap is the distance from one group's end to the next's start.
local SLIDE = table.freeze({ response = 0.28, bounce = 0.10 })
local HINT_SWAP = table.freeze({ response = 0.20, bounce = 0.08 })
local DIVIDER_GAP = 3
local DIVIDER_SLOT = 1
local GROUP_STEP = DIVIDER_GAP * 2 + DIVIDER_SLOT

local function slidingSelection(ctx, cells, pills, m, stepGap: number)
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
            offset += length + stepGap
        end
    end
    if not measured then
        active = nil
    end
    if not active then
        -- No lengths (or no active workspace here): the group carries the
        -- selection fill itself, without the slide, keeping the unfocused
        -- display's softer lens so secondary monitors stay quiet.
        local pill = activeIndex and pills[activeIndex]
        if pill then
            paintGroup(pill, true, activeAway, ctx, true)
        end
        return nil
    end
    -- Luminous frosted glass lens with a subtle specular rim (softer on
    -- displays without keyboard focus); the active workspace symbol inside
    -- carries the accent color on the focused display.
    return ui.box{ key = "selection", align = "top", dy = active.start, w = inner(m), h = active.length,
        radius = math.min(glass.tileRadiusFor(ctx), active.length / 2),
        fill = glass.sidebarSelectionFill(ctx, active.away),
        border = glass.sidebarSelectionRim(ctx, active.away),
        borderWidth = glass.hairlineFor(ctx),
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
    currentDisplayFocused = barDisplayFocused(ctx)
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

local function hasUnreadBadge(ctx, workspace): boolean
    local bar = ctx.data.bar
    if not bar or bar.badges == "off" then
        return false
    end
    for _, item in workspace.windows do
        if item.badge ~= "" then
            return true
        end
    end
    return false
end

-- A workspace tile keeping OmniWM's click, menu and drag-and-drop target
-- from the original workspace pill; `tile` gives its size and look.
local PILL_KEYS = { "key", "onClick", "target", "menu", "drop", "border", "borderWidth" }

local function pillTile(pill, tile: { [any]: any }, pressScale: number)
    for _, name in PILL_KEYS do
        tile[name] = pill[name]
    end
    tile.hoverOpacity = 1
    glass.pressable(tile, pressScale)
    return tile
end

-- The unread dot at a workspace tile's top-right corner.
local function unreadDot(dx: number?, dy: number?, size: number?)
    dx, dy, size = dx or -5.5, dy or 6.5, size or 4.5
    return ui.box{ align = "topTrailing", dx = dx, dy = dy, w = size, h = size, radius = size / 2,
        fill = "badge", shadow = "#00000040", shadowRadius = 2, decorative = true }
end

-- Subtle inset hairlines between the groups, fading out next to the active
-- lens without shifting layout (as in macOS 27's floating toolbar segmented
-- controls).
local function withSeparators(ctx, nodes, cells, m)
    local w = inner(m)
    local hairline = glass.hairlineFor(ctx)
    local sepWidth = math.max(12, w - 12)
    local spaced: { [any]: any } = { gap = DIVIDER_GAP, onScroll = scrollWorkspaces }
    for index, node in ipairs(nodes) do
        spaced[#spaced + 1] = node
        if index < #nodes then
            local hide = (cells[index] and cells[index].workspace.focused)
                or (cells[index + 1] and cells[index + 1].workspace.focused)
            spaced[#spaced + 1] = ui.stack{ key = "sep-" .. tostring(index), w = w, h = DIVIDER_SLOT,
                decorative = true,
                ui.box{ w = sepWidth, h = hairline, fill = glass.SEPARATOR,
                    opacity = if hide then 0 else 1, animate = glass.GENTLE, decorative = true } }
        end
    end
    return spaced
end

-- The glass panel's padding along the bar (3 pt top + 3 pt bottom), and the
-- least height of a capsule that scrolls because the bar has no room for it.
local CAPSULE_PAD = 6
local MIN_SCROLL_H = 40

local function groupHeight(cells, stepGap: number): number?
    local total = 0
    for index, cell in ipairs(cells) do
        if type(cell.length) ~= "number" then
            return nil
        end
        total += cell.length
        if index > 1 then
            total += stepGap
        end
    end
    return total
end

-- The spaced groups on their glass panel, with the sliding selection lens
-- behind them when there is one. `key` names the wrapper (split only).
local function wrapSelection(ctx, spaced, cells, nodes, m, key: string?)
    local selection = slidingSelection(ctx, cells, nodes, m, GROUP_STEP)
    local room = ctx.data.bar and ctx.data.bar.workspacesRoom
    local contentH = groupHeight(cells, GROUP_STEP)
    if type(room) == "number" and room > 0 and contentH ~= nil and contentH + CAPSULE_PAD > room then
        -- Scroll inside the capsule rather than pushing trailing capsules
        -- (scratchpads, controls, clock) off the bottom of the bar.
        spaced.onScroll = nil
        local innerH = math.max(MIN_SCROLL_H, room - CAPSULE_PAD)
        local body = if selection
            then ui.stack{ align = "top", selection, ui.column(spaced) }
            else ui.column(spaced)
        return panel({ key = key, ui.column{ h = innerH, scroll = true, body } }, ctx)
    end
    if not selection then
        return panel(spaced, ctx)
    end
    return panel({ key = key, onScroll = scrollWorkspaces,
        ui.stack{ align = "top", selection, ui.column(spaced) } }, ctx)
end

local function splitWorkspaceGroup(ctx, pills, cells, m)
    local w = inner(m)
    local tileH = math.max(26, math.round(w * 0.88))
    local tileRadius = glass.tileRadiusFor(ctx)

    local switcherPills = {}
    local switcherCells = {}
    local dockIcons = {}

    for index, pill in ipairs(pills) do
        local cell = cells[index]
        local workspace = cell and cell.workspace
        local focused = workspace ~= nil and workspace.focused
        local occupied = cell ~= nil and cell.occupied
        local mark = pill[2]

        -- Compact fixed-height switcher tile keeping OmniWM's click, menu and
        -- drag-and-drop target from the original workspace pill.
        local tile = pillTile(pill, {
            w = w,
            h = tileH,
            radius = math.min(tileRadius, tileH / 2),
            opacity = if occupied or focused then 1 else 0.45,
            hover = if focused then nil else glass.HOVER,
            help = if type(mark) == "table" then mark.help else nil,
        }, 0.94)

        if mark ~= nil then
            if occupied and not focused and type(mark) == "table" then
                -- Slight upward nudge leaves clean room for the occupied dot.
                mark.dy = -1.5
            end
            tile[#tile + 1] = mark
        end
        if occupied and not focused then
            tile[#tile + 1] = ui.box{ align = "bottom", dy = -2.5, w = 3, h = 3, radius = 1.5,
                fill = "foreground/0.45", decorative = true }
        end
        if not focused and workspace ~= nil and hasUnreadBadge(ctx, workspace) then
            tile[#tile + 1] = unreadDot()
        end

        switcherPills[#switcherPills + 1] = ui.stack(tile)
        switcherCells[#switcherCells + 1] = { workspace = workspace, occupied = occupied, length = tileH }

        -- Active workspace's apps (between top spacer + mark and bottom spacer)
        -- move into their own macOS 27 Dock-style glass capsule below.
        if focused and #pill >= 4 then
            for childIndex = 3, #pill - 1 do
                dockIcons[#dockIcons + 1] = pill[childIndex]
            end
        end
    end

    local spaced = withSeparators(ctx, switcherPills, switcherCells, m)
    local switcherCapsule = wrapSelection(ctx, spaced, switcherCells, switcherPills, m, "workspace-switcher")

    if #dockIcons == 0 then
        return switcherCapsule
    end

    local dock: { [any]: any } = { key = "workspace-dock", gap = 2, center = true, ui.box{ w = 1, h = 2 } }
    for _, iconNode in ipairs(dockIcons) do
        dock[#dock + 1] = iconNode
    end
    dock[#dock + 1] = ui.box{ w = 1, h = 2 }

    return ui.column{ gap = 8, switcherCapsule, panel(dock, ctx) }
end

-- Deduplicated apps on a workspace for Duo's compact inactive preview (so
-- multiple windows of one app under barWindowLayout show one mini icon).
local function uniqueApps(windows)
    local seen: { [string]: boolean } = {}
    local apps = {}
    for _, item in windows do
        local key = if item.bundle ~= "" then item.bundle else item.id
        if not seen[key] then
            seen[key] = true
            apps[#apps + 1] = item
        end
    end
    return apps
end

local function miniIcon(item, size: number, hitW: number, hitH: number)
    local hidden = item.count > 0 and item.hidden == item.count
    local iconProps: { [any]: any } = {
        key = "mini-" .. item.id,
        w = hitW,
        h = hitH,
        radius = math.max(4, math.round(size * 0.3)),
        hover = "foreground/0.12",
        hoverScale = 1.08,
        hoverAnimate = "smooth",
        animate = 0.14,
        target = "window " .. item.id,
        menu = true,
        preview = true,
        drag = true,
        help = item.name,
        ui.icon{ window = item.id, w = size, h = size, radius = math.max(3, math.round(size * 0.24)),
            opacity = if hidden then 0.45 else nil, placeholder = "app.dashed" },
    }
    if item.count > 1 then
        iconProps.onClick = function(nextCtx) nextCtx.state.picker = item.id end
        iconProps.popout = true
    else
        iconProps.onClick = "window focus " .. item.id
    end
    glass.pressable(iconProps, 0.92)
    return ui.stack(iconProps)
end

-- Compact mini-icon preview for an inactive occupied workspace (iPhone Duo
-- vertical compression): one 16 pt icon for a single app, a horizontal pair
-- for 2 apps, or a 2x2 folder-style cluster for 3+ apps (with a +N tile past 4).
-- Each mini-icon stays directly interactive: hover for live window previews,
-- click to focus that app (or open its multi-window picker), or drag across
-- workspaces without switching first.
local function duoMiniCluster(apps, w: number, m)
    local count = #apps
    if count == 1 then
        local size = math.round(m.icon * 0.72)
        local hitH = size + 2
        return ui.stack{ w = w, h = hitH, opacity = 0.88, miniIcon(apps[1], size, size + 6, hitH) }, hitH
    end
    local gap = 1
    local size = math.max(9, math.floor((w - 6 - gap) / 2))
    local hit = size + 1
    local row1 = ui.row{ gap = gap, center = true, miniIcon(apps[1], size, hit, hit), miniIcon(apps[2], size, hit, hit) }
    if count == 2 then
        return ui.stack{ w = w, h = hit, opacity = 0.88, row1 }, hit
    end
    local second
    if count == 3 then
        second = ui.row{ gap = gap, center = true, miniIcon(apps[3], size, hit, hit) }
    elseif count == 4 then
        second = ui.row{ gap = gap, center = true, miniIcon(apps[3], size, hit, hit), miniIcon(apps[4], size, hit, hit) }
    else
        local more = ui.stack{ w = hit, h = hit, radius = math.max(3, math.round(size * 0.26)),
            fill = "foreground/0.14",
            ui.text{ text = "+" .. tostring(count - 3), size = math.max(7, math.round(size * 0.62)),
                weight = "bold", style = "rounded", color = "foreground/0.88", maxWidth = hit - 2 } }
        second = ui.row{ gap = gap, center = true, miniIcon(apps[3], size, hit, hit), more }
    end
    local totalH = hit * 2 + gap
    return ui.column{ w = w, h = totalH, gap = gap, center = true, opacity = 0.88, row1, second }, totalH
end

-- Extra bottom clearance inside an occupied active capsule so the bottom-most
-- squircle app icon sits comfortably clear of the 16 pt bottom curve.
local ACTIVE_BOTTOM_PAD = 3

local function padActiveBottom(pill, cell)
    if not (cell and cell.occupied and cell.workspace and cell.workspace.focused) then
        return cell
    end
    local tail = pill[#pill]
    if type(tail) == "table" and type(tail.h) == "number" then
        tail.h += ACTIVE_BOTTOM_PAD
        if type(cell.length) == "number" then
            local updated = table.clone(cell)
            updated.length = cell.length + ACTIVE_BOTTOM_PAD
            return updated
        end
    end
    return cell
end

local function duoWorkspaceGroup(ctx, pills, cells, m)
    local w = inner(m)
    local tileRadius = glass.tileRadiusFor(ctx)
    local emptyH = math.max(22, math.round(w * 0.72))

    local duoPills = {}
    local duoCells = {}

    for index, pill in ipairs(pills) do
        local cell = cells[index]
        local workspace = cell and cell.workspace
        local focused = workspace ~= nil and workspace.focused
        local occupied = cell ~= nil and cell.occupied

        if focused or workspace == nil then
            duoPills[#duoPills + 1] = pill
            duoCells[#duoCells + 1] = padActiveBottom(pill, cell)
        else
            local mark = pill[2]
            local help = if type(mark) == "table" then mark.help else nil
            local apps = uniqueApps(workspace.windows)
            if #apps > 0 and type(help) == "string" then
                local names = {}
                for _, item in apps do
                    names[#names + 1] = item.name
                end
                help ..= " · " .. table.concat(names, ", ")
            end

            local tileH: number
            local content
            if #apps > 0 then
                local markH = if type(mark) == "table" and type(mark.h) == "number"
                    then mark.h else math.round(m.icon * 0.68)
                local cluster, clusterH = duoMiniCluster(apps, w, m)
                local innerGap = if #apps == 1 then 2 else 3
                local padTop = 5
                local padBottom = if #apps == 1 then 5 else 7
                tileH = padTop + markH + innerGap + clusterH + padBottom
                local body: { [any]: any } = { w = w, gap = innerGap, center = true,
                    dy = if padBottom > padTop then -((padBottom - padTop) / 2) else nil }
                if mark ~= nil then
                    body[#body + 1] = mark
                end
                body[#body + 1] = cluster
                content = ui.column(body)
            else
                tileH = emptyH
                content = mark
            end

            local tile = pillTile(pill, {
                w = w,
                h = tileH,
                radius = math.min(tileRadius, tileH / 2),
                opacity = if occupied then 1 else 0.48,
                hover = glass.HOVER,
                help = help,
            }, 0.96)
            if content ~= nil then
                tile[#tile + 1] = content
            end
            -- iPhone Duo priority rule: unread badges survive compression.
            if hasUnreadBadge(ctx, workspace) then
                tile[#tile + 1] = unreadDot()
            end

            duoPills[#duoPills + 1] = ui.stack(tile)
            duoCells[#duoCells + 1] = { workspace = workspace, occupied = occupied, length = tileH }
        end
    end

    return wrapSelection(ctx, withSeparators(ctx, duoPills, duoCells, m), duoCells, duoPills, m)
end

function hooks.workspaceGroup(ctx, pills, cells, _style, m)
    -- Every pill is painted by now (workspacePill runs first, in the same
    -- render), so the group drops the render's ctx rather than keep it.
    currentCtx = nil
    if not m.vertical then
        return nil
    end
    if LAYOUT == "duo" then
        return duoWorkspaceGroup(ctx, pills, cells, m)
    end
    if LAYOUT == "split" then
        return splitWorkspaceGroup(ctx, pills, cells, m)
    end
    local paddedCells = {}
    for index, pill in ipairs(pills) do
        paddedCells[index] = padActiveBottom(pill, cells[index])
    end
    return wrapSelection(ctx, withSeparators(ctx, pills, paddedCells, m), paddedCells, pills, m)
end

-- A label's symbol (props for ui.symbol) and its shortcut hint (props for
-- ui.text) in one frame, crossfading and scaling in place into each other
-- when `show` changes, so the frame never changes size.
local HINT_HIDDEN_SCALE = 0.65

local function hintSwap(frame, show: boolean, symbol, hint)
    local multi = (utf8.len(hint.text) or #hint.text) > 1
    hint.size = if multi then math.max(9, math.round(symbol.size * 0.78)) else math.round(symbol.size * 1.04)
    hint.maxWidth = frame.w - 4
    symbol.key, hint.key = "symbol", "hint"
    symbol.opacity, hint.opacity = if show then 0 else 1, if show then 1 else 0
    symbol.scale, hint.scale = if show then HINT_HIDDEN_SCALE else 1, if show then 1 else HINT_HIDDEN_SCALE
    symbol.animate, hint.animate = HINT_SWAP, HINT_SWAP
    symbol.decorative, hint.decorative = true, true
    frame[#frame + 1] = ui.symbol(symbol)
    frame[#frame + 1] = ui.text(hint)
    return frame
end

local function hintsActive(ctx, style): boolean
    local hyper = if ctx then vars.read(ctx, "mullion.hyper") else nil
    if hyper ~= nil and hyper.enabled == false then
        return false
    end
    local mode = style.keyboardMode
    return (hyper ~= nil and hyper.hyper == true)
        or mode == "prefix" or mode == "window" or mode == "named"
end

-- SF Symbols for workspace headers: monochrome by default on Liquid Glass
-- (HIG › Liquid Glass › Color on glass), with only the active workspace on the
-- keyboard-focused display taking the accent color.
function hooks.workspaceMarker(ctx, workspace, style, m, occupied)
    if not style.vertical then
        return nil
    end
    local displayFocused = displayHasFocus(ctx, workspace)
    local info = workspaceLabel(workspace.name)
    if not info then
        return nil
    end
    -- Active workspace on a display without keyboard focus stays neutral so
    -- accent blue unambiguously marks where keyboard input goes.
    local soft = workspace.focused and not displayFocused
    -- Empty workspaces stay compact so they take less vertical space; in Duo
    -- mode inactive occupied headers also step down slightly so the active
    -- workspace leads the visual hierarchy.
    local compact = not occupied and not workspace.focused
    local duoQuiet = LAYOUT == "duo" and not workspace.focused and occupied
    -- Refined header scale matching macOS 27's 13 pt sidebar/toolbar symbols
    -- (14 pt active, 13 pt inactive occupied in Duo, 11–12 pt empty on 44 pt bar).
    local size = math.round(m.icon * (if compact then 0.50 elseif duoQuiet then QUIET_LABEL_SIZE else LABEL_SIZE))
    local idle = if style.textColor ~= nil then "foreground"
        elseif duoQuiet then QUIET_SYMBOL else IDLE_SYMBOL
    local activeColor = glass.sidebarActiveSymbol(ctx)
    local color = if workspace.focused and not soft then activeColor
        elseif soft then SOFT_SYMBOL else idle
    local symbolColor = color
    local hint = if workspace.focused and not soft then activeColor
        elseif soft then "secondaryForeground" elseif style.textColor ~= nil then "foreground" else IDLE_HINT
    local weight = if workspace.focused then "semibold" else "medium"
    local h = math.round(m.icon * (if compact or duoQuiet then QUIET_LABEL_H else LABEL_H))
    local help = omniwm.l10n("Focus workspace %@", workspace.name)
    if info.shortcut then
        help ..= " (" .. info.shortcut .. ")"
    end
    local frame = { w = inner(m), h = h, target = "workspace " .. workspace.id, help = help }
    if info.text then
        -- A number or a short name, sized like a symbol; a longer name
        -- smaller, cut to fit. Numeric labels use rounded numerals to match
        -- the clock and badge counts.
        frame[1] = ui.text{ text = info.text, weight = weight, color = color,
            style = if info.numeric then "rounded" else nil,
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
        local showHint = type(info.hint) == "string" and info.hint ~= "" and hintsActive(ctx, style)
        if type(info.hint) == "string" and info.hint ~= "" then
            -- Crossfade and scale between the SF Symbol and its shortcut hint
            -- in place when Hyper is held (mullion.hyper) or OmniWM enters a
            -- keyboard mode (prefix, window, named), keeping the frame size
            -- fixed so there is zero layout shift.
            local hintNumeric = string.match(info.hint, "^%d+$") ~= nil
            local hintColor = if workspace.focused and not soft then activeColor
                elseif soft then "foreground/0.9" else HINT_TONE
            hintSwap(frame, showHint,
                { name = info.symbol, size = size, weight = weight, color = symbolColor },
                { text = info.hint, weight = if workspace.focused then "bold" else "semibold",
                    style = if hintNumeric then "rounded" else nil, color = hintColor })
        else
            frame[1] = ui.symbol{ name = info.symbol, size = size, weight = weight, color = symbolColor }
        end
    end
    return ui.stack(frame)
end

-- No hairlines between the workspace label and its app icons.
function hooks.workspaceMetrics(ctx, style, _m)
    findBackgroundTabs(ctx)
    if style.vertical then
        -- tight = true keeps edge spacers at 3 pt (5 pt total with gap = 2),
        -- so empty workspaces read as sleek pills and occupied groups stay
        -- tighter internally than the space between workspaces.
        -- showColumnGroups = false suppresses OmniWM's rectangular column and
        -- active-tab outlines, which clash with the capsule selection lens
        -- (background tabs still dim via findBackgroundTabs). markerAlways
        -- ensures duo and split modes always have the workspace symbol at pill[2].
        return { separator = false, indicator = "pills", focusCue = true, tight = true,
            showColumnGroups = false, markerAlways = LAYOUT == "duo" or LAYOUT == "split" }
    end
    return nil
end

function hooks.workspacePill(pill, workspace, style, m, occupied)
    if style.vertical then
        pill.w = inner(m)
    end
    -- On the vertical bar the active workspace's selection lens is the sliding
    -- box behind the groups (slidingSelection), not the group's own. On a
    -- display without keyboard focus that lens is the quieter one, as on the
    -- vertical bar.
    paintGroup(pill, workspace.focused and not style.vertical, not currentDisplayFocused, currentCtx)
    if style.vertical and workspace.focused then
        -- Selected glass segments hold steady under the pointer (macOS 27 kit).
        pill.hover = nil
    end
    pill.gap = 2
    -- Empty workspaces stay in place but recede, brightening on hover.
    pill.opacity = if occupied or workspace.focused then 1 else 0.52
    pill.hoverOpacity = 1
end

-- Scratchpads: same panel, group shape, spacing and icon hover as workspaces.
function hooks.scratchpadMetrics(ctx, style, m)
    currentCtx = ctx
    -- The scratchpads widget runs its own copy of this module, where
    -- workspaceMetrics never runs: work out the display's focus here too, or
    -- it stays true and scratchpads look focused on every display.
    currentDisplayFocused = barDisplayFocused(ctx)
    if style.vertical then
        -- Match workspaces' slot sizing and tight edge padding; focusCue
        -- suppresses OmniWM's accent outline border so paintGroup owns selection.
        return { slot = m.slot, edge = 3, gap = 3, focusCue = true }
    end
    return nil
end

function hooks.scratchpadGroup(ctx, items, style, _m)
    -- Every scratchpad is painted and labelled by now: drop the render's ctx.
    currentCtx = nil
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
    paintGroup(node, scratchpad.revealed or scratchpad.focused, not currentDisplayFocused, currentCtx, true)
end

-- App icons keep still under the pointer, like the Dock without
-- magnification (the macOS 27 UI Kit's Dock and toolbars have no hover state).
-- In Duo mode, hidden/inactive scratchpads step down to the same compact icon
-- scale as inactive workspaces so they don't outweigh them visually.
function hooks.scratchpadIcon(slot, glyph, _member, scratchpad, style, m)
    if style.vertical then
        slot.w = inner(m)
        local active = scratchpad.revealed or scratchpad.focused
        if LAYOUT == "duo" and not active then
            local size = math.round(m.icon * 0.72)
            glyph.w = size
            glyph.h = size
            glyph.opacity = 0.88
            slot.h = size + 2
        end
    end
    slot.radius = 7
    slot.hoverScale = 1
end

function hooks.scratchpadLabel(scratchpad, style, m, _text, _width)
    if not style.vertical then
        return nil
    end
    local active = scratchpad.revealed or scratchpad.focused
    local duoQuiet = LAYOUT == "duo" and not active
    local color = if active and currentDisplayFocused then glass.sidebarActiveSymbol(currentCtx)
        elseif active then SOFT_SYMBOL
        elseif duoQuiet then QUIET_SYMBOL
        else IDLE_SYMBOL
    local h = math.round(m.icon * (if duoQuiet then QUIET_LABEL_H else LABEL_H))
    local size = math.round(m.icon * (if duoQuiet then QUIET_LABEL_SIZE else LABEL_SIZE))
    local weight = if active then "semibold" else "medium"
    local hints = if currentCtx then vars.read(currentCtx, "mullion.scratchpadHints") else nil
    local labelHint = hints and hints[tostring(scratchpad.id)]
    if type(labelHint) ~= "string" or labelHint == "" then
        local info = WORKSPACES[scratchpad.name]
        labelHint = if type(info) == "table" and type(info.hint) == "string" then info.hint else nil
    end
    if type(labelHint) == "string" and labelHint ~= "" then
        local hintColor = if active and currentDisplayFocused then glass.sidebarActiveSymbol(currentCtx)
            else HINT_TONE
        return ui.stack(hintSwap({ w = inner(m), h = h }, hintsActive(currentCtx, style),
            { name = "tray.fill", size = size, weight = weight, color = color },
            { text = labelHint, weight = if active then "bold" else "semibold", style = "rounded",
                color = hintColor }))
    end
    return ui.stack{ w = inner(m), h = h,
        ui.symbol{ name = "tray.fill", size = size, weight = weight, color = color } }
end

-- A count in a capsule at least as wide as it is tall: `props` places and
-- fills the capsule, `label` styles the text (its text, size and style are
-- set here).
local function countCapsule(m, props, label)
    local size = math.max(13, math.round(m.icon * 0.52))
    label.size = if size >= 14 then 10 else 9
    label.style = "rounded"
    props.h, props.radius = size, size / 2
    props[1] = ui.box{ w = size, h = 1 }
    props[2] = ui.row{ ui.box{ w = 3, h = 1 }, ui.text(label), ui.box{ w = 3, h = 1 } }
    return ui.stack(props)
end

function hooks.scratchpadCount(text, scratchpad, _style, m)
    local active = scratchpad.revealed or scratchpad.focused
    return countCapsule(m, { fill = if active then "accent/0.18" else "foreground/0.12" },
        { text = text, weight = "semibold", color = if active then glass.sidebarActiveSymbol(currentCtx) else "foreground" })
end

-- App badges (unread etc.) sit at the icon's top-right corner like the Dock,
-- lifted with a soft shadow rather than a heavy opaque outline ring.
-- The focused app shows none: you are already looking at it. Dots are small
-- (about 6 pt on a 44 pt bar) so a column of badged apps doesn't read as an alarm.
function hooks.notificationBadge(item, mode, m)
    if item.focused then
        return nil
    end
    if mode == "dot" then
        local size = math.max(5, math.round(m.icon * 0.22))
        return ui.box{ align = "topTrailing", dx = -4, dy = 2, w = size, h = size, radius = size / 2, fill = "badge",
            shadow = "#00000040", shadowRadius = 2 }
    end
    return countCapsule(m, { align = "topTrailing", dx = -2, dy = -1, fill = "badge", shadow = "#00000040", shadowRadius = 2 },
        { text = item.badge, weight = "bold", color = "#FFFFFFFF", maxWidth = inner(m) - 6 })
end

-- Window-count badge as a small neutral disc/capsule: it is information, not
-- an alert, so it stays neutral and leaves the accent to the active workspace.
function hooks.countBadge(text, m)
    -- Bottom-right, so it never covers an app badge (top-right).
    return countCapsule(m, { align = "bottomTrailing", dx = -2, dy = 0, fill = "background/0.85",
        shadow = "#00000040", shadowRadius = 2 },
        { text = text, weight = "bold", color = "foreground" })
end

-- Hidden-window badge (Cmd+H): sits at bottom-left so it never collides with
-- notification badges (top-right) or count badges (bottom-right), lifted with
-- a soft shadow instead of a nested material or fractional border.
function hooks.hiddenIndicator(item, m)
    local full = item.count > 0 and item.hidden == item.count
    local size = math.max(12, math.round(m.icon * 0.50))
    local glyph = math.max(7, math.round(m.icon * 0.28))
    return ui.stack{ align = "bottomLeading", dx = 2, dy = 0, w = size, h = size, radius = size / 2,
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

-- The focused app gets a macOS 27 Dock-style dot cleanly inside the outer
-- edge of the selection lens while the icon stays dead-center and at the exact
-- same optical size as its neighbors (counteracting OmniWM's 1.1x focus scale,
-- like the macOS Dock without magnification).
function hooks.windowIcon(icon, glyph, item, style, m)
    -- No pressScale here: on this inner node it takes the click, so the
    -- slot's "window focus" never ran. OmniWM's slot has no press motion.
    icon.radius = 7
    icon.hoverScale = 1
    if style.vertical then
        local w = inner(m)
        icon.w = w
        if item.focused then
            local right = style.position == "right"
            -- Keep focused icons the same size as unfocused ones (macOS Dock)
            -- so they don't swell toward the lens edges.
            glyph.w = m.icon / 1.1
            glyph.h = m.icon / 1.1
            -- Center a 2.2 pt dot (2.42 pt at 1.1x focus scale) in the gutter
            -- between the selection lens border and the centered app icon,
            -- compensating for OmniWM's 1.1x scale around the slot center.
            local dotSize = 2.2
            local gutter = math.max(2, (w - m.icon) / 2)
            local unscaledCenter = w / 2 - (w / 2 - gutter / 2) / 1.1
            local dotInset = math.max(1.5, unscaledCenter - dotSize / 2)
            local dotColor = if currentDisplayFocused then "foreground/0.96" else "foreground/0.40"
            icon[#icon + 1] = ui.box{ align = if right then "trailing" else "leading",
                dx = if right then -dotInset else dotInset, w = dotSize, h = dotSize, radius = dotSize / 2,
                fill = dotColor, shadow = if currentDisplayFocused then "#00000040" else nil, shadowRadius = 1.5,
                decorative = true }
        end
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
