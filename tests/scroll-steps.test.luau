-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for util.scrollSteps in styles/mullion/lib/mullion/util.luau.
-- Run: luau tests/scroll-steps.test.luau

local util = require("../styles/mullion/lib/mullion/util")

local failures = 0
local function check(name: string, got, want)
    if got ~= want then
        failures += 1
        print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want)))
    end
end

local function steps(ctx, dy: number, precise: boolean): number
    return util.scrollSteps(ctx, "scroll", { dy = dy, precise = precise }, 30)
end

-- A mouse wheel notch is one step, however small or accelerated macOS
-- makes its delta (a slow notch arrives as 0.1).
do
    local ctx = { state = {} }
    check("slow notch", steps(ctx, 0.1, false), 1)
    check("next slow notch", steps(ctx, 0.1, false), 1)
    check("fast notch", steps(ctx, 2.4, false), 1)
    check("down", steps(ctx, -0.45, false), -1)
end

-- A trackpad steps every 30 points, carrying fractions over, and a change
-- of direction drops them.
do
    local ctx = { state = {} }
    check("trackpad part", steps(ctx, 20, true), 0)
    check("trackpad step", steps(ctx, 20, true), 1)
    check("trackpad reversed", steps(ctx, -20, true), 0)
    check("trackpad two", steps(ctx, -50, true), -2)
end

if failures > 0 then
    error(string.format("%d scroll-steps test(s) failed", failures))
end
print("scroll-steps: ok")
