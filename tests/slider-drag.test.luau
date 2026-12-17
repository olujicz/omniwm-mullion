-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for styles/mullion/lib/mullion/slider-drag.luau.
-- Run: luau tests/slider-drag.test.luau
--
-- OmniShell's omniwm global is stood in for: omniwm.run records each command
-- and omniwm.after each timer (the CLI's globals are read-only, so the two
-- functions that use it get it as their environment).

local drag = require("../styles/mullion/lib/mullion/slider-drag")
local service = require("../styles/mullion/lib/mullion/service")

local ran = {}
local timers = {}
local env: any = setmetatable({
    omniwm = {
        run = function(command: string)
            ran[#ran + 1] = command
        end,
        after = function(seconds: number, callback: () -> ())
            timers[#timers + 1] = { seconds = seconds, callback = callback }
            return { cancel = function() end }
        end,
    },
}, { __index = _G })
setfenv(drag.setPercent, env)
setfenv(drag.handler, env)
setfenv(service.after, env)

local failures = 0
local function check(name: string, got, want)
    if got ~= want then
        failures += 1
        print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want)))
    end
end

-- A widget as the handler sees it: its state, and what it applied.
local function slider(live: boolean?)
    local owner = { state = {} }
    local applied = {}
    local onChange = drag.handler("level", function(level: number)
        applied[#applied + 1] = level
    end, live)
    return owner, applied, function(phase: string?, value: number?)
        onChange(owner, { phase = phase, value = value })
    end
end

-- Reading the state.
do
    check("level: reported at rest", drag.level({}, "level", 0.4), 0.4)
    check("level: dragged wins", drag.level({ level = 0.7 }, "level", 0.4), 0.7)
    check("active: at rest", drag.active({}, "level"), false)
    check("active: dragging", drag.active({ level = 0.7 }, "level"), true)
    check("active: other state", drag.active({ level = { id = 1 } }, "level"), false)
end

-- A live slider applies every step, and not the same level again on release.
do
    local owner, applied, send = slider(true)
    send("began", 0.2)
    send("changed", 0.5)
    check("live: follows the drag", owner.state.level, 0.5)
    send("ended", 0.5)
    check("live: applied each step", #applied, 2)
    check("live: last level", applied[2], 0.5)
    check("live: released", owner.state.level, nil)
end

-- A live slider released elsewhere than its last step applies the release.
do
    local _, applied, send = slider(true)
    send("changed", 0.5)
    send("ended", 0.6)
    check("live: release applied", applied[#applied], 0.6)
    check("live: release counted once", #applied, 2)
end

-- A live slider skips steps within the percentage it last applied.
do
    local owner, applied, send = slider(true)
    send("changed", 0.501)
    send("changed", 0.503)
    send("changed", 0.512)
    check("live: same percent skipped", #applied, 2)
    check("live: thumb still follows", owner.state.level, 0.512)
    send("ended", 0.514)
    check("live: same percent on release skipped", #applied, 2)
end

-- A slider that is not live applies only on release.
do
    local owner, applied, send = slider()
    send("began", 0.2)
    send("changed", 0.5)
    check("release only: nothing while dragging", #applied, 0)
    check("release only: thumb follows", owner.state.level, 0.5)
    send("ended", 0.5)
    check("release only: applied once", #applied, 1)
    check("release only: level", applied[1], 0.5)
end

-- A cancelled drag applies nothing and lets go without holding.
do
    local owner, applied, send = slider()
    send("changed", 0.5)
    send("cancelled", 0.5)
    check("cancelled: nothing applied", #applied, 0)
    check("cancelled: released", owner.state.level, nil)
    check("cancelled: no settled hold", drag.level(owner.state, "level", 0.2), 0.2)
end

-- Release holds the settled level briefly so stale system readings don't snap
-- the thumb back, then clears as soon as the reported value catches up or ages out.
do
    local owner, _, send = slider(true)
    send("began", 0.3)
    send("changed", 0.8)
    send("ended", 0.8)
    check("settled: no longer active", drag.active(owner.state, "level"), false)
    check("settled: holds against stale report", drag.level(owner.state, "level", 0.3), 0.8)
    check("settled: clears when report catches up", drag.level(owner.state, "level", 0.801), 0.801)
    check("settled: follows external change after catch-up", drag.level(owner.state, "level", 0.4), 0.4)

    send("changed", 0.7)
    send("ended", 0.7)
    owner.state["level:settled"].at = os.clock() - 0.5
    check("settled: holds within the second", drag.level(owner.state, "level", 0.2), 0.7)
    owner.state["level:settled"].at = os.clock() - 1.05
    check("settled: expires just after the second", drag.level(owner.state, "level", 0.2), 0.2)
end

-- The hold ends by itself: a redraw (a state change) comes once it is over,
-- also when the system reports nothing new.
do
    local owner, _, send = slider()
    send("changed", 0.7)
    table.clear(timers)
    send("ended", 0.7)
    check("settled: one redraw planned", #timers, 1)
    check("settled: after the hold", timers[1].seconds > 1, true)
    timers[1].callback()
    check("settled: state changed", owner.state["level:woke"] ~= nil, true)
end

-- reset forgets both the drag and the settled level.
do
    local owner, _, send = slider()
    send("changed", 0.6)
    send("ended", 0.6)
    send("changed", 0.9)
    drag.reset(owner.state, "level")
    check("reset: no longer active", drag.active(owner.state, "level"), false)
    check("reset: no settled hold", drag.level(owner.state, "level", 0.2), 0.2)
end

-- Levels outside 0 to 1 are clamped.
do
    local owner, _, send = slider()
    send("changed", 1.4)
    check("clamped high", owner.state.level, 1)
    send("changed", -0.2)
    check("clamped low", owner.state.level, 0)
end

-- setPercent runs the command with a whole percentage.
do
    drag.setPercent("volume")(0.456)
    drag.setPercent("brightness display 2")(1)
    check("setPercent: volume", ran[1], "volume set 46")
    check("setPercent: brightness", ran[2], "brightness display 2 set 100")
end

if failures > 0 then
    error(string.format("%d slider-drag test(s) failed", failures))
end
print("slider-drag: ok")
