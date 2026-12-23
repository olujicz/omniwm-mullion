-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Skin hooks for the workspaces and scratchpads on the vertical bar: one
-- tall glass capsule, the active workspace's selection lens sliding between
-- groups, SF Symbol or text labels, and the window icons, badges and floating
-- windows inside the groups. lib/look.luau passes them into skin(). The
-- parts live beside this file:
-- * workspace-render.luau: display focus, and the render state the hooks
--   OmniWM calls without a ctx rely on (the hook order, documented there);
-- * workspace-capsule.luau: the selection lens, hairlines and scrolling;
-- * workspace-overflow.luau: the capsule's panel and overflow viewport;
-- * workspace-duo.luau: the vertical bar's Duo compression;
-- * workspace-marks.luau: workspace and scratchpad labels, shortcut hints;
-- * workspace-badges.luau: badges on window icons and scratchpads.

local glass = require("./glass")
local render = require("./workspace-render")
local overflow = require("./workspace-overflow")
local duo = require("./workspace-duo")
local marks = require("./workspace-marks")
local badges = require("./workspace-badges")

local inner, panel, paintGroup = glass.inner, glass.panel, glass.paintGroup

local hooks = {}

function hooks.workspaceGroup(ctx, pills, cells, _style, m)
    -- Every pill is painted by now (workspacePill runs first, in the same
    -- render), so the group drops the render's ctx rather than keep it.
    render.finish()
    if not m.vertical then
        return overflow.wrap(ctx, cells, pills, m, true)
    end
    return duo.group(ctx, pills, cells, m)
end

hooks.workspaceMarker = marks.workspaceMarker

-- No hairlines between the workspace label and its app icons.
function hooks.workspaceMetrics(ctx, _style, _m)
    render.begin(ctx)
    render.findBackgroundTabs(ctx)
    -- tight = true keeps edge spacers at 3 pt, so empty workspaces read as
    -- sleek pills and occupied groups stay tighter internally than the space
    -- between workspaces. showColumnGroups = false suppresses OmniWM's
    -- rectangular column and active-tab outlines, which clash with the capsule
    -- selection lens (background tabs still dim via findBackgroundTabs).
    -- markerAlways ensures the workspace symbol is always at pill[2].
    return {
        separator = false,
        indicator = "pills",
        focusCue = true,
        tight = true,
        showColumnGroups = false,
        markerAlways = true,
    }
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
    paintGroup(pill, false, not render.displayFocused, render.ctx)
    if workspace.focused then
        -- Selected glass segments hold steady under the pointer (macOS 27 kit).
        pill.hover = nil
    end
    pill.gap = 2
    -- Empty workspaces stay in place but recede, brightening on hover.
    pill.opacity = if occupied or workspace.focused then 1 else glass.emptyWorkspaceOpacity(render.ctx)
    pill.hoverOpacity = 1
end

-- Scratchpads: same panel, group shape, spacing and icon hover as workspaces.
function hooks.scratchpadMetrics(ctx, _style, m)
    -- The scratchpads widget runs its own copy of these modules, where
    -- workspaceMetrics never runs: begin works out the display's focus here
    -- too, or it stays true and scratchpads look focused on every display.
    render.begin(ctx)
    -- Match workspaces' slot sizing and tight edge padding; focusCue
    -- suppresses OmniWM's accent outline border so paintGroup owns selection.
    -- OmniWM fills m.slot only after this hook (falling back to the icon
    -- size), so the slot is worked out from the scaled icon: look.px is
    -- linear, size × bar scale, then centred at 1x.
    local slot = glass.centred(ctx, m.icon * glass.SIZE.slot / glass.SIZE.icon, glass.pillWidth(ctx))
    return { slot = slot, edge = 3, gap = 3, focusCue = true }
end

function hooks.scratchpadGroup(ctx, items, style, _m)
    -- Every scratchpad is painted and labelled by now: drop the render's ctx.
    render.finish()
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
    paintGroup(node, scratchpad.revealed or scratchpad.focused, not render.displayFocused, render.ctx)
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

hooks.scratchpadLabel = marks.scratchpadLabel
hooks.scratchpadCount = badges.scratchpadCount
hooks.notificationBadge = badges.notificationBadge
hooks.countBadge = badges.countBadge
hooks.hiddenIndicator = badges.hiddenIndicator

-- Floating windows: a small, quiet marker instead of a full-size glyph and tray.
function hooks.floatingGroup(icons, style, m)
    local symbol = math.max(11, math.round(m.icon * 0.46))
    local vertical = style.vertical
    local pad = if vertical then ui.box { w = 1, h = 2 } else ui.box { w = 2, h = 1 }
    local group: { [any]: any } = {
        gap = 3,
        w = if vertical then inner(m) else nil,
        h = if vertical then nil else inner(m),
        pad,
        ui.symbol {
            name = "macwindow.on.rectangle",
            size = symbol,
            w = symbol,
            h = symbol,
            weight = "medium",
            color = marks.WORKSPACE_IDLE,
            help = "Floating windows",
        },
    }
    for _, icon in ipairs(icons) do
        group[#group + 1] = icon
    end
    group[#group + 1] = if vertical then ui.box { w = 1, h = 2 } else ui.box { w = 2, h = 1 }
    local container = if vertical then ui.column(group) else ui.row(group)
    return container, 4 + symbol + #icons * m.slot + (#icons + 2) * 3
end

-- How much of an app icon's canvas its squircle fills (macOS's icon grid:
-- 824 of 1024 points).
local ICON_ART = 0.8

-- The focused app gets a macOS 27 Dock-style dot cleanly inside the outer
-- edge of the selection lens (leading/trailing on vertical bars, bottom on
-- horizontal bars) while the icon stays dead-center and at the exact same
-- optical size as its neighbors (counteracting OmniWM's 1.1x focus scale,
-- like the macOS Dock without magnification).
function hooks.windowIcon(icon, glyph, item, style, m)
    -- No pressScale here: on this inner node it takes the click, so the
    -- slot's "window focus" never ran. OmniWM's slot has no press motion.
    icon.radius = 7
    icon.hoverScale = 1.06
    icon.hoverAnimate = "smooth"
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
        -- Center a 3.0 pt dot (3.3 pt at 1.1x focus scale, closer to the
        -- macOS 27 Dock's 4 pt indicator) in the gutter between the selection
        -- lens border and the centered app icon, compensating for OmniWM's
        -- 1.1x scale around the slot center.
        -- The gutter runs to the visible squircle, not the icon's canvas:
        -- app icons fill ICON_ART of it, so measuring from the canvas put
        -- the dot against the lens rim.
        local dotSize = 3.0
        local gutter = math.max(2, (cross - m.icon * ICON_ART) / 2)
        local unscaledCenter = cross / 2 - (cross / 2 - gutter / 2) / 1.1
        local dotInset = math.max(if style.vertical then 1.5 else 1.0, unscaledCenter - dotSize / 2)
        local dotColor = if render.displayFocused then "foreground/0.96" else "foreground/0.40"
        local dark = not glass.isLight(render.ctx)
        local dotShadow = render.displayFocused and dark
        local dot: { [any]: any } = {
            w = dotSize,
            h = dotSize,
            radius = dotSize / 2,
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
    if render.backgroundTab[item.id] then
        icon.opacity = 0.72
        icon.hoverOpacity = 1
    end
end

return table.freeze(hooks)
