-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for weather.toCelsius, weather.tempColor and weather.todayDot in
-- styles/mullion/lib/mullion/weather-panel.luau.
-- Run: luau tests/weather-panel.test.luau

local weather = require("../styles/mullion/lib/mullion/weather-panel")

local failures = 0
local function check(name: string, got, want)
    if got ~= want then
        failures += 1
        print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want)))
    end
end

local function checkNear(name: string, got: number?, want: number)
    if type(got) ~= "number" or math.abs(got - want) > 1e-6 then
        failures += 1
        print(string.format("FAIL %s: got %s, want %.6f", name, tostring(got), want))
    end
end

-- ---- toCelsius ----

check("celsius passthrough", weather.toCelsius(20, "°C"), 20)
check("nil unit passthrough", weather.toCelsius(20, nil), 20)
check("fahrenheit freezing", weather.toCelsius(32, "°F"), 0)
check("fahrenheit boiling", weather.toCelsius(212, "°F"), 100)

-- ---- tempColor ----

check("below floor clamps to cyan", weather.tempColor(-20), "#5AC8FAFF")
check("at freezing stop", weather.tempColor(-5), "#5AC8FAFF")
check("at mild stop", weather.tempColor(15), "#34D399FF")
check("at warm stop", weather.tempColor(23), "#FBBF24FF")
check("above ceiling clamps to red", weather.tempColor(50), "#F87171FF")
check("interpolated stop valid hex", string.match(weather.tempColor(19), "^#%x%x%x%x%x%xFF$") ~= nil, true)

-- ---- todayDot ----

do
    local day = { from = 0.2, to = 0.8, reading = { low = 10, high = 22 } }
    checkNear("midpoint of day", weather.todayDot(day, 16), 0.5)
    checkNear("at daily low", weather.todayDot(day, 10), 0.2)
    checkNear("at daily high", weather.todayDot(day, 22), 0.8)
    checkNear("below low clamped to from", weather.todayDot(day, 4), 0.2)
    checkNear("above high clamped to to", weather.todayDot(day, 30), 0.8)
    checkNear("flat day centered", weather.todayDot({ from = 0.4, to = 0.6, reading = { low = 10, high = 10 } }, 10), 0.5)
    check("missing temp is nil", weather.todayDot(day, nil), nil)
    check("missing reading is nil", weather.todayDot({ from = 0.2, to = 0.8 }, 15), nil)
end

-- ---- panel nil guard ----

check("panel nil model returns nil", weather.panel({}, {} :: any, nil, 280), nil)

if failures > 0 then
    error(string.format("%d weather-panel test(s) failed", failures))
end
print("weather-panel: ok")
