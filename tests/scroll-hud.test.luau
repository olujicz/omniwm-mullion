-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for styles/mullion/lib/mullion/scroll-hud.luau: transient scroll-HUD
-- active window, extension on repeated scrolls, expiration, timer cleanup,
-- and the level a scroll step builds on, with and without a hold (hud.step,
-- hud.shown).
-- Run: luau tests/scroll-hud.test.luau

local test = require("./check")
local hud = require("../styles/mullion/lib/mullion/scroll-hud")
local service = require("../styles/mullion/lib/mullion/service")

local cancelled = 0
local scheduled = {}
-- selene: allow(global_usage) -- the stubbed environment falls back to the real globals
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
setfenv(service.after, env)

local check = test.check

do
    local state: { [string]: any } = {}
    local active, value = hud.active(state, "vol", 10)
    check("inactive initially", active, false)
    check("no value initially", value, nil)

    hud.touch(state, "vol", 42, 10)
    check("timer scheduled", #scheduled, 1)
    check("timer outlasts the HUD", scheduled[1].delay > 1.2 and scheduled[1].delay < 1.3, true)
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

-- hud.step builds on the HUD's value while OmniWM has not reported the last
-- step, and on the live level once it has; hud.shown draws the same.
do
    local state: { [string]: any } = {}
    check("shown at rest is live", hud.shown(state, "b", 40, 20), 40)
    check("first step from live", hud.step(state, "b", 40, 5, 20), 45)
    check("base is the live level", state.bBase, 40)
    check("shown before OmniWM reports", hud.shown(state, "b", 40, 20.1), 45)
    -- A quick second step, before OmniWM reports the first, adds to it.
    check("quick second step", hud.step(state, "b", 40, 5, 20.2), 50)
    -- OmniWM reports a level of its own: the next step builds on that.
    check("shown once reported", hud.shown(state, "b", 48, 20.3), 48)
    check("step from the reported level", hud.step(state, "b", 48, 5, 20.4), 53)
    check("clamped high", hud.step(state, "b", 98, 5, 20.5), 100)
    check("clamped low", hud.step(state, "b", 2, -5, 20.6), 0)
    -- After the HUD ends a step starts from the live level again.
    check("shown after the HUD", hud.shown(state, "b", 0, 30), 0)
    check("step after the HUD", hud.step(state, "b", 0, 2, 30), 2)
    check("no live level", hud.shown({}, "v", nil), 0)
end

-- With a hold (Brightness), a step within the hold of the last one builds on
-- that step's level even when OmniWM reports another; after it, on live.
do
    local state: { [string]: any } = {}
    local hold = { hold = 1 }
    check("hold: first step from live", hud.step(state, "b", 40, 5, 20, hold), 45)
    check("hold: quick second step", hud.step(state, "b", 40, 5, 20.2, hold), 50)
    -- OmniWM reports the first step meanwhile: the flick still adds up.
    check("hold: step past a report", hud.step(state, "b", 45, 5, 20.5, hold), 55)
    check("hold: shown once reported", hud.shown(state, "b", 50, 20.6), 50)
    -- At the end of the hold (inclusive) it still builds on the last level.
    check("hold: at its end", hud.step(state, "b", 50, 5, 21.5, hold), 60)
    -- Past it, a step starts from the live level, though the HUD still shows.
    check("hold: past it", hud.step(state, "b", 58, 5, 22.6, hold), 63)
    check("hold: clamped", hud.step(state, "b", 98, 5, 30, hold), 100)
    check("hold: no live level", hud.step({}, "v", nil, 5, 0, hold), 5)
    -- Without the hold the same report is built on (Volume).
    local plain: { [string]: any } = {}
    hud.step(plain, "v", 40, 5, 20)
    hud.step(plain, "v", 40, 5, 20.2)
    check("no hold: step from the report", hud.step(plain, "v", 45, 5, 20.4), 50)
end

test.done("scroll-hud")
