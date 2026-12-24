-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Badges on the bar's window icons and scratchpads (hooks that
-- workspace-hooks.luau hands on): unread badges, window counts, the hidden
-- window marker and the scratchpad count. Counts are 10 pt, the text floor
-- (tests/text-floor.test.luau). OmniWM passes these hooks no ctx: where one
-- is needed, it is the render's (workspace-render.luau).

local glass = require("./glass")
local render = require("./workspace-render")

local badges = {}

local inner = glass.inner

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
-- set here). The count is 10 pt, the text floor, in a capsule `size` tall:
-- 14 pt or more.
local COUNT_TEXT, COUNT_BADGE = 10, 14

local function countCapsule(size: number, props, label)
    props.h, props.radius = size, size / 2
    props[1] = ui.box { w = size, h = 1 }
    label.size, label.style = COUNT_TEXT, "rounded"
    label.fontSmoothing = glass.fontSmoothing(render.ctx)
    props[2] = ui.row { ui.box { w = 3, h = 1 }, ui.text(label), ui.box { w = 3, h = 1 } }
    return ui.stack(props)
end

-- A count badge on a window icon: 14 pt or about half the icon. In a narrow
-- slot (horizontal bars) the badge would be smaller
-- than that, too small for a 10 pt count, so there is none (nil).
local function iconBadgeSize(m): number?
    local size = badgeSize(m, COUNT_BADGE, 0.52)
    return if size >= COUNT_BADGE then size else nil
end

-- The scratchpad count stands beside its tray, not on an icon, so it is
-- never too narrow for its number.
function badges.scratchpadCount(text, scratchpad, _style, _m)
    local active = (scratchpad.revealed or scratchpad.focused) and render.displayFocused
    return countCapsule(COUNT_BADGE, { fill = if active then "accent/0.18" else glass.FILL.strong }, {
        text = text,
        weight = "semibold",
        color = if active then glass.sidebarActiveSymbol(render.ctx) else "foreground",
    })
end

-- App badges (unread etc.) sit at the icon's top-right corner like the Dock,
-- lifted with a soft shadow rather than a heavy opaque outline ring.
-- The focused app shows none: you are already looking at it. Dots are small
-- (about 6 pt on a 44 pt bar) so a column of badged apps doesn't read as an alarm.
function badges.notificationBadge(item, mode, m)
    if item.focused then
        return nil
    end
    -- Where a count does not fit, the unread badge is the dot.
    local size = iconBadgeSize(m)
    if mode == "dot" or size == nil then
        local dot = math.max(5, math.round(m.icon * 0.22))
        local narrow = m.slot < 24
        return glass.badgeDot(
            dot,
            { align = "topTrailing", dx = if narrow then -1 else -4, dy = if narrow then 1 else 2 }
        )
    end
    return countCapsule(size, {
        align = "topTrailing",
        dx = -2,
        dy = -1,
        fill = "badge",
        shadow = glass.BADGE_SHADOW,
        shadowRadius = glass.BADGE_SHADOW_RADIUS,
    }, { text = item.badge, weight = "bold", color = "accentForeground", maxWidth = inner(m) - 6 })
end

-- Window-count badge as a small neutral disc/capsule: it is information, not
-- an alert, so it stays neutral and leaves the accent to the active workspace.
function badges.countBadge(text, m)
    -- Bottom-right, so it never covers an app badge (top-right). Lift 2 pt on
    -- horizontal bars so it clears the bottom focused-window dot.
    -- Where a count does not fit there is no badge: an empty disc would say
    -- nothing. (nil would bring back OmniWM's own badge, so an empty box.)
    local size = iconBadgeSize(m)
    if size == nil then
        return ui.box { w = 1, h = 1, decorative = true }
    end
    local vertical = render.ctx == nil or glass.isVertical(render.ctx)
    return countCapsule(size, {
        align = "bottomTrailing",
        dx = -2,
        dy = if vertical then 0 else -2,
        fill = "background/0.85",
        shadow = glass.BADGE_SHADOW,
        shadowRadius = glass.BADGE_SHADOW_RADIUS,
    }, { text = text, weight = "bold", color = "foreground" })
end

-- Hidden-window badge (Cmd+H): sits at bottom-left so it never collides with
-- notification badges (top-right) or count badges (bottom-right), lifted with
-- a soft shadow instead of a nested material or fractional border. Uses a calm
-- neutral disc (reserving red "badge" strictly for unread alerts per HIG).
function badges.hiddenIndicator(item, m)
    local full = item.count > 0 and item.hidden == item.count
    local vertical = render.ctx == nil or glass.isVertical(render.ctx)
    local narrow = m.slot < 24
    local size = badgeSize(m, 12, 0.50)
    local glyph = math.max(6, math.round(size * 0.56))
    return ui.stack {
        align = "bottomLeading",
        dx = if narrow then 0 else 2,
        dy = if vertical then 0 else -2,
        w = size,
        h = size,
        radius = size / 2,
        fill = "background/0.85",
        shadow = glass.BADGE_SHADOW,
        shadowRadius = glass.BADGE_SHADOW_RADIUS,
        ui.symbol {
            name = if full then "eye.slash.fill" else "eye.slash",
            size = glyph,
            weight = "semibold",
            color = if full then "foreground" else "secondaryForeground",
        },
    }
end

return table.freeze(badges)
