--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Transient scroll-HUD state for bar controls (Volume and Brightness): holds
-- an active window for ~1.2 s after a scroll step, storing an optional
-- optimistic level so the in-place circular gauge responds on the very first
-- tick and then returns cleanly to rest when the timer wakes the widget.

local hud = {}

hud.DURATION = 1.2

-- Marks `key` active in `state` for `duration` seconds (default 1.2 s) and
-- schedules a single wakeup timer once the window expires.
function hud.touch(state: { [string]: any }, key: string, value: number?, now: number?, duration: number?)
    local current = now or os.clock()
    local span = duration or hud.DURATION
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

return table.freeze(hud)
