-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for styles/mullion/lib/mullion/scroll-hud.luau: transient scroll-HUD
-- active window, extension on repeated scrolls, expiration, and timer cleanup.
-- Run: luau tests/scroll-hud.test.luau

local hud = require("../styles/mullion/lib/mullion/scroll-hud")

local cancelled = 0
local scheduled = {}
local env = setmetatable({
    omniwm = {
        after = function(delay: number, fn: () -> ())
            local handle = {
                delay = delay,
                fn = fn,
                cancelled = false,
                cancel = function(self)
                    if not self.cancelled then
                        self.cancelled = true
                        cancelled += 1
                    end
                end,
            }
            scheduled[#scheduled + 1] = handle
            return handle
        end,
    },
}, { __index = _G })
setfenv(hud.touch, env)

local failures = 0
local function check(name: string, got, want)
    if got ~= want then
        failures += 1
        print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want)))
    end
end

do
    local state: { [string]: any } = {}
    local active, value = hud.active(state, "vol", 10)
    check("inactive initially", active, false)
    check("no value initially", value, nil)

    hud.touch(state, "vol", 42, 10)
    check("timer scheduled", #scheduled, 1)
    active, value = hud.active(state, "vol", 10.5)
    check("active within duration", active, true)
    check("returns optimistic value", value, 42)

    -- A second scroll extends the deadline and cancels the previous timer.
    hud.touch(state, "vol", 46, 11.0)
    check("second timer scheduled", #scheduled, 2)
    check("previous timer cancelled", cancelled, 1)
    active, value = hud.active(state, "vol", 11.8)
    check("still active after extension", active, true)
    check("updated value", value, 46)

    -- Firing the timer bumps the wakeup key so the widget redraws.
    scheduled[2].fn()
    check("wakeup timestamp set", type(state.volWoke), "number")

    -- Once past deadline, active returns false and clears stored value.
    active, value = hud.active(state, "vol", 12.25)
    check("expired after deadline", active, false)
    check("value cleared on expiry", value, nil)
end

if failures > 0 then
    error(string.format("%d scroll-hud test(s) failed", failures))
end
print("scroll-hud: ok")
