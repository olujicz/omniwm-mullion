-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for pills.wifiBars and pills.steadyWifiLevel in
-- styles/mullion/lib/mullion/pills.luau.
-- Run: luau tests/wifi-level.test.luau

local pills = require("../styles/mullion/lib/mullion/pills")

local failures = 0
local function check(name: string, got, want)
    if got ~= want then
        failures += 1
        print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want)))
    end
end

-- OmniWM's bars: 3 from -60 dBm, 2 from -70, 1 from -80, else 0.
check("strong", pills.wifiBars(-40), 3)
check("edge of 3", pills.wifiBars(-60), 3)
check("just under 3", pills.wifiBars(-61), 2)
check("edge of 2", pills.wifiBars(-70), 2)
check("edge of 1", pills.wifiBars(-80), 1)
check("none", pills.wifiBars(-81), 0)

local function level(ctx, rssi: number?, connected: boolean?, reported: number?): number
    return pills.steadyWifiLevel(ctx, { rssi = rssi, connected = connected ~= false, level = reported })
end

-- A signal wobbling across an edge keeps its bars until it is 3 dBm past it.
do
    local ctx = { state = {} :: { [string]: any } }
    check("first reading", level(ctx, -59), 3)
    check("just past the edge", level(ctx, -61), 3)
    check("within the margin", level(ctx, -63), 3)
    check("past the margin", level(ctx, -64), 2)
    check("back within the margin", level(ctx, -58), 2)
    check("back past the margin", level(ctx, -57), 3)
end

-- Without a signal, or disconnected, the reported level shows and the
-- steady level is dropped.
do
    local ctx = { state = {} :: { [string]: any } }
    check("steady", level(ctx, -75), 1)
    check("no rssi", level(ctx, nil, true, 2), 2)
    check("dropped", ctx.state.wifiLevel, nil)
    check("disconnected", level(ctx, -50, false, 0), 0)
    check("fresh after reconnect", level(ctx, -65), 2)
end

if failures > 0 then
    error(string.format("%d wifi-level test(s) failed", failures))
end
print("wifi-level: ok")
