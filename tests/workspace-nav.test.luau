-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for styles/mullion/lib/mullion/workspace-nav.luau: workspace labels,
-- the workspace a scroll flick steps to, and the overflow cues.
-- Run: luau tests/workspace-nav.test.luau

local test = require("./check")
local glass = require("../styles/mullion/lib/mullion/glass")
local nav = require("../styles/mullion/lib/mullion/workspace-nav")

local check = test.check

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

    -- The focused tile grows past the edge of the window: it is revealed.
    -- Scrolled away from, it stays hidden when another tile grows.
    local grow: { [string]: any } = {}
    local row = { 50, 50, 50, 50, 60, 50, 50 }
    local before = nav.resolveWindow(row, 4, 300, 24, grow, 5, "ws-5")
    check("grow: in view before", before.first <= 5 and before.last >= 5, true)
    row[5] = 90
    local after = nav.resolveWindow(row, 4, 300, 24, grow, 5, "ws-5")
    check("grow: still in view", after.first <= 5 and after.last >= 5, true)
    grow.workspaceViewFirst = 1
    check("grow: scroll kept", nav.resolveWindow(row, 4, 300, 24, grow, 5, "ws-5").first, 1)
    row[7] = 60
    check("grow: scroll kept on a redraw", nav.resolveWindow(row, 4, 300, 24, grow, 5, "ws-5").first, 1)
end

-- Overflow cues: each is at least a 20 pt button (the kit's smallest click
-- target) at every bar size, inside the capsule; the cued viewport starts at
-- 70 pt (two cues and a 24 pt body), and shorter capsules scroll without cues.
do
    check("cue thickness", nav.CUE_THICKNESS, 20)
    check("cue span", nav.CUE_SPAN, nav.CUE_THICKNESS + nav.CUE_SEP_SLOT)
    check("cued threshold", nav.MIN_CUED_LENGTH, 70)
    check("body between two cues", nav.windowAt({ 24, 24, 24 }, 7, 70, nav.CUE_SPAN, 2).bodyBudget, 24)
    for _, height in { 32, 38, 40, 44, 48, 50 } do
        local cross = glass.inner({ item = height - 4 })
        local span = nav.cueButtonSpan(cross)
        check(string.format("cue across at %d pt", height), span >= 20 and span <= cross, true)
    end
end

test.done("workspace-nav")
