-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for styles/mullion/lib/mullion/workspace-nav.luau: workspace labels
-- and the workspace a scroll flick steps to.
-- Run: luau tests/workspace-nav.test.luau

local nav = require("../styles/mullion/lib/mullion/workspace-nav")

local failures = 0
local function check(name: string, got, want)
    if got ~= want then
        failures += 1
        print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want)))
    end
end

-- Labels: a configured symbol (or text) wins; otherwise the name as text,
-- numeric for a number and long past three characters; nil for no name.
do
    local web = { symbol = "globe", hint = "2" }
    local workspaces = { Web = web, Bad = { hint = "3" }, ["1"] = { symbol = "1.circle" } }
    check("configured", nav.label("Web", workspaces), web)
    check("configured number", (nav.label("1", workspaces) :: any).symbol, "1.circle")
    local bad = nav.label("Bad", workspaces) :: any
    check("entry without a symbol", bad.text, "Bad")
    local number = nav.label("12", workspaces) :: any
    check("number text", number.text, "12")
    check("number numeric", number.numeric, true)
    check("short name", (nav.label("Dev", workspaces) :: any).long, false)
    check("long name", (nav.label("Music", workspaces) :: any).long, true)
    check("long counts characters", (nav.label("💬💬💬", workspaces) :: any).long, false)
    check("empty", nav.label("", workspaces), nil)
end

local function bar(focused: number)
    local list = {}
    for index, id in { "a", "b", "c", "d" } do
        list[index] = { id = id, focused = index == focused }
    end
    return list
end

local function step(list, state, steps: number, now: number): string?
    local target = nav.flickTarget(list, state, steps, now)
    return target and target.id
end

-- Down goes to the next workspace, up to the previous, stopping at the ends.
do
    check("up at the top", step(bar(1), {}, 1, 0), nil)
    check("down at the bottom", step(bar(4), {}, -1, 0), nil)
    check("no steps", step(bar(2), {}, 0, 0), nil)
    check("no list", step(nil, {}, -1, 0), nil)
    check("nothing focused", step(bar(0), {}, -1, 0), nil)
    check("two down", step(bar(1), {}, -2, 0), "c")
end

-- A flick builds on its target while the bar has not caught up yet.
do
    local state: { [string]: any } = {}
    check("first step", step(bar(1), state, -1, 0), "b")
    check("second step before the redraw", step(bar(1), state, -1, 0.1), "c")
    check("flick keeps its start", state.workspaceTargetFrom, "a")
    check("bar caught up one step", step(bar(2), state, -1, 0.2), "d")
    check("at the end", step(bar(4), state, -1, 0.3), nil)
end

-- The target is dropped after a second, or once the bar moved elsewhere.
do
    local state: { [string]: any } = {}
    step(bar(1), state, -1, 0)
    check("stale target", step(bar(1), state, -1, 1.5), "b")
    local moved: { [string]: any } = {}
    step(bar(2), moved, -1, 0)
    check("moved elsewhere", step(bar(1), moved, -1, 0.1), "b")
    check("start from the bar", moved.workspaceTargetFrom, "a")
end

if failures > 0 then
    error(string.format("%d workspace-nav test(s) failed", failures))
end
print("workspace-nav: ok")
