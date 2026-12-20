-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- The workspace capsule on its glass panel (workspace-hooks.luau), and its
-- overflow viewport: when the groups do not fit the bar's room, a window of
-- them with scroll-edge cues at either end that step it, lit with the badge
-- colour when an off-screen workspace has an unread badge. The window's
-- arithmetic is in workspace-nav.luau.

local glass = require("./glass")
local util = require("./util")
local nav = require("./workspace-nav")
local capsule = require("./workspace-capsule")

local overflow = {}

local inner, panel = glass.inner, glass.panel
local GROUP_STEP, SCROLL_POINTS = capsule.GROUP_STEP, capsule.SCROLL_POINTS
local slidingSelection, withSeparators = capsule.slidingSelection, capsule.withSeparators

-- The least length of a capsule that scrolls because the bar has no room
-- for it, and the geometry of the top/bottom (or left/right) scroll-edge cues
-- (workspace-nav.luau).
local MIN_SCROLL_LENGTH = 40
local CUE_THICKNESS, CUE_SEP_SLOT, CUE_SPAN = nav.CUE_THICKNESS, nav.CUE_SEP_SLOT, nav.CUE_SPAN
local MIN_CUED_LENGTH = nav.MIN_CUED_LENGTH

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
        if workspace and capsule.hasUnreadBadge(ctx, workspace) then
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
local function overflowCue(
    ctx,
    m,
    horizontal: boolean,
    leading: boolean,
    count: number,
    nearestUnread,
    unreadNames: { string },
    onStep
)
    local cross = inner(m)
    local hasUnread = nearestUnread ~= nil
    local key = if leading then "ws-overflow-lead" else "ws-overflow-trail"
    local symbolName = if horizontal
        then (if leading then "chevron.compact.left" else "chevron.compact.right")
        else (if leading then "chevron.compact.up" else "chevron.compact.down")
    local symbolSize = if cross < 28 then 10 else 11
    local dir = if horizontal then (if leading then "left" else "right") else (if leading then "above" else "below")
    local help = string.format("%d %s %s", count, if count == 1 then "workspace" else "workspaces", dir)
    if #unreadNames > 0 then
        local listed = if #unreadNames <= 2
            then table.concat(unreadNames, ", ")
            else string.format("%s, %s +%d", unreadNames[1], unreadNames[2], #unreadNames - 2)
        help ..= " · Unread in " .. listed
    end

    local dotProps: { [any]: any } = {
        key = key .. "-dot",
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

    local btnSpan = nav.cueButtonSpan(cross)
    local btnProps: { [any]: any } = {
        key = key .. "-btn",
        w = if horizontal then CUE_THICKNESS else btnSpan,
        h = if horizontal then btnSpan else CUE_THICKNESS,
        radius = CUE_THICKNESS / 2,
        hover = glass.HOVER,
        help = help,
        onClick = onStep,
        ui.symbol {
            key = key .. "-glyph",
            name = symbolName,
            size = symbolSize,
            weight = "bold",
            color = if hasUnread then "badge" else "secondaryForeground",
            animate = glass.GENTLE,
            decorative = true,
        },
        glass.badgeDot(4.5, dotProps, ctx),
    }
    local button = ui.stack(glass.pressable(btnProps))

    local rule = glass.insetRule(
        ctx,
        cross,
        horizontal,
        { fill = if hasUnread then "badge/0.35" else glass.separatorFor(ctx), animate = glass.GENTLE }
    )
    local sepSlot = ui.stack {
        key = key .. "-sep",
        w = if horizontal then CUE_SEP_SLOT else cross,
        h = if horizontal then cross else CUE_SEP_SLOT,
        decorative = true,
        rule,
    }

    local line = if horizontal then ui.row else ui.column
    if leading then
        return line { key = key, gap = 0, button, sepSlot }
    end
    return line { key = key, gap = 0, sepSlot, button }
end

-- The spaced groups of an overflowing capsule with the sliding selection
-- lens behind them, scrolling natively within `length` when given. The
-- capsule's own scroll handler stays off: the overflow viewport steps instead.
local function scrollBody(ctx, cells, nodes, m, horizontal: boolean, length: number?)
    local line = if horizontal then ui.row else ui.column
    local spaced = withSeparators(ctx, nodes, cells, m, horizontal)
    spaced.onScroll = nil
    local selection = slidingSelection(ctx, cells, nodes, m, GROUP_STEP, horizontal)
    local body = if selection
        then ui.stack { align = if horizontal then "leading" else "top", selection, line(spaced) }
        else line(spaced)
    if length then
        local scroller: { [any]: any } = { scroll = true, body }
        if horizontal then
            scroller.w = length
        else
            scroller.h = length
        end
        body = line(scroller)
    end
    return body
end

-- The spaced groups on their glass panel, with the sliding selection lens
-- behind them when there is one: a column on the vertical bar, and on a
-- horizontal bar a row with fading vertical hairlines and a horizontally
-- gliding lens. When the capsule overflows `workspacesRoom`, shows a windowed
-- viewport with top/bottom (or left/right) overflow cues that light up with
-- the badge color when an off-screen workspace has an unread dot.
function overflow.wrap(ctx, cells, nodes, m, horizontal: boolean)
    local line = if horizontal then ui.row else ui.column
    local align = if horizontal then "leading" else "top"
    local room = ctx.data.bar and ctx.data.bar.workspacesRoom
    local contentLength, lengths = groupLengths(cells, GROUP_STEP)
    local capsulePad = glass.capsulePad(ctx) * 2
    if
        type(room) == "number"
        and room > 0
        and contentLength ~= nil
        and lengths ~= nil
        and contentLength + capsulePad > room
    then
        local innerLength = math.max(MIN_SCROLL_LENGTH, room - capsulePad)
        if innerLength < MIN_CUED_LENGTH then
            -- Tiny room fallback: native scroll without edge caps.
            return panel({ scrollBody(ctx, cells, nodes, m, horizontal, innerLength) }, ctx, horizontal)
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

        local body = scrollBody(
            ctx,
            visibleCells,
            visibleNodes,
            m,
            horizontal,
            if win.overflowsSingle then math.max(16, win.bodyBudget) else nil
        )

        local function stepViewport(nextCtx, delta: number)
            local cur = if type(nextCtx.state.workspaceViewFirst) == "number"
                then nextCtx.state.workspaceViewFirst
                else win.first
            nextCtx.state.workspaceViewFirst = nav.stepWindow(lengths, GROUP_STEP, innerLength, CUE_SPAN, cur, delta)
        end

        local function scrollViewport(nextCtx, event)
            local steps = util.scrollSteps(nextCtx, "workspaceViewportScroll", event, SCROLL_POINTS)
            if steps ~= 0 then
                stepViewport(nextCtx, -steps)
            end
        end

        local viewport: { [any]: any } = { gap = 0, onScroll = scrollViewport, animate = glass.SPRING }
        if win.hiddenBefore > 0 then
            local count, nearestUnread, unreadNames = offscreenSummary(ctx, cells, win.first - 1, 1, -1)
            viewport[#viewport + 1] = overflowCue(
                ctx,
                m,
                horizontal,
                true,
                count,
                nearestUnread,
                unreadNames,
                function(nextCtx)
                    stepViewport(nextCtx, -1)
                end
            )
        end
        viewport[#viewport + 1] = body
        if win.hiddenAfter > 0 then
            local count, nearestUnread, unreadNames = offscreenSummary(ctx, cells, win.last + 1, #cells, 1)
            viewport[#viewport + 1] = overflowCue(
                ctx,
                m,
                horizontal,
                false,
                count,
                nearestUnread,
                unreadNames,
                function(nextCtx)
                    stepViewport(nextCtx, 1)
                end
            )
        end
        return panel({ animate = glass.SPRING, line(viewport) }, ctx, horizontal)
    end

    ctx.state.workspaceViewFirst = nil
    ctx.state.workspaceViewFocusedId = nil
    ctx.state.workspaceViewportScroll = nil
    local spaced = withSeparators(ctx, nodes, cells, m, horizontal)
    local selection = slidingSelection(ctx, cells, nodes, m, GROUP_STEP, horizontal)
    if not selection then
        return panel(spaced, ctx, horizontal)
    end
    return panel({ ui.stack { align = align, selection, line(spaced) } }, ctx, horizontal)
end

return table.freeze(overflow)
