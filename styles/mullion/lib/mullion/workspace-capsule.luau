-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- The workspace capsule's shared parts (workspace-hooks.luau): the sliding
-- selection lens, the hairlines between the groups, and whether a workspace
-- has an unread badge. The overflow viewport (workspace-overflow.luau) and
-- Duo's compression (workspace-duo.luau) build on them.

local glass = require("./glass")
local render = require("./workspace-render")

local capsule = {}

local inner, paintGroup = glass.inner, glass.paintGroup

-- Trackpad points per workspace step; a mouse wheel notch is one step.
local SCROLL_POINTS = 30
capsule.SCROLL_POINTS = SCROLL_POINTS

-- The active workspace's lens as one shape behind the groups, which glides
-- (and stretches a little) to the next active workspace instead of fading
-- out on one group and in on another. cells gives each group's length along
-- the bar; stepGap is the distance from one group's end to the next's start.
local SLIDE = table.freeze({ response = 0.28, bounce = 0.10 })
local DIVIDER_GAP = 2
local DIVIDER_SLOT = 1
-- From one group's end to the next's start: a gap, the hairline, a gap.
capsule.GROUP_STEP = DIVIDER_GAP * 2 + DIVIDER_SLOT

function capsule.slidingSelection(ctx, cells, pills, m, stepGap: number, horizontal: boolean?)
    -- A lone workspace needs no lens: there is nothing to pick it from, and
    -- inside the capsule it only read as a second outline.
    if #cells <= 1 then
        return nil
    end
    local offset, active, activeIndex, activeAway, measured = 0, nil, nil, false, true
    for index, cell in cells do
        local length = cell.length
        if cell.workspace.focused then
            activeAway = not render.displayHasFocus(ctx, cell.workspace)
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
            paintGroup(pill, true, activeAway, ctx)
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

-- Whether any window on `workspace` has an unread badge (and badges are on).
function capsule.hasUnreadBadge(ctx, workspace): boolean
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

-- Subtle inset hairlines between the groups, fading out next to the active
-- lens without shifting layout (as in macOS 27's floating toolbar segmented
-- controls).
function capsule.withSeparators(ctx, nodes, cells, m, horizontal: boolean?)
    local cross = inner(m)
    local spaced: { [any]: any } = { gap = DIVIDER_GAP }
    for index, node in ipairs(nodes) do
        spaced[#spaced + 1] = node
        if index < #nodes then
            local hide = (cells[index] and cells[index].workspace.focused)
                or (cells[index + 1] and cells[index + 1].workspace.focused)
            local rule =
                glass.insetRule(ctx, cross, horizontal, { opacity = if hide then 0 else 1, animate = glass.GENTLE })
            spaced[#spaced + 1] = ui.stack {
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

return table.freeze(capsule)
