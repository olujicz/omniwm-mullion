--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Transient scroll-HUD state for scrolled controls (the bar's volume tile,
-- Control Center's Display slider): holds an active window for ~1.2 s after
-- a scroll step, storing an optional optimistic level so the volume tile's
-- numeric readout or the slider responds on the very first tick and then
-- returns cleanly to rest when the timer wakes the widget.

local hud = {}

-- hud.step's options. hold: seconds after a step during which the next one
-- builds on the level that step aimed at, whatever OmniWM reports meanwhile.
export type StepOptions = {
    hold: number?,
}

local DURATION = 1.2

-- Marks `key` active in `state` for DURATION seconds and schedules a single
-- wakeup timer once the window expires.
function hud.touch(state: { [string]: any }, key: string, value: number?, now: number?)
    local current = now or os.clock()
    local span = DURATION
    local entry = state[key]
    if type(entry) ~= "table" then
        entry = {}
        state[key] = entry
    end
    local due = current + span
    entry.untilAt = due
    if value ~= nil then
        entry.value = value
    end
    if entry.timer then
        entry.timer:cancel()
        entry.timer = nil
    end
    if omniwm ~= nil and omniwm.after ~= nil then
        entry.timer = omniwm.after(math.max(0.05, span + 0.03), function()
            entry.timer = nil
            state[key .. "Woke"] = os.clock()
        end)
    end
end

-- Returns whether the transient scroll HUD for `key` is currently active,
-- along with its last optimistic value (or nil once expired).
function hud.active(state: { [string]: any }, key: string, now: number?): (boolean, number?)
    local entry = state[key]
    if type(entry) ~= "table" or type(entry.untilAt) ~= "number" then
        return false, nil
    end
    local current = now or os.clock()
    if current < entry.untilAt then
        local value = if type(entry.value) == "number" then entry.value else nil
        return true, value
    end
    if entry.timer then
        entry.timer:cancel()
        entry.timer = nil
    end
    entry.untilAt = nil
    entry.value = nil
    return false, nil
end

-- The level `key`'s control is at for a scroll step: the `live` level when
-- OmniWM has reported a change since the last step, else the HUD's value
-- while it shows (OmniWM may not have reported that step yet, so a quick
-- flick of several steps is not counted as one), else `live`. Kept in
-- state[key .. "Base"]: the live level at the last step.
local function base(state: { [string]: any }, key: string, live: number?, now: number?): number
    local active, value = hud.active(state, key, now)
    if type(live) == "number" and live ~= state[key .. "Base"] then
        return live
    elseif active and type(value) == "number" then
        return value
    end
    return if type(live) == "number" then live else 0
end

-- One scroll step of `delta` percent on the control `key` whose level is
-- `live` (0..100): shows the HUD with the level the step aims at, and
-- returns that level. It builds on the level `base` gives, or with
-- `options.hold`, on the last step's level for that long after it, so a fast
-- flick never loses a step (Brightness), and on `live` after. The last
-- step's level and time are kept in state[key .. "Target"] and
-- state[key .. "At"].
function hud.step(
    state: { [string]: any },
    key: string,
    live: number?,
    delta: number,
    now: number?,
    options: StepOptions?
): number
    local current = now or os.clock()
    local hold = if options then options.hold else nil
    local from
    if hold ~= nil then
        local last, at = state[key .. "Target"], state[key .. "At"]
        from = if type(last) == "number" and type(at) == "number" and current - at <= hold then last
            elseif type(live) == "number" then live
            else 0
    else
        from = base(state, key, live, current)
    end
    local target = math.clamp(math.round(from + delta), 0, 100)
    state[key .. "Base"] = live
    state[key .. "Target"] = target
    state[key .. "At"] = current
    hud.touch(state, key, target, current)
    return target
end

-- The level to draw for the control `key` whose level is `live`: the HUD's
-- value while it shows and OmniWM has not reported a change since the last
-- step, else `live` (0 when unknown).
function hud.shown(state: { [string]: any }, key: string, live: number?, now: number?): number
    local active, value = hud.active(state, key, now)
    if active and type(value) == "number" and live == state[key .. "Base"] then
        return value
    end
    return if type(live) == "number" then live else 0
end

return table.freeze(hud)
