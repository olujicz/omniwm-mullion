-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- macOS 27 Golden Gate controls for Mullion's popovers:
-- * Liquid Glass linear slider (slim accent track + horizontal lozenge thumb
--   that morphs into a Liquid Glass lens while dragged);
-- * Liquid Glass capsule toggle switch (for interactive On/Off controls such
--   as Dark Mode and Night Shift in Control Center);
-- * thumbless Now Playing scrub bar.
-- The panels built from them: media-panel.luau, network-panels.luau and
-- control-center.luau.

local glass = require("./glass")

local SLIDER_MOTION = table.freeze({ duration = 0.12, curve = "fastEffects" })
local CONTROLS = {}

-- macOS 27 Golden Gate Liquid Glass linear slider: slim accent-filled track
-- with a horizontal lozenge thumb that expands and morphs into a translucent
-- Liquid Glass lens while actively dragged (HIG › Materials & Sliders › macOS).
-- Enlarges only the invisible hit target (touch-on-mac.md).
function CONTROLS.slider(ctx, opts)
    local width: number = opts.w
    local trackH: number = opts.trackH or 5
    local thumbW: number = opts.thumbW or 22
    local thumbH: number = opts.thumbH or 15
    local hitH: number = opts.h or math.max(26, thumbH + 10)
    local level = math.clamp(opts.value or 0, 0, 1)
    local dragging = opts.dragging == true
    local muted = opts.muted == true
    local light = ctx and ctx.data.appearance == "light"
    local hairline = glass.hairline(ctx and ctx.data.bar and ctx.data.bar.style)
    local activeW = if dragging then thumbW + 6 else thumbW
    local activeH = if dragging then thumbH + 5 else thumbH
    local travel = math.max(0, width - thumbW)
    local restX = math.round(travel * level)
    local thumbX = if dragging then math.clamp(restX - 3, 0, math.max(0, width - activeW)) else restX
    local fillW = math.max(trackH, math.round(restX + thumbW / 2))
    local animate = if dragging then nil else SLIDER_MOTION
    local thumbProps = {
        align = "leading",
        dx = thumbX,
        w = activeW,
        h = activeH,
        radius = activeH / 2,
        material = if dragging then "glass" else nil,
        fill = if dragging then (if light then "#FFFFFF32" else "#FFFFFF20")
            elseif muted then "foreground/0.65"
            else "#FFFFFFFF",
        border = if dragging then "#FFFFFF55" elseif light then "foreground/0.14" else nil,
        borderWidth = if dragging or light then hairline else nil,
        shadow = if dragging then "#00000028" else "#00000038",
        shadowRadius = if dragging then 4 else 3,
        shadowOffset = if dragging then nil else { x = 0, y = 1 },
        animate = animate,
    }
    return ui.stack{ w = width, h = hitH,
        ui.box{ w = width, h = trackH, radius = trackH / 2, fill = "foreground/0.18" },
        ui.box{ align = "leading", w = fillW, h = trackH, radius = trackH / 2,
            fill = if muted then "mutedForeground" else (opts.color or "accent"), animate = animate },
        ui.box(thumbProps),
        ui.slider{ key = opts.key, value = level, w = width, h = hitH, opacity = 0.001,
            help = opts.help, onChange = opts.onChange } }
end

-- macOS 27 Golden Gate capsule toggle switch (40×20 pt, wide horizontal white
-- lozenge thumb matching native Control Center / Bluetooth popovers). Used only
-- on controls that actually toggle when clicked.
function CONTROLS.toggle(ctx, on: boolean, opts)
    local w: number = (opts and opts.w) or 40
    local h: number = (opts and opts.h) or 20
    local thumbW: number = math.round(w * 0.55)
    local thumbH: number = h - 4
    local pad: number = 2
    local dx = if on then (w - thumbW - pad) else pad
    local light = ctx and ctx.data.appearance == "light"
    local hairline = glass.hairline(ctx and ctx.data.bar and ctx.data.bar.style)
    local trackColor = if on then ((opts and opts.color) or "accent") else "foreground/0.16"
    return ui.stack{ w = w, h = h, radius = h / 2, fill = trackColor, animate = glass.GENTLE,
        ui.box{ align = "leading", dx = dx, w = thumbW, h = thumbH, radius = thumbH / 2,
            fill = "#FFFFFFFF",
            border = if light and not on then "foreground/0.12" else nil,
            borderWidth = if light and not on then hairline else nil,
            shadow = "#00000030", shadowRadius = 2.5, shadowOffset = { x = 0, y = 1 },
            animate = glass.SPRING } }
end

-- Thumbless-at-rest macOS 27 Now Playing scrub bar: slim accent-filled track
-- matching native Music/Now Playing; reveals a Liquid Glass handle while dragged.
function CONTROLS.scrubBar(ctx, opts)
    local width: number = opts.w
    local trackH: number = opts.trackH or 4.5
    local hitH: number = opts.h or 16
    local level = math.clamp(opts.value or 0, 0, 1)
    local dragging = opts.dragging == true
    local light = ctx and ctx.data.appearance == "light"
    local hairline = glass.hairline(ctx and ctx.data.bar and ctx.data.bar.style)
    local barH = if dragging then trackH + 1.5 else trackH
    local fillW = math.max(barH, math.round(width * level))
    local animate = if dragging then nil else SLIDER_MOTION
    local stack = { w = width, h = hitH,
        ui.box{ w = width, h = barH, radius = barH / 2, fill = "foreground/0.18", animate = animate },
        ui.box{ align = "leading", w = fillW, h = barH, radius = barH / 2,
            fill = opts.color or "accent", animate = animate } }
    if dragging then
        local knobW, knobH = 16, 11
        local knobX = math.clamp(math.round(width * level - knobW / 2), 0, math.max(0, width - knobW))
        stack[#stack + 1] = ui.box{ align = "leading", dx = knobX, w = knobW, h = knobH, radius = knobH / 2,
            material = "glass", fill = if light then "#FFFFFF40" else "#FFFFFF28",
            border = "#FFFFFF60", borderWidth = hairline, shadow = "#00000028", shadowRadius = 3 }
    end
    stack[#stack + 1] = ui.slider{ key = opts.key, value = level, w = width, h = hitH, opacity = 0.001,
        help = opts.help, onChange = opts.onChange }
    return ui.stack(stack)
end

return table.freeze(CONTROLS)
