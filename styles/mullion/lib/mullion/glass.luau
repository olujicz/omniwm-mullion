-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Mullion's Liquid Glass: the capsules, their colours, sizes and motion,
-- shared by the workspace hooks (workspace-hooks.luau), the bottom pills
-- and tiles (pills.luau) and the skin itself (lib/look.luau).

local glass = {}

-- Liquid Glass, like macOS 27: the bar itself is transparent
-- (transparentBackground in shell.luau), and the workspaces and the bottom
-- controls float directly over the wallpaper on native Liquid Glass capsules
-- (NSGlassEffectView). The material draws its own specular rim and shadow;
-- manual borders or shadows on top double the rim at the corners.
-- The tint under the glyphs follows the appearance. In Light Mode a faint
-- white (12%) keeps dark glyphs readable without turning the glass chalky.
-- In Dark Mode the light-grey glyphs need more: over a white wallpaper they
-- nearly vanished at 12%, so the glass takes a darker tint (30%). The tall
-- workspace column, which crosses the most wallpaper and holds the most small
-- symbols, gets a little more in both (16% and 40%).
local TINT = table.freeze({ light = "background/0.12", dark = "background/0.3" })
local COLUMN_TINT = table.freeze({ light = "background/0.16", dark = "background/0.4" })

local function tint(ctx, tints): string
    local appearance = ctx and ctx.data.appearance
    return if appearance == "light" then tints.light else tints.dark
end
-- Hints in secondary grey: muted grey was too faint at 10 pt on glass.
glass.IDLE_SYMBOL, glass.IDLE_HINT = "secondaryForeground", "secondaryForeground"

-- Hairline width for a bar this wide. 0.5 pt is one pixel on Retina, but half
-- a pixel on a 1x display such as a 1080p monitor, where it blurs into a faint,
-- broken edge. OmniWM doesn't tell styles the display's scale, so the bar width
-- stands in for it: 48 pt and wider is the width for a 1x display
-- (docs/bar-size.md) and gets a 1 pt hairline, one pixel there too. The 44 pt
-- default and anything narrower are taken as Retina.
function glass.hairline(style): number
    return if style and (style.height or 44) >= 48 then 1 else 0.5
end

-- ctx: the widget's context, for the appearance; without one the glass
-- takes the Dark Mode tint.
function glass.props(items, ctx)
    items.material = "glass"
    items.fill = tint(ctx, TINT)
    items.radius = 16 -- generous macOS 27 capsule curve
    items.pad = 3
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

-- Tile corners: 13 = the capsule's 16 minus its 3 pt padding, so tiles follow
-- the capsule's curve concentrically.
glass.RADIUS = 13

-- Selection on the glass: the active workspace is an accent-tinted lens with
-- a white symbol and number (no nested glass-on-glass). Other groups stay bare
-- until hovered.
glass.HOVER, glass.SELECTED = "foreground/0.12", "accent/0.65"
glass.SEL_SYMBOL, glass.SEL_HINT = "accentForeground", "accentForeground"

-- Motion, after the taut Liquid Glass feel of macOS 27 Control Center and Dock:
-- crisp springs instead of fixed fades; buttons dip slightly while held.
glass.SPRING = table.freeze({ response = 0.26, bounce = 0.14 })
glass.GENTLE = table.freeze({ response = 0.24, bounce = 0.08 })
glass.PRESS = 0.94

-- A soft shadow under large text on dark glass.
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
    props.appear = { opacity = 0, scale = 0.85, animate = glass.SPRING }
    props.exit = { opacity = 0, scale = 0.85, animate = glass.GENTLE }
    return props
end

-- Column shared by the workspaces and scratchpads: one glass capsule, with
-- a steadier tint than the bottom capsules (COLUMN_TINT above).
function glass.panel(items, ctx)
    items.pad = 0
    glass.props(items, ctx)
    items.fill = tint(ctx, COLUMN_TINT)
    return ui.column(items)
end

-- Group look shared by workspaces and scratchpads: accent fill when active
-- (no nested glass material or border), bare otherwise.
function glass.paintGroup(node, active)
    node.radius = glass.RADIUS
    if active then
        node.fill = glass.SELECTED
    end
    node.hover = glass.HOVER
    -- The selection glides between workspaces; a click dips the group.
    glass.pressable(node, 0.96)
end

-- Height of a one-symbol tile in the bottom pills (see widgets/controls).
function glass.tileHeight(w: number): number
    return math.round(w * 0.8)
end

return table.freeze(glass)
