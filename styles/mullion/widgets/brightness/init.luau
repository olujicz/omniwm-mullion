--!strict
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
local util = require("../lib/mullion/util")

local setting = util.setting

-- Trackpad points per step; a mouse wheel notch is one step.
local SCROLL_POINTS = 12

local function scroll(ctx, event)
    local brightness = ctx.data.brightness
    if not brightness or not brightness.available then
        return
    end
    local steps = util.scrollSteps(ctx, "brightnessScroll", event, SCROLL_POINTS)
    if steps == 0 then
        return
    end
    -- Up (positive) brightens. Steps build on the value last set while
    -- OmniWM may not have reported it yet (for up to a second; os.clock:
    -- sub-second, unlike os.time), so a quick flick of several steps is not
    -- counted as one.
    local base = brightness.value
    local target, at = ctx.state.brightnessTarget, ctx.state.brightnessAt
    if type(target) == "number" and type(at) == "number" and os.clock() - at <= 1 then
        base = target
    end
    local value = math.clamp(math.round(base + steps * setting(ctx, "step", 5)), 0, 100)
    ctx.state.brightnessTarget = value
    ctx.state.brightnessAt = os.clock()
    omniwm.run("brightness set " .. tostring(value))
end

function render(ctx: Context)
    -- Single fields: ctx.data.brightness also lists every display, whose
    -- changes would redraw the tile.
    if ctx.select("brightness", "available") ~= true then
        return ui.box{ w = 0, h = 0 }
    end
    local nightAvailable = ctx.select("nightShift", "available") == true
    local nightOn = nightAvailable and ctx.select("nightShift", "enabled") == true
    local level = math.round(ctx.select("brightness", "value") or 0)
    local percent = ctx.format.percent(level / 100)
    local help = string.format("Brightness %s", percent)
    if nightAvailable then
        help ..= " · " .. (if nightOn then "Night Shift is on (click to turn off)"
            else "Night Shift is off (click to turn on)")
    end
    local vertical = look.isVertical(ctx)
    local showPercent = setting(ctx, "percent", true)
    local w = look.pillWidth(ctx)
    local props = {
        onScroll = scroll,
        onClick = if nightAvailable then (if nightOn then "night-shift off" else "night-shift on")
            else "brightness settings",
        onRightClick = "brightness settings",
        help = help,
        look.barGlyph(ctx, {
            name = if nightOn then "sun.horizon.fill" elseif level < 50 then "sun.min.fill" else "sun.max.fill",
            size = look.controlGlyph * look.scale(ctx) * (if showPercent then 1 else look.captionlessGlyph),
            color = if nightOn then "warning" else look.controlTint,
            pulse = look.bounce(if nightOn then "night" else "day"),
        }),
    }
    if showPercent then
        props[#props + 1] = ui.text{ text = percent,
            size = if vertical then look.captionSize(w) else look.barTextSize(ctx) - 1,
            weight = "semibold",
            color = if nightOn then "warning" else "secondaryForeground",
            maxWidth = if vertical then w - 2 else nil }
    end
    return look.bar(ctx, props)
end
