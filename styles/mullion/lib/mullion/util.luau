--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Small helpers Mullion's own widgets share. The files taken from OmniWM's
-- Default style (lib/audio.luau, lib/calendar.luau) keep their own copies,
-- so they stay easy to compare with upstream, except that both count scroll
-- steps with util.scrollSteps.

-- The tiles below come from pills and glass, not lib/look.luau: look
-- requires workspace-hooks, which requires this module.
local glass = require("./glass")
local pills = require("./pills")

local util = {}

-- A widget setting's value, or `default` when it is unset or of another type.
function util.setting(ctx: any, key: string, default: any): any
    local settings: { [string]: any } = ctx.data.settings or {}
    local value = settings[key]
    return if type(value) == type(default) then value else default
end

-- Whole scroll steps from a scroll event: a mouse wheel notch is one step,
-- a trackpad `points` points. macOS sends a wheel notch as a line delta it
-- has accelerated (0.1 for a slow notch, 2 or more for a fast spin), so each
-- notch counts as one step, whatever its size. Trackpad fractions carry over
-- in ctx.state[key] until they make a step, and a change of direction drops
-- them. Positive is up.
function util.scrollSteps(ctx, key: string, event, points: number): number
    if not event.precise then
        ctx.state[key] = 0
        return if event.dy > 0 then 1 elseif event.dy < 0 then -1 else 0
    end
    local delta = event.dy / points
    local total = ctx.state[key] or 0
    if total * delta < 0 then
        total = 0
    end
    total += delta
    local steps = if total >= 0 then math.floor(total) else math.ceil(total)
    ctx.state[key] = total - steps
    return steps
end

-- The default sound output, if any.
function util.defaultOutput(ctx)
    for _, device in ctx.data.outputs or {} do
        if device.default then
            return device
        end
    end
    return nil
end

-- When each trigger last ran, by name (see util.once).
local ran: { [string]: number } = {}

-- True the first time `name` is asked for within `seconds`. A widget's
-- trigger hook runs once per display, so a command that acts on the Mac
-- (open a call, mute the microphone) uses this to act only once. os.time()
-- counts whole seconds, so `seconds` must be 2 or more for the displays'
-- calls, a moment apart, to land within it.
function util.once(name: string, seconds: number): boolean
    local now = os.time()
    local last = ran[name]
    if last and now - last < seconds then
        return false
    end
    ran[name] = now
    return true
end

-- A tile in a bar pill (look.tile) that glides in and out (look.presence).
function util.slot(size: number, child: Element, props: any?, ctx: any)
    return pills.tile(size, child, glass.presence(props or {}), ctx)
end

-- A symbol (or an icon element) with a caption in a bar pill
-- (look.captionedTile), gliding in and out like util.slot.
function util.captioned(ctx: any, size: number, glyph: number, symbol: string, text: string?, color: string?,
    props: any, icon: any?)
    return pills.captionedTile(ctx, size, glyph, symbol, text, color, glass.presence(props), icon)
end

-- An inset hairline between a pill's sections: put after the first `count`
-- items when both sections have any. Horizontal on a vertical bar, vertical
-- on a horizontal bar.
function util.insertDivider(ctx, items, count: number, size: number, key: string)
    if count > 0 and #items > count then
        local span = glass.insetSpan(size)
        local divider = if glass.isVertical(ctx)
            then ui.stack{ key = key, w = size, h = 5, decorative = true,
                glass.divider(ctx, span) }
            else ui.stack{ key = key, w = 5, h = size, decorative = true,
                ui.box{ w = glass.hairlineFor(ctx), h = span, fill = glass.SEPARATOR, decorative = true } }
        table.insert(items, count + 1, divider)
    end
end

-- A lone single-symbol tile in a pill renders as a true circular macOS 27
-- glass orb (size x size inner) instead of a squashed oval.
function util.loneOrb(items, size: number)
    if #items == 1 and type(items[1]) == "table" and items[1].h == glass.tileHeight(size) then
        items[1].h = size
        items[1].radius = size / 2
    end
end

return table.freeze(util)
