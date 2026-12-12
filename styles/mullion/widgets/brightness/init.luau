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
local gauges = require("../lib/mullion/gauges")
local scrollHud = require("../lib/mullion/scroll-hud")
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
    ctx.state.brightnessHudBase = math.round(brightness.value)
    scrollHud.touch(ctx.state, "brightnessHud", value)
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
    local liveLevel = math.round(ctx.select("brightness", "value") or 0)
    local hudActive, hudValue = scrollHud.active(ctx.state, "brightnessHud")
    local level = if hudActive and liveLevel == ctx.state.brightnessHudBase and type(hudValue) == "number"
        then hudValue else liveLevel
    local percent = ctx.format.percent(level / 100)
    local help = string.format("Brightness %s", percent)
    if nightAvailable then
        help ..= " · " .. (if nightOn then "Night Shift is on (click to turn off)"
            else "Night Shift is off (click to turn on)")
    end
    local vertical = look.isVertical(ctx)
    local showPercent = setting(ctx, "percent", true)
    local w = look.pillWidth(ctx)
    local tint = if nightOn then "warning" else look.controlTint
    local sunName = if nightOn then "sun.horizon.fill" elseif level < 50 then "sun.min.fill" else "sun.max.fill"
    local props: { [any]: any } = {
        onScroll = scroll,
        onClick = if nightAvailable then (if nightOn then "night-shift off" else "night-shift on")
            else "brightness settings",
        onRightClick = "brightness settings",
        help = help,
    }
    if vertical then
        -- Fixed 36×36 watchOS circular gauge on the vertical bar so scrolling
        -- never shifts capsule height: open-bottom ring with percentage + sun
        -- when `percent` is on, closed ring with centered sun when off, and a
        -- clean numeric ring dial during the ~1.2 s scroll HUD.
        local ringSize = if hudActive or showPercent then gauges.ringSize(w) else gauges.compactRingSize(w)
        if hudActive then
            props[1] = gauges.closed(ctx, {
                key = "brightness",
                size = ringSize,
                fraction = level / 100,
                color = tint,
                center = gauges.valueLabel(tostring(level), ringSize, tint),
            })
        elseif showPercent then
            props[1] = gauges.open(ctx, {
                key = "brightness",
                size = ringSize,
                fraction = level / 100,
                color = tint,
                center = gauges.valueLabel(tostring(level), ringSize, tint),
                badge = gauges.badgeSymbol(sunName, ringSize, tint),
            })
        else
            props[1] = gauges.closed(ctx, {
                key = "brightness",
                size = ringSize,
                fraction = level / 100,
                color = tint,
                center = look.barGlyph(ctx, {
                    name = sunName,
                    size = math.max(10, math.round(ringSize * 0.44)),
                    color = tint,
                    pulse = look.bounce(if nightOn then "night" else "day"),
                }),
            })
        end
        return look.bar(ctx, props)
    end
    if hudActive and not showPercent then
        local ringSize = gauges.ringSize(w)
        props[1] = gauges.closed(ctx, {
            key = "brightness-hud",
            size = ringSize,
            fraction = level / 100,
            color = tint,
            center = gauges.valueLabel(tostring(level), ringSize, tint),
        })
        return look.bar(ctx, props)
    end
    props[1] = look.barGlyph(ctx, {
        name = sunName,
        size = look.controlGlyph * look.scale(ctx) * (if showPercent then 1 else look.captionlessGlyph),
        color = tint,
        pulse = look.bounce(if nightOn then "night" else "day"),
    })
    if showPercent then
        props[#props + 1] = ui.text{ text = percent,
            size = look.barTextSize(ctx) - 1,
            weight = "semibold",
            color = if nightOn then "warning" else "secondaryForeground" }
    end
    return look.bar(ctx, props)
end
