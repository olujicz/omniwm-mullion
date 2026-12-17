--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Drag state for the glass sliders (controls-ui.slider). While one is
-- dragged, ctx.state[key] holds the level under the pointer, so the thumb
-- follows it before the system reports the new value. On release, the final
-- level is held briefly in a companion settled slot until the reported value
-- catches up (or expires), preventing the thumb from snapping back to the
-- stale system value for a frame.

local service = require("./service")

local drag = {}

-- How long a released level is held at most. os.clock(), not os.time():
-- whole seconds would make a 1 s hold last anywhere from 1 to 3 s.
local SETTLE_SECONDS = 1

local function settledKey(key: string): string
    return key .. ":settled"
end

-- Whether two levels are the same whole percentage, as setPercent sends it.
local function samePercent(a: number, b: any): boolean
    return type(b) == "number" and math.round(a * 100) == math.round(b * 100)
end

-- The level to draw: the one being dragged, else a freshly released level
-- waiting for the system to report it, else the reported one.
function drag.level(state, key: string, reported: number): number
    local value = state[key]
    if type(value) == "number" then
        return value
    end
    local sk = settledKey(key)
    local settled = state[sk]
    if type(settled) == "table" and type(settled.value) == "number" and type(settled.at) == "number" then
        if samePercent(settled.value, reported) or os.clock() - settled.at > SETTLE_SECONDS then
            state[sk] = nil
            return reported
        end
        return settled.value
    end
    return reported
end

function drag.active(state, key: string): boolean
    return type(state[key]) == "number"
end

-- Forgets a drag and its settled level, as when the thing it moves changes
-- (a new track under the scrub bar).
function drag.reset(state, key: string)
    state[key] = nil
    state[settledKey(key)] = nil
end

-- A slider's onChange. apply gets the level (0 to 1): on every step of the
-- drag when live (volume), else only on release (brightness, seeking). A
-- live slider skips a step that rounds to the percentage it last applied:
-- a drag reports many steps per percent, each one a command otherwise.
function drag.handler(key: string, apply: (number) -> (), live: boolean?)
    local sk = settledKey(key)
    return function(owner, event)
        local value = event.value and math.clamp(event.value, 0, 1)
        local last = owner.state[key]
        if event.phase == "ended" or event.phase == "cancelled" then
            owner.state[key] = nil
            if event.phase == "ended" then
                local final = value or (if type(last) == "number" then last else nil)
                if final ~= nil then
                    owner.state[sk] = { value = final, at = os.clock() }
                    -- Redraw once the hold is over, in case no new reading
                    -- comes to do it (the display refused the level).
                    local state = owner.state
                    service.rearm(state, key .. ":timer", SETTLE_SECONDS + 0.05, function()
                        state[key .. ":woke"] = os.clock()
                    end)
                else
                    owner.state[sk] = nil
                end
                -- A live slider has already applied the level it last showed.
                if final and not (live and samePercent(final, last)) then
                    apply(final)
                end
            else
                owner.state[sk] = nil
            end
        elseif value then
            owner.state[sk] = nil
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
