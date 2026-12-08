-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Small helpers Mullion's own widgets share. The files taken from OmniWM's
-- Default style (lib/audio.luau, lib/calendar.luau) keep their own copies,
-- so they stay easy to compare with upstream.

local util = {}

-- A widget setting's value, or `default` when it is unset or of another type.
function util.setting(ctx, key: string, default: any): any
    local value = (ctx.data.settings or {})[key]
    return if type(value) == type(default) then value else default
end

-- Whole scroll steps from a scroll event: a mouse wheel notch is one step,
-- a trackpad `points` points. Fractions carry over in ctx.state[key] until
-- they make a step, and a change of direction drops them. Positive is up.
function util.scrollSteps(ctx, key: string, event, points: number): number
    local delta = if event.precise then event.dy / points else event.dy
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

return table.freeze(util)
