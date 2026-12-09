-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Drag state for the glass sliders (controls-ui.slider). While one is
-- dragged, ctx.state[key] holds the level under the pointer, so the thumb
-- follows it before the system reports the new value.

local drag = {}

-- The level to draw: the one being dragged, else the reported one.
function drag.level(state, key: string, reported: number): number
    local value = state[key]
    return if type(value) == "number" then value else reported
end

function drag.active(state, key: string): boolean
    return type(state[key]) == "number"
end

-- Whether two levels are the same whole percentage, as setPercent sends it.
local function samePercent(a: number, b: any): boolean
    return type(b) == "number" and math.round(a * 100) == math.round(b * 100)
end

-- A slider's onChange. apply gets the level (0 to 1): on every step of the
-- drag when live (volume), else only on release (brightness, seeking). A
-- live slider skips a step that rounds to the percentage it last applied:
-- a drag reports many steps per percent, each one a command otherwise.
function drag.handler(key: string, apply: (number) -> (), live: boolean?)
    return function(owner, event)
        local value = event.value and math.clamp(event.value, 0, 1)
        local last = owner.state[key]
        if event.phase == "ended" or event.phase == "cancelled" then
            owner.state[key] = nil
            -- A live slider has already applied the level it last showed.
            if event.phase == "ended" and value and not (live and samePercent(value, last)) then
                apply(value)
            end
        elseif value then
            owner.state[key] = value
            if live and not samePercent(value, last) then
                apply(value)
            end
        end
    end
end

-- apply for a command that takes a percentage: "<command> set <percent>".
function drag.setPercent(command: string): (number) -> ()
    return function(level: number)
        omniwm.run(string.format("%s set %d", command, math.round(level * 100)))
    end
end

return table.freeze(drag)
