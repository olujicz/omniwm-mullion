-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
-- Copyright (C) 2026 olujicz
--
-- Modified by olujicz: 2026-12-07 to 2026-12-10.
-- OmniWM's Default notification style. Local change: Notifications is drawn
-- inside the consolidated Utilities capsule (widgets/utilities) when the macOS
-- menu bar hides, so the stock notifications widget renders as a 1×1 anchor
-- for "shell toggle notifications" while keeping Mullion's popover styling.

local look = require("./look")

local function bar(_ctx, _props)
    return ui.box{ w = 1, h = 1 }
end

-- Notification Center buttons, after the macOS 27 UI Kit's over-glass
-- Regular push button: 24 pt capsules, 13 pt medium labels, 12 pt sides
-- (the kit's 16, less for the narrow panel), white 17% (black in Light Mode)
-- and 25% while pressed. Send is the kit's default button: solid accent with
-- a white label. "×" stays a compact circular dismiss glyph.
local function button(title: string, action, enabled: boolean?)
    local active = enabled ~= false
    if title == "×" then
        local props = { w = 22, h = 22, radius = 11, fill = "foreground/0.07",
            hover = if active then "foreground/0.14" else nil,
            pressFill = if active then "foreground/0.20" else nil,
            opacity = if active then 1 else 0.35, onClick = if active then action else nil,
            help = "Close",
            look.glyph{ name = "xmark", size = 10, weight = "semibold", color = "secondaryForeground" } }
        return ui.stack(if active then look.pressable(props) else props)
    end
    local prominent = title == "Send"
    local props = { h = 24, radius = 12, gap = 0,
        fill = if prominent then "accent" else "foreground/0.17",
        hover = if not active then nil elseif prominent then "accent/0.86" else "foreground/0.21",
        pressFill = if not active then nil elseif prominent then "accent/0.72" else "foreground/0.25",
        opacity = if active then 1 else 0.4, onClick = if active then action else nil,
        ui.box{ w = 12, h = 1 },
        look.text{ text = title, size = 13, weight = "medium",
            color = if prominent then "accentForeground" else "foreground" },
        ui.box{ w = 12, h = 1 } }
    return ui.row(if active then look.pressable(props, 0.96) else props)
end

-- Notification cards match look.group's 14 pt curve so they sit cleanly
-- concentric inside the 20 pt panel without pinching the 18 pt app icon or
-- 22 pt close button; nested reply composers step down concentrically to 10 pt.
local function group(props, details)
    props.radius = if details then 10 else 14
    return look.group(props, details)
end

return require("./notification-presentation")({
    scale = look.scale,
    bar = bar,
    icon = function(issue, _size, ctx)
        return look.barGlyph(ctx, { name = if issue then "bell.badge" else "bell",
            size = look.controlGlyph * look.scale(ctx),
            color = look.controlTint })
    end,
    button = button,
    hover = look.hover,
    buttonRadius = 12,
    group = group,
    panel = look.panel,
})
