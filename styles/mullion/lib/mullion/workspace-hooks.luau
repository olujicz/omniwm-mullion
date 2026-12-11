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
local nav = require("./workspace-nav")
-- Workspace labels by name; see lib/mullion/workspaces.luau to customize them.
local WORKSPACES = require("./workspaces")

-- The vertical bar's idle monochrome tones; WORKSPACE_IDLE, for workspace
-- and scratchpad labels, is a step quieter than glass.IDLE_SYMBOL.
local WORKSPACE_IDLE = "foreground/0.82"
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
local function workspaceLabel(name: string): nav.Label?
    return nav.label(name, WORKSPACES)
end

-- Layout of the vertical workspace bar, after iPhone Duo's adaptive
-- compression: the active workspace expands with full macOS 27 Dock icons;
-- inactive occupied workspaces compress to compact mini-icons (single 16 pt
-- icon or 2x2 folder cluster) inside the same glass capsule. A symbol label
-- swaps in place for its shortcut hint (hintSwap).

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
    -- The target workspace, building on a flick still under way
    -- (workspace-nav.luau).
    local bar = ctx.data.bar
    local target = nav.flickTarget(bar and bar.workspaces, ctx.state, steps, os.clock())
    if target then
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

local function slidingSelection(ctx, cells, pills, m, stepGap: number, horizontal: boolean?)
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
    local cross = inner(m)
    local box: { [any]: any } = {
        key = "selection",
        radius = math.min(glass.tileRadiusFor(ctx), active.length / 2),
        fill = glass.sidebarSelectionFill(ctx, active.away),
        border = glass.sidebarSelectionRim(ctx, active.away),
        borderWidth = glass.hairlineFor(ctx),
        animate = SLIDE,
        trail = true,
        -- Only paint: the pointer goes through to the workspace under it.
        decorative = true,
    }
    if horizontal then
        box.align = "leading"
        box.dx = active.start
        box.w = active.length
        box.h = cross
    else
        box.align = "top"
        box.dy = active.start
        box.w = cross
        box.h = active.length
    end
    return ui.box(box)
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
        fill = "badge", shadow = glass.BADGE_SHADOW, shadowRadius = glass.BADGE_SHADOW_RADIUS, decorative = true }
end

-- Subtle inset hairlines between the groups, fading out next to the active
-- lens without shifting layout (as in macOS 27's floating toolbar segmented
-- controls).
local function withSeparators(ctx, nodes, cells, m, horizontal: boolean?)
    local cross = inner(m)
    local hairline = glass.hairlineFor(ctx)
    local sepSpan = glass.insetSpan(cross)
    local spaced: { [any]: any } = { gap = DIVIDER_GAP, onScroll = scrollWorkspaces }
    for index, node in ipairs(nodes) do
        spaced[#spaced + 1] = node
        if index < #nodes then
            local hide = (cells[index] and cells[index].workspace.focused)
                or (cells[index + 1] and cells[index + 1].workspace.focused)
            local rule = if horizontal
                then ui.box{ w = hairline, h = sepSpan, fill = glass.SEPARATOR,
                    opacity = if hide then 0 else 1, animate = glass.GENTLE, decorative = true }
                else ui.box{ w = sepSpan, h = hairline, fill = glass.SEPARATOR,
                    opacity = if hide then 0 else 1, animate = glass.GENTLE, decorative = true }
            spaced[#spaced + 1] = ui.stack{
                key = "sep-" .. tostring(index),
                w = if horizontal then DIVIDER_SLOT else cross,
                h = if horizontal then cross else DIVIDER_SLOT,
                decorative = true,
                rule,
            }
        end
    end
    return spaced
end

-- The least length of a capsule that scrolls because the bar has no room
-- for it, and the geometry of the top/bottom (or left/right) scroll-edge cues.
local MIN_SCROLL_LENGTH = 40
local CUE_THICKNESS = 14
local CUE_SEP_SLOT = 3
local CUE_SPAN = CUE_THICKNESS + CUE_SEP_SLOT
local MIN_CUED_LENGTH = CUE_SPAN * 2 + 24

-- The length along the bar of the groups in `cells`, `stepGap` apart, plus
-- each group's measured length; nil while any group is unmeasured.
local function groupLengths(cells, stepGap: number): (number?, { number }?)
    local total = 0
    local lengths: { number } = {}
    for index, cell in ipairs(cells) do
        if type(cell.length) ~= "number" then
            return nil, nil
        end
        lengths[index] = cell.length
        total += cell.length
        if index > 1 then
            total += stepGap
        end
    end
    return total, lengths
end

-- Counts off-screen workspaces on one side of the overflow viewport and finds
-- the nearest one carrying an unread badge (scanning outward from the edge).
local function offscreenSummary(ctx, cells, fromIdx: number, toIdx: number, step: number)
    local count = 0
    local nearestUnread = nil
    local unreadNames: { string } = {}
    for index = fromIdx, toIdx, step do
        count += 1
        local workspace = cells[index] and cells[index].workspace
        if workspace and hasUnreadBadge(ctx, workspace) then
            if nearestUnread == nil then
                nearestUnread = workspace
            end
            unreadNames[#unreadNames + 1] = workspace.name
        end
    end
    return count, nearestUnread, unreadNames
end

-- Subtle scroll-edge overflow cue cap (chevron + inset scroll-edge hairline)
-- at the leading or trailing end of an overflowing workspace capsule. Tints
-- with the unread badge color and adds a crisp unread dot whenever an
-- off-screen workspace on that side has an unread badge.
local function overflowCue(ctx, m, horizontal: boolean, leading: boolean, count: number,
    nearestUnread, unreadNames: { string }, edgeWorkspace, onStep)
    local cross = inner(m)
    local hasUnread = nearestUnread ~= nil
    local key = if leading then "ws-overflow-lead" else "ws-overflow-trail"
    local symbolName = if horizontal
        then (if leading then "chevron.compact.left" else "chevron.compact.right")
        else (if leading then "chevron.compact.up" else "chevron.compact.down")
    local symbolSize = if cross < 28 then 10 else 11
    local dir = if horizontal then (if leading then "left" else "right")
        else (if leading then "above" else "below")
    local help = string.format("%d %s %s", count, if count == 1 then "workspace" else "workspaces", dir)
    if #unreadNames > 0 then
        local listed = if #unreadNames <= 2 then table.concat(unreadNames, ", ")
            else string.format("%s, %s +%d", unreadNames[1], unreadNames[2], #unreadNames - 2)
        help ..= " · Unread in " .. listed .. " (right-click to jump)"
    end

    local dotSize = 4.5
    local dotProps: { [any]: any } = {
        key = key .. "-dot",
        w = dotSize,
        h = dotSize,
        radius = dotSize / 2,
        fill = "badge",
        shadow = glass.BADGE_SHADOW,
        shadowRadius = glass.BADGE_SHADOW_RADIUS,
        opacity = if hasUnread then 1 else 0,
        scale = if hasUnread then 1 else 0.4,
        animate = glass.GENTLE,
        decorative = true,
    }
    if horizontal then
        dotProps.dy = -math.min(8, math.round(cross * 0.24))
    else
        dotProps.dx = math.min(9.5, math.round(cross * 0.26))
    end

    local rightTarget = nearestUnread or edgeWorkspace
    local btnProps: { [any]: any } = {
        key = key .. "-btn",
        w = if horizontal then CUE_THICKNESS else cross,
        h = if horizontal then cross else CUE_THICKNESS,
        radius = CUE_THICKNESS / 2,
        hover = glass.HOVER,
        help = help,
        onClick = onStep,
        onRightClick = if rightTarget then ("switch-workspace " .. rightTarget.id) else nil,
        ui.symbol{
            key = key .. "-glyph",
            name = symbolName,
            size = symbolSize,
            weight = "bold",
            color = if hasUnread then "badge" else "secondaryForeground",
            animate = glass.GENTLE,
            decorative = true,
        },
        ui.box(dotProps),
    }
    local button = ui.stack(glass.pressable(btnProps, 0.94))

    local hairline = glass.hairlineFor(ctx)
    local sepSpan = glass.insetSpan(cross)
    local sepFill = if hasUnread then "badge/0.35" else glass.SEPARATOR
    local rule = if horizontal
        then ui.box{ w = hairline, h = sepSpan, fill = sepFill, animate = glass.GENTLE, decorative = true }
        else ui.box{ w = sepSpan, h = hairline, fill = sepFill, animate = glass.GENTLE, decorative = true }
    local sepSlot = ui.stack{
        key = key .. "-sep",
        w = if horizontal then CUE_SEP_SLOT else cross,
        h = if horizontal then cross else CUE_SEP_SLOT,
        decorative = true,
        rule,
    }

    local line = if horizontal then ui.row else ui.column
    if leading then
        return line{ key = key, gap = 0, button, sepSlot }
    end
    return line{ key = key, gap = 0, sepSlot, button }
end

-- The spaced groups on their glass panel, with the sliding selection lens
-- behind them when there is one: a column on the vertical bar, and on a
-- horizontal bar a row with fading vertical hairlines and a horizontally
-- gliding lens. When the capsule overflows `workspacesRoom`, shows a windowed
-- viewport with top/bottom (or left/right) overflow cues that light up with
-- the badge color when an off-screen workspace has an unread dot.
local function wrapSelection(ctx, cells, nodes, m, horizontal: boolean)
    local line = if horizontal then ui.row else ui.column
    local align = if horizontal then "leading" else "top"
    local room = ctx.data.bar and ctx.data.bar.workspacesRoom
    local contentLength, lengths = groupLengths(cells, GROUP_STEP)
    local capsulePad = glass.capsulePad(ctx) * 2
    if type(room) == "number" and room > 0 and contentLength ~= nil and lengths ~= nil
        and contentLength + capsulePad > room then
        local innerLength = math.max(MIN_SCROLL_LENGTH, room - capsulePad)
        if innerLength < MIN_CUED_LENGTH then
            -- Tiny room fallback: native scroll without edge caps.
            local spaced = withSeparators(ctx, nodes, cells, m, horizontal)
            spaced.onScroll = nil
            local selection = slidingSelection(ctx, cells, nodes, m, GROUP_STEP, horizontal)
            local body = if selection
                then ui.stack{ align = align, selection, line(spaced) }
                else line(spaced)
            local scroller: { [any]: any } = { scroll = true, body }
            if horizontal then
                scroller.w = innerLength
            else
                scroller.h = innerLength
            end
            return panel({ line(scroller) }, ctx, horizontal)
        end

        local focusedIndex: number?, focusedId: string? = nil, nil
        for index, cell in ipairs(cells) do
            if cell.workspace and cell.workspace.focused then
                focusedIndex = index
                focusedId = cell.workspace.id
                break
            end
        end
        local win = nav.resolveWindow(lengths, GROUP_STEP, innerLength, CUE_SPAN, ctx.state, focusedIndex, focusedId)
        local visibleNodes = {}
        local visibleCells = {}
        for index = win.first, win.last do
            visibleNodes[#visibleNodes + 1] = nodes[index]
            visibleCells[#visibleCells + 1] = cells[index]
        end

        local spaced = withSeparators(ctx, visibleNodes, visibleCells, m, horizontal)
        spaced.onScroll = nil
        local selection = slidingSelection(ctx, visibleCells, visibleNodes, m, GROUP_STEP, horizontal)
        local body = if selection
            then ui.stack{ align = align, selection, line(spaced) }
            else line(spaced)
        if win.overflowsSingle then
            local scroller: { [any]: any } = { scroll = true, body }
            local budget = math.max(16, win.bodyBudget)
            if horizontal then
                scroller.w = budget
            else
                scroller.h = budget
            end
            body = line(scroller)
        end

        local function stepViewport(nextCtx, delta: number)
            local cur = if type(nextCtx.state.workspaceViewFirst) == "number"
                then nextCtx.state.workspaceViewFirst else win.first
            nextCtx.state.workspaceViewFirst = nav.stepWindow(lengths, GROUP_STEP, innerLength, CUE_SPAN, cur, delta)
        end

        local function scrollViewport(nextCtx, event)
            local steps = util.scrollSteps(nextCtx, "workspaceViewportScroll", event, SCROLL_POINTS)
            if steps ~= 0 then
                stepViewport(nextCtx, -steps)
            end
        end

        local viewport: { [any]: any } = { gap = 0, onScroll = scrollViewport }
        if horizontal then
            viewport.w = innerLength
        else
            viewport.h = innerLength
        end
        if win.hiddenBefore > 0 then
            local count, nearestUnread, unreadNames = offscreenSummary(ctx, cells, win.first - 1, 1, -1)
            viewport[#viewport + 1] = overflowCue(ctx, m, horizontal, true, count, nearestUnread, unreadNames,
                cells[1] and cells[1].workspace, function(nextCtx) stepViewport(nextCtx, -1) end)
        end
        viewport[#viewport + 1] = body
        if not win.overflowsSingle then
            viewport[#viewport + 1] = ui.box{ grow = 1, decorative = true }
        end
        if win.hiddenAfter > 0 then
            local count, nearestUnread, unreadNames = offscreenSummary(ctx, cells, win.last + 1, #cells, 1)
            viewport[#viewport + 1] = overflowCue(ctx, m, horizontal, false, count, nearestUnread, unreadNames,
                cells[#cells] and cells[#cells].workspace, function(nextCtx) stepViewport(nextCtx, 1) end)
        end
        return panel({ line(viewport) }, ctx, horizontal)
    end

    ctx.state.workspaceViewFirst = nil
    ctx.state.workspaceViewFocusedId = nil
    ctx.state.workspaceViewportScroll = nil
    local spaced = withSeparators(ctx, nodes, cells, m, horizontal)
    local selection = slidingSelection(ctx, cells, nodes, m, GROUP_STEP, horizontal)
    if not selection then
        return panel(spaced, ctx, horizontal)
    end
    return panel({ onScroll = scrollWorkspaces,
        ui.stack{ align = align, selection, line(spaced) } }, ctx, horizontal)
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

-- Non-interactive mini app preview for multi-app inactive workspace clusters:
-- decorative so clicks pass through to the parent workspace tile (keeping hit
-- targets >= 20×20 pt per HIG › Foundations › Controls instead of ~14 pt cells).
local function previewIcon(item, size: number)
    local hidden = item.count > 0 and item.hidden == item.count
    return ui.icon{
        key = "preview-" .. item.id,
        window = item.id,
        w = size,
        h = size,
        radius = math.max(3, math.round(size * 0.25)),
        opacity = if hidden then 0.45 else nil,
        placeholder = "app.dashed",
        decorative = true,
    }
end

-- Compact mini-icon preview for an inactive occupied workspace (iPhone Duo
-- vertical compression): one 18 pt interactive icon for a single app (24×20 pt
-- hit target), or a unified folder-style preview (horizontal pair for 2 apps,
-- 2x2 grid for 3+ apps with a +N tile past 4) where clicking anywhere on the
-- workspace tile switches cleanly to that workspace and expands its full icons.
local function duoMiniCluster(apps, w: number, m)
    local count = #apps
    if count == 1 then
        local size = math.round(m.icon * 0.72)
        local hitH = math.max(20, size + 2)
        return ui.stack{ w = w, h = hitH, opacity = 0.88, miniIcon(apps[1], size, math.max(20, size + 6), hitH) }, hitH
    end
    local gap = 2
    local size = math.max(9, math.floor((w - 8 - gap) / 2))
    local row1 = ui.row{ gap = gap, center = true, decorative = true,
        previewIcon(apps[1], size), previewIcon(apps[2], size) }
    if count == 2 then
        return ui.stack{ w = w, h = size, opacity = 0.88, decorative = true, row1 }, size
    end
    local second
    if count == 3 then
        second = ui.row{ gap = gap, center = true, decorative = true, previewIcon(apps[3], size) }
    elseif count == 4 then
        second = ui.row{ gap = gap, center = true, decorative = true,
            previewIcon(apps[3], size), previewIcon(apps[4], size) }
    else
        local extra = count - 3
        local moreText = if extra > 9 then "9+" else ("+" .. tostring(extra))
        local more = ui.stack{ w = size, h = size, radius = math.max(3, math.round(size * 0.25)),
            fill = "foreground/0.14", decorative = true,
            ui.text{ text = moreText, size = math.max(7, math.round(size * 0.62)),
                weight = "bold", style = "rounded", color = "foreground/0.88", maxWidth = size - 2,
                decorative = true } }
        second = ui.row{ gap = gap, center = true, decorative = true, previewIcon(apps[3], size), more }
    end
    local totalH = size * 2 + gap
    return ui.column{ w = w, h = totalH, gap = gap, center = true, opacity = 0.88, decorative = true,
        row1, second }, totalH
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
                mark.help = nil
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
                opacity = if occupied then 1 else 0.50,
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

    return wrapSelection(ctx, duoCells, duoPills, m, false)
end

function hooks.workspaceGroup(ctx, pills, cells, _style, m)
    -- Every pill is painted by now (workspacePill runs first, in the same
    -- render), so the group drops the render's ctx rather than keep it.
    currentCtx = nil
    if not m.vertical then
        return wrapSelection(ctx, cells, pills, m, true)
    end
    return duoWorkspaceGroup(ctx, pills, cells, m)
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

-- A label's symbol (or text) tone and its hint's: the accent symbol tone
-- when `active` on the display with keyboard focus, SOFT_SYMBOL (and
-- `softHint`) when active on another display, so accent unambiguously marks
-- where keyboard input goes, and `idle` (and HINT_TONE) otherwise.
local function labelTone(ctx, active: boolean, displayFocused: boolean, idle: string, softHint: string): (string, string)
    if active and displayFocused then
        local accent = glass.sidebarActiveSymbol(ctx)
        return accent, accent
    elseif active then
        return SOFT_SYMBOL, softHint
    end
    return idle, HINT_TONE
end

-- A label's shortcut hint: `value` when it is text, else nil.
local function labelHint(value: any): string?
    return if type(value) == "string" and value ~= "" then value else nil
end

-- A workspace header's frame: as wide as the group on the vertical bar, and
-- on a horizontal bar as tall, and as wide as a longer text label needs.
local function markerFrame(ctx, info: nav.Label, m, vertical: boolean, quiet: boolean, size: number,
    weight: string): (number, number)
    local cross = inner(m)
    if vertical then
        return cross, math.round(m.icon * (if quiet then QUIET_LABEL_H else LABEL_H))
    end
    local text = info.text
    if text and (info.long or (utf8.len(text) or #text) > 2) then
        local textSize = if info.long then math.max(10, math.round(size * 0.85)) else size
        local measured = ctx.format.measure(text, { size = textSize, weight = weight })
        return math.clamp(math.ceil(measured) + 8, math.round(cross * 0.72), math.round(cross * 2.4)), cross
    end
    return math.max(18, math.round(cross * 0.72)), cross
end

-- SF Symbols for workspace headers: monochrome by default on Liquid Glass
-- (HIG › Liquid Glass › Color on glass), with only the active workspace on the
-- keyboard-focused display taking the accent color.
function hooks.workspaceMarker(ctx, workspace, style, m, occupied)
    local info = workspaceLabel(workspace.name)
    if not info then
        return nil
    end
    local vertical = style.vertical
    local focused = workspace.focused == true
    -- Empty workspaces stay compact so they take less space; on the vertical
    -- bar inactive occupied headers also step down slightly for Duo hierarchy.
    local compact = not occupied and not focused
    local duoQuiet = vertical and not focused and occupied
    -- Refined header scale matching macOS 27's 13 pt sidebar/toolbar symbols.
    local size = math.round(m.icon * (if compact then (if vertical then 0.50 else QUIET_LABEL_SIZE)
        elseif duoQuiet then QUIET_LABEL_SIZE else LABEL_SIZE))
    local idle = if style.textColor ~= nil then "foreground"
        elseif duoQuiet then QUIET_SYMBOL else WORKSPACE_IDLE
    local color, hintColor = labelTone(ctx, focused, displayHasFocus(ctx, workspace), idle, "foreground/0.9")
    local weight = if focused then "semibold" else "medium"
    local help = string.format("Focus workspace %s", workspace.name)
    if info.shortcut then
        help ..= " (" .. info.shortcut .. ")"
    end

    local frameW, frameH = markerFrame(ctx, info, m, vertical, compact or duoQuiet, size, weight)
    local frame = { w = frameW, h = frameH, target = "workspace " .. workspace.id, help = help }
    if info.text then
        -- A number or a short name, sized like a symbol; a longer name
        -- smaller, cut to fit. Numeric labels use rounded numerals to match
        -- the clock and badge counts.
        local textSize = if info.long then math.max(if vertical then 9 else 10, math.round(size * (if vertical then 0.6 else 0.85)))
            else size
        frame[1] = ui.text{ text = info.text, weight = weight, color = color,
            style = if info.numeric then "rounded" else nil,
            size = textSize,
            maxWidth = frameW - 4 }
        return ui.stack(frame)
    end
    local hint = labelHint(info.hint)
    if hint then
        -- Crossfade and scale between the SF Symbol and its shortcut hint
        -- in place when Hyper is held (mullion.hyper) or OmniWM enters a
        -- keyboard mode (prefix, window, named), keeping the frame size
        -- fixed so there is zero layout shift.
        hintSwap(frame, hintsActive(ctx, style),
            { name = info.symbol, size = size, weight = weight, color = color },
            { text = hint, weight = if focused then "bold" else "semibold",
                style = if string.match(hint, "^%d+$") ~= nil then "rounded" else nil, color = hintColor })
    else
        frame[1] = ui.symbol{ name = info.symbol, size = size, weight = weight, color = color }
    end
    return ui.stack(frame)
end

-- No hairlines between the workspace label and its app icons.
function hooks.workspaceMetrics(ctx, _style, _m)
    findBackgroundTabs(ctx)
    -- tight = true keeps edge spacers at 3 pt, so empty workspaces read as
    -- sleek pills and occupied groups stay tighter internally than the space
    -- between workspaces. showColumnGroups = false suppresses OmniWM's
    -- rectangular column and active-tab outlines, which clash with the capsule
    -- selection lens (background tabs still dim via findBackgroundTabs).
    -- markerAlways ensures the workspace symbol is always at pill[2].
    return { separator = false, indicator = "pills", focusCue = true, tight = true,
        showColumnGroups = false, markerAlways = true }
end

function hooks.workspacePill(pill, workspace, style, m, occupied)
    if style.vertical then
        pill.w = inner(m)
    else
        pill.h = inner(m)
    end
    -- The active workspace's selection lens is the sliding box behind the
    -- groups (slidingSelection), not the group's own; paintGroup clears any
    -- default background and keeps hover/press consistent on both axes.
    paintGroup(pill, false, not currentDisplayFocused, currentCtx, true)
    if workspace.focused then
        -- Selected glass segments hold steady under the pointer (macOS 27 kit).
        pill.hover = nil
    end
    pill.gap = 2
    -- Empty workspaces stay in place but recede, brightening on hover.
    pill.opacity = if occupied or workspace.focused then 1 else 0.50
    pill.hoverOpacity = 1
end

-- Scratchpads: same panel, group shape, spacing and icon hover as workspaces.
function hooks.scratchpadMetrics(ctx, _style, m)
    currentCtx = ctx
    -- The scratchpads widget runs its own copy of this module, where
    -- workspaceMetrics never runs: work out the display's focus here too, or
    -- it stays true and scratchpads look focused on every display.
    currentDisplayFocused = barDisplayFocused(ctx)
    -- Match workspaces' slot sizing and tight edge padding; focusCue
    -- suppresses OmniWM's accent outline border so paintGroup owns selection.
    return { slot = m.slot, edge = 3, gap = 3, focusCue = true }
end

function hooks.scratchpadGroup(ctx, items, style, _m)
    -- Every scratchpad is painted and labelled by now: drop the render's ctx.
    currentCtx = nil
    if #items == 0 then
        return nil -- no empty frame when nothing is in a scratchpad
    end
    items.gap = 4
    return panel(items, ctx, not style.vertical)
end

function hooks.scratchpadPill(node, scratchpad, style, m)
    if style.vertical then
        node.w = inner(m)
    else
        node.h = inner(m)
    end
    paintGroup(node, scratchpad.revealed or scratchpad.focused, not currentDisplayFocused, currentCtx, true)
end

-- App icons keep still under the pointer, like the Dock without
-- magnification (the macOS 27 UI Kit's Dock and toolbars have no hover state).
-- Hidden/inactive scratchpads step down so they don't outweigh the active
-- workspace visually.
function hooks.scratchpadIcon(slot, glyph, _member, scratchpad, style, m)
    local active = scratchpad.revealed or scratchpad.focused
    if style.vertical then
        slot.w = inner(m)
        if not active then
            local size = math.round(m.icon * 0.72)
            glyph.w = size
            glyph.h = size
            glyph.opacity = 0.88
            slot.h = size + 2
        end
    else
        slot.h = inner(m)
        if not active then
            glyph.opacity = 0.86
        end
    end
    slot.radius = 7
    slot.hoverScale = 1
end

function hooks.scratchpadLabel(scratchpad, style, m, _text, _width)
    local vertical = style.vertical
    local active = scratchpad.revealed or scratchpad.focused
    local duoQuiet = vertical and not active
    local color, hintColor = labelTone(currentCtx, active, currentDisplayFocused,
        if duoQuiet then QUIET_SYMBOL else WORKSPACE_IDLE, HINT_TONE)
    local cross = inner(m)
    local w = if vertical then cross else math.max(18, math.round(cross * 0.72))
    local h = if vertical then math.round(m.icon * (if duoQuiet then QUIET_LABEL_H else LABEL_H)) else cross
    local size = math.round(m.icon * (if duoQuiet then QUIET_LABEL_SIZE else LABEL_SIZE))
    local weight = if active then "semibold" else "medium"
    local hints = if currentCtx then vars.read(currentCtx, "mullion.scratchpadHints") else nil
    local info = WORKSPACES[scratchpad.name]
    local hint = labelHint(hints and hints[tostring(scratchpad.id)])
        or labelHint(if type(info) == "table" then info.hint else nil)
    if hint then
        return ui.stack(hintSwap({ w = w, h = h }, hintsActive(currentCtx, style),
            { name = "tray.fill", size = size, weight = weight, color = color },
            { text = hint, weight = if active then "bold" else "semibold", style = "rounded",
                color = hintColor }))
    end
    return ui.stack{ w = w, h = h,
        ui.symbol{ name = "tray.fill", size = size, weight = weight, color = color } }
end

-- The size of a badge on a window icon: at least 9 pt and about half the icon
-- in a narrow slot, else at least `least` and `part` of the icon.
local function badgeSize(m, least: number, part: number): number
    if m.slot < 24 then
        return math.max(9, math.round(m.icon * 0.48))
    end
    return math.max(least, math.round(m.icon * part))
end

-- A count in a capsule at least as wide as it is tall: `props` places and
-- fills the capsule, `label` styles the text (its text, size and style are
-- set here).
local function countCapsule(m, props, label)
    local size = badgeSize(m, 13, 0.52)
    label.size = if size >= 14 then 10 elseif size >= 11 then 9 else 8
    label.style = "rounded"
    local sidePad = if size < 12 then 2 else 3
    props.h, props.radius = size, size / 2
    props[1] = ui.box{ w = size, h = 1 }
    props[2] = ui.row{ ui.box{ w = sidePad, h = 1 }, ui.text(label), ui.box{ w = sidePad, h = 1 } }
    return ui.stack(props)
end

function hooks.scratchpadCount(text, scratchpad, _style, m)
    local active = (scratchpad.revealed or scratchpad.focused) and currentDisplayFocused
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
        local narrow = m.slot < 24
        return ui.box{ align = "topTrailing", dx = if narrow then -1 else -4, dy = if narrow then 1 else 2,
            w = size, h = size, radius = size / 2, fill = "badge",
            shadow = glass.BADGE_SHADOW, shadowRadius = glass.BADGE_SHADOW_RADIUS }
    end
    return countCapsule(m, { align = "topTrailing", dx = -2, dy = -1, fill = "badge",
        shadow = glass.BADGE_SHADOW, shadowRadius = glass.BADGE_SHADOW_RADIUS },
        { text = item.badge, weight = "bold", color = "#FFFFFFFF", maxWidth = inner(m) - 6 })
end

-- Window-count badge as a small neutral disc/capsule: it is information, not
-- an alert, so it stays neutral and leaves the accent to the active workspace.
function hooks.countBadge(text, m)
    -- Bottom-right, so it never covers an app badge (top-right). Lift 2 pt on
    -- horizontal bars so it clears the bottom focused-window dot.
    local vertical = currentCtx == nil or glass.isVertical(currentCtx)
    local narrow = m.slot < 24
    return countCapsule(m, { align = "bottomTrailing", dx = if narrow then 0 else -2,
        dy = if vertical then 0 else -2, fill = "background/0.85",
        shadow = glass.BADGE_SHADOW, shadowRadius = glass.BADGE_SHADOW_RADIUS },
        { text = text, weight = "bold", color = "foreground" })
end

-- Hidden-window badge (Cmd+H): sits at bottom-left so it never collides with
-- notification badges (top-right) or count badges (bottom-right), lifted with
-- a soft shadow instead of a nested material or fractional border.
function hooks.hiddenIndicator(item, m)
    local full = item.count > 0 and item.hidden == item.count
    local vertical = currentCtx == nil or glass.isVertical(currentCtx)
    local narrow = m.slot < 24
    local size = badgeSize(m, 12, 0.50)
    local glyph = math.max(6, math.round(size * 0.56))
    return ui.stack{ align = "bottomLeading", dx = if narrow then 0 else 2, dy = if vertical then 0 else -2,
        w = size, h = size, radius = size / 2,
        fill = if full then "badge" else "background/0.85",
        shadow = glass.BADGE_SHADOW, shadowRadius = glass.BADGE_SHADOW_RADIUS,
        ui.symbol{ name = if full then "eye.slash.fill" else "eye.slash", size = glyph, weight = "semibold",
            color = if full then "#FFFFFFFF" else "secondaryForeground" } }
end

-- Floating windows: a small, quiet marker instead of a full-size glyph and tray.
function hooks.floatingGroup(icons, style, m)
    local symbol = math.max(9, math.round(m.icon * 0.42))
    local vertical = style.vertical
    local pad = if vertical then ui.box{ w = 1, h = 2 } else ui.box{ w = 2, h = 1 }
    local group: { [any]: any } = { gap = 3,
        w = if vertical then inner(m) else nil,
        h = if vertical then nil else inner(m),
        pad,
        ui.symbol{ name = "macwindow.on.rectangle", size = symbol, w = symbol, h = symbol, weight = "medium",
            color = WORKSPACE_IDLE, help = "Floating windows" } }
    for _, icon in ipairs(icons) do
        group[#group + 1] = icon
    end
    group[#group + 1] = if vertical then ui.box{ w = 1, h = 2 } else ui.box{ w = 2, h = 1 }
    local container = if vertical then ui.column(group) else ui.row(group)
    return container, 4 + symbol + #icons * m.slot + (#icons + 2) * 3
end

-- The focused app gets a macOS 27 Dock-style dot cleanly inside the outer
-- edge of the selection lens (leading/trailing on vertical bars, bottom on
-- horizontal bars) while the icon stays dead-center and at the exact same
-- optical size as its neighbors (counteracting OmniWM's 1.1x focus scale,
-- like the macOS Dock without magnification).
function hooks.windowIcon(icon, glyph, item, style, m)
    -- No pressScale here: on this inner node it takes the click, so the
    -- slot's "window focus" never ran. OmniWM's slot has no press motion.
    icon.radius = 7
    icon.hoverScale = 1
    local cross = inner(m)
    if style.vertical then
        icon.w = cross
    else
        icon.h = cross
    end
    if item.focused then
        -- Keep focused icons the same size as unfocused ones (macOS Dock)
        -- so they don't swell toward the lens edges.
        glyph.w = m.icon / 1.1
        glyph.h = m.icon / 1.1
        -- Center a 2.2 pt dot (2.42 pt at 1.1x focus scale) in the gutter
        -- between the selection lens border and the centered app icon,
        -- compensating for OmniWM's 1.1x scale around the slot center.
        local dotSize = 2.2
        local gutter = math.max(2, (cross - m.icon) / 2)
        local unscaledCenter = cross / 2 - (cross / 2 - gutter / 2) / 1.1
        local dotInset = math.max(if style.vertical then 1.5 else 1.0, unscaledCenter - dotSize / 2)
        local dotColor = if currentDisplayFocused then "foreground/0.96" else "foreground/0.40"
        local dark = not glass.isLight(currentCtx)
        local dotShadow = currentDisplayFocused and dark
        local dot: { [any]: any } = {
            w = dotSize, h = dotSize, radius = dotSize / 2,
            fill = dotColor,
            shadow = if dotShadow then glass.BADGE_SHADOW else nil,
            shadowRadius = if dotShadow then 1.5 else nil,
            decorative = true,
        }
        if style.vertical then
            local right = style.position == "right"
            dot.align = if right then "trailing" else "leading"
            dot.dx = if right then -dotInset else dotInset
        else
            dot.align = "bottom"
            dot.dy = -dotInset
        end
        icon[#icon + 1] = ui.box(dot)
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
