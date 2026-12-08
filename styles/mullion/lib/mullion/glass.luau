-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Mullion's Liquid Glass: the capsules, their colours, sizes and motion,
-- shared by the workspace hooks (workspace-hooks.luau), the bottom pills
-- and tiles (pills.luau) and the skin itself (lib/look.luau).

local glass = {}

-- Liquid Glass, like the macOS 26 Dock: the bar itself is only a faint frost
-- (backgroundOpacity in shell.luau), and the workspaces and the bottom
-- controls each sit on a dark-tinted glass capsule with a faint light rim and
-- a soft shadow. The frost is too faint to show the bar's square corners, so
-- they don't clash with the rounded shapes.
-- A light tint (40%), like the Dock: the glass blur keeps busy wallpapers
-- in the background, and the wallpaper's colour still shows through.
local GLASS_TINT = "background/0.4"
-- Hints in secondary grey: muted grey was too faint at 10 pt on dark glass.
glass.IDLE_SYMBOL, glass.IDLE_HINT = "secondaryForeground", "secondaryForeground"

-- Rim width for a bar this wide. 0.5 pt is one pixel on Retina, but half a
-- pixel on a 1x display such as a 1080p monitor, where it blurs into a faint,
-- broken edge. OmniWM doesn't tell styles the display's scale, so the bar width
-- stands in for it: 48 pt and wider is the width for a 1x display
-- (docs/bar-size.md) and gets a 1 pt rim, one pixel there too. The 44 pt
-- default and anything narrower are taken as Retina.
function glass.hairline(style): number
    return if style and (style.height or 44) >= 48 then 1 else 0.5
end

function glass.props(items, style)
    items.material = "glass"
    items.fill = GLASS_TINT
    items.radius = 12 -- rounded rectangle like the windows beside it, not a full pill
    items.pad = 3
    items.border = "foreground/0.24"
    items.borderWidth = glass.hairline(style)
    items.shadow = "#00000059"
    items.shadowRadius = 8
    return items
end

-- The bar is 44 pt wide and the default item 40 pt. Tiles are 32 pt, just
-- wider than the 30.8 pt icon slot; with the capsule's 3 pt padding the glass
-- is 38 pt wide.
local INSET = 8
function glass.inner(m) return m.item - INSET end

-- Inner width of the bottom pills, from the bar width like the workspace
-- metrics (item = bar width - 4), so the pills line up with the workspace tiles.
function glass.pillWidth(ctx)
    return math.max(16, ctx.data.bar.style.height - 4) - INSET
end

-- Tile corners: 9 = the capsule's 12 minus its 3 pt padding, so tiles follow
-- the capsule's curve.
glass.RADIUS = 9

-- Selection like a glass button: the active workspace is blue-tinted glass
-- with a white symbol and number; the focused app sits on a lighter plate.
-- Other groups stay bare until hovered; hover is strong enough to read on glass.
glass.HOVER, glass.SELECTED, glass.FOCUSED = "foreground/0.16", "accent/0.45", "accentForeground/0.25"
glass.SEL_SYMBOL, glass.SEL_HINT = "accentForeground", "accentForeground"

-- Motion, after the Liquid Glass feel of the Dock and Control Center:
-- springs instead of fixed fades. SPRING settles quickly with a small
-- overshoot; buttons dip to PRESS while held, like a pressed glass key.
glass.SPRING = table.freeze({ response = 0.32, bounce = 0.3 })
glass.GENTLE = table.freeze({ response = 0.28, bounce = 0.12 })
glass.PRESS = 0.92

-- A soft shadow under large text on the glass.
glass.TEXT_SHADOW = "#00000040"
glass.TEXT_LIFT = table.freeze({ x = 0, y = 1 })

-- Adds press and hover motion to a button's props.
function glass.pressable(props, scale: number?)
    props.pressScale = scale or glass.PRESS
    props.pressAnimate = glass.SPRING
    props.animate = props.animate or glass.GENTLE
    return props
end

-- Tiles and pills that come and go (alerts, the AirPods and mic pills,
-- menu bar tiles) grow in from slightly smaller and fade, and leave the
-- same way, instead of popping.
function glass.presence(props)
    props.appear = { opacity = 0, scale = 0.8, animate = glass.SPRING }
    props.exit = { opacity = 0, scale = 0.8, animate = glass.GENTLE }
    return props
end

-- Column shared by the workspaces and scratchpads: one glass capsule.
-- Darker than the bottom capsules (55%): it is tall and crosses more of
-- the wallpaper, and holds the most small symbols and hints.
function glass.panel(items, style)
    items.pad = 0
    glass.props(items, style)
    items.fill = "background/0.55"
    return ui.column(items)
end

-- Group look shared by workspaces and scratchpads: tinted glass with a light
-- rim when active, bare otherwise.
function glass.paintGroup(node, active, style)
    node.radius = glass.RADIUS
    if active then
        node.material = "glass"
        node.fill = glass.SELECTED
        node.border = "foreground/0.28"
        node.borderWidth = glass.hairline(style)
    end
    -- Hover: frosted glass, bright enough to read on the glass capsule.
    node.hover = glass.HOVER
    node.hoverMaterial = "glass"
    -- The selection glides between workspaces; a click dips the group.
    glass.pressable(node, 0.96)
end

-- Height of a one-symbol tile in the bottom pills (see widgets/controls).
function glass.tileHeight(w: number): number
    return math.round(w * 0.8)
end

return table.freeze(glass)
