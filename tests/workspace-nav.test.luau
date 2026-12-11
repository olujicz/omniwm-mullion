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

-- Overflow viewport windowing: maxFirst, windowAt, resolveWindow, and stepWindow.
do
    local lengths = { 40, 40, 40, 120, 40, 40 }
    local gap, viewport, cue = 7, 280, 17

    -- Tail 3..6 = 40+7+120+7+40+7+40 = 261 <= 280 - 17 (263); 2..6 = 308 > 263.
    check("maxFirst", nav.maxFirst(lengths, gap, viewport, cue), 3)
    check("maxFirst when all fit", nav.maxFirst({ 40, 40 }, gap, 200, cue), 1)
    check("maxFirst with giant tail", nav.maxFirst({ 40, 400 }, gap, 200, cue), 2)

    -- Starting at top: 1..4 = 261 <= 263 (bottom cue only).
    local topWin = nav.windowAt(lengths, gap, viewport, cue, 1)
    check("topWin first", topWin.first, 1)
    check("topWin last", topWin.last, 4)
    check("topWin hiddenBefore", topWin.hiddenBefore, 0)
    check("topWin hiddenAfter", topWin.hiddenAfter, 2)
    check("topWin overflowsSingle", topWin.overflowsSingle, false)

    -- Starting at middle (first = 2): both cues cost 34, budget = 246 -> 2..4 = 214 fits, 2..5 = 261 > 246.
    local midWin = nav.windowAt(lengths, gap, viewport, cue, 2)
    check("midWin first", midWin.first, 2)
    check("midWin last", midWin.last, 4)
    check("midWin hiddenBefore", midWin.hiddenBefore, 1)
    check("midWin hiddenAfter", midWin.hiddenAfter, 2)

    -- Starting at maxFirst (3): 3..6 = 261 <= 263 (top cue only, no bottom cue).
    local botWin = nav.windowAt(lengths, gap, viewport, cue, 3)
    check("botWin first", botWin.first, 3)
    check("botWin last", botWin.last, 6)
    check("botWin hiddenBefore", botWin.hiddenBefore, 2)
    check("botWin hiddenAfter", botWin.hiddenAfter, 0)

    -- Single workspace taller than viewport budget sets overflowsSingle.
    local giant = nav.windowAt({ 40, 320, 40 }, gap, 200, cue, 2)
    check("giant first", giant.first, 2)
    check("giant last", giant.last, 2)
    check("giant hiddenBefore", giant.hiddenBefore, 1)
    check("giant hiddenAfter", giant.hiddenAfter, 1)
    check("giant overflowsSingle", giant.overflowsSingle, true)
    check("giant budget", giant.bodyBudget, 200 - 2 * cue)

    -- Last tile alone exceeding budget still omits the trailing cue.
    local giantTail = nav.windowAt({ 40, 320 }, gap, 200, cue, 2)
    check("giantTail hiddenAfter", giantTail.hiddenAfter, 0)
    check("giantTail overflowsSingle", giantTail.overflowsSingle, true)
    check("giantTail budget", giantTail.bodyBudget, 200 - cue)

    -- Forward step skips dead step where adding the top cue prevented `last` from advancing.
    check("step forward from 1 advances past dead step 2", nav.stepWindow(lengths, gap, viewport, cue, 1, 1), 3)
    check("step forward clamps at maxFirst", nav.stepWindow(lengths, gap, viewport, cue, 3, 2), 3)
    check("step backward from 3 reveals tile 2", nav.stepWindow(lengths, gap, viewport, cue, 3, -1), 2)
    check("step backward from 2 reveals tile 1", nav.stepWindow(lengths, gap, viewport, cue, 2, -1), 1)
    check("step backward clamps at 1", nav.stepWindow(lengths, gap, viewport, cue, 1, -2), 1)

    -- resolveWindow: auto-reveals focused workspace initially and on focus change,
    -- while preserving manual scroll across unrelated redraws.
    local st: { [string]: any } = {}
    local initWin = nav.resolveWindow(lengths, gap, viewport, cue, st, 5, "ws-5")
    check("resolve initial reveals ws 5 first", initWin.first, 3)
    check("resolve initial reveals ws 5 last", initWin.last, 6)

    -- User manually scrolls back to top while ws-5 stays focused.
    st.workspaceViewFirst = 1
    local peekWin = nav.resolveWindow(lengths, gap, viewport, cue, st, 5, "ws-5")
    check("resolve keeps manual scroll on same focus", peekWin.first, 1)
    check("resolve keeps manual scroll last", peekWin.last, 4)

    -- Switching focus to ws-6 auto-reveals ws-6.
    local switchWin = nav.resolveWindow(lengths, gap, viewport, cue, st, 6, "ws-6")
    check("resolve auto-reveals new focus first", switchWin.first, 3)
    check("resolve auto-reveals new focus last", switchWin.last, 6)

    -- Switching focus back to ws-1 reveals ws-1 at the top.
    local backWin = nav.resolveWindow(lengths, gap, viewport, cue, st, 1, "ws-1")
    check("resolve reveals ws 1 first", backWin.first, 1)
    check("resolve reveals ws 1 last", backWin.last, 4)
end

if failures > 0 then
    error(string.format("%d workspace-nav test(s) failed", failures))
end
print("workspace-nav: ok")
