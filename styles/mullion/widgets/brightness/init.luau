-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Display brightness: a sun on a glass tile with the level under it.
-- Scroll to change it, click to turn Night Shift on or off (the sun turns
-- orange while it is on), right-click for Displays settings. Shows only when
-- macOS lets OmniWM set the main display's brightness, so it stays away on
-- a Mac with only external displays that do not support it.
-- Settings (settings.luau): percent, step.

local look = require("../lib/look")

-- Trackpad points per step; a mouse wheel notch is one step.
local SCROLL_POINTS = 12

local function setting(ctx, key: string, default: any): any
    local value = (ctx.data.settings or {})[key]
    return if type(value) == type(default) then value else default
end

local function scroll(ctx, event)
    local brightness = ctx.data.brightness
    if not brightness or not brightness.available then
        return
    end
    local delta = if event.precise then event.dy / SCROLL_POINTS else event.dy
    local total = ctx.state.brightnessScroll or 0
    if total * delta < 0 then
        total = 0
    end
    total += delta
    local steps = if total >= 0 then math.floor(total) else math.ceil(total)
    ctx.state.brightnessScroll = total - steps
    if steps == 0 then
        return
    end
    -- Up (positive) brightens. Steps build on the value last set while
    -- OmniWM may not have reported it yet (within a second or two), so a
    -- quick flick of several steps is not counted as one.
    local base = brightness.value
    local target, at = ctx.state.brightnessTarget, ctx.state.brightnessAt
    if type(target) == "number" and type(at) == "number" and os.time() - at <= 1 then
        base = target
    end
    local value = math.clamp(math.round(base + steps * setting(ctx, "step", 5)), 0, 100)
    ctx.state.brightnessTarget = value
    ctx.state.brightnessAt = os.time()
    omniwm.run("brightness set " .. tostring(value))
end

function render(ctx: Context)
    local brightness = ctx.data.brightness
    if not brightness or not brightness.available then
        return ui.box{ w = 0, h = 0 }
    end
    local night = ctx.data.nightShift
    local nightOn = night ~= nil and night.available and night.enabled
    local level = math.round(brightness.value)
    local percent = ctx.format.percent(level / 100)
    local help = omniwm.l10n("Brightness %@", percent)
    if night and night.available then
        help ..= " · " .. (if nightOn then omniwm.l10n("Night Shift is on (click to turn off)")
            else omniwm.l10n("Night Shift is off (click to turn on)"))
    end
    local props = {
        onScroll = scroll,
        onClick = if night and night.available then (if nightOn then "night-shift off" else "night-shift on")
            else "brightness settings",
        onRightClick = "brightness settings",
        help = help,
        look.glyph{ name = if level < 50 then "sun.min.fill" else "sun.max.fill",
            size = look.controlGlyph * look.scale(ctx) * (if setting(ctx, "percent", true) then 1 else 1.3),
            color = if nightOn then "orange" else look.controlTint },
    }
    if setting(ctx, "percent", true) then
        props[#props + 1] = ui.text{ text = percent, size = 9, weight = "bold",
            color = if nightOn then "orange" else "secondaryForeground" }
    end
    return look.bar(ctx, props)
end
