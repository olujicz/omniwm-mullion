--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- The workspace bar's plain logic, apart from its drawing
-- (workspace-hooks.luau), so tests can run it: a workspace's label, the
-- workspace a scroll steps to, and the visible slice when a crowded capsule
-- overflows its room.

local nav = {}

-- Visible slice of workspaces inside an overflowing capsule.
export type OverflowWindow = {
    first: number,
    last: number,
    hiddenBefore: number,
    hiddenAfter: number,
    overflowsSingle: boolean,
    bodyBudget: number,
    usedLength: number,
}

-- A workspace label: an SF Symbol (with an optional hint and shortcut), or
-- text, numeric when the name is a number and long past three characters.
export type Label = {
    symbol: string?,
    text: string?,
    hint: string?,
    shortcut: string?,
    numeric: boolean?,
    long: boolean?,
}

-- The label for a workspace: its entry in `workspaces` (lib/mullion/
-- workspaces.luau), or else its name as text (a number, or a name). nil
-- keeps the default label.
function nav.label(name: string, workspaces: { [string]: any }): Label?
    local info = workspaces[name]
    -- An entry needs a symbol (or text); anything else keeps the default label.
    if type(info) == "table" and (type(info.symbol) == "string" or type(info.text) == "string") then
        return info
    end
    if string.match(name, "^%d+$") then
        return { text = name, numeric = true }
    end
    -- Any other name as text: short ones in full at the label size, longer
    -- ones smaller and cut to the group's width (the tooltip has it all).
    if name ~= "" then
        local length = utf8.len(name)
        return { text = name, long = length ~= nil and length > 3 }
    end
    return nil
end

-- The workspace `steps` scroll steps from the focused one in `list` (the
-- bar's workspaces, in bar order), stopping at either end; nil when it stays
-- put. Up (positive) goes to the previous workspace, down to the next.
--
-- Steps build on the workspace last switched to while the bar may not
-- show it yet (until the redraw after switch-workspace), so a quick
-- flick of several steps is not counted as one. The target, kept in `state`,
-- counts only while the bar shows a workspace on the way from where the flick
-- started to it (the bar may catch up one step at a time), for at most
-- a second of `now` (os.clock: sub-second, unlike os.time); once the bar
-- reached it, or moved anywhere else, it is dropped.
function nav.flickTarget(list: { any }?, state: { [string]: any }, steps: number, now: number): any?
    if not list or steps == 0 then
        return nil
    end
    local current: number? = nil
    for index, workspace in list do
        if workspace.focused then
            current = index
        end
    end
    if not current then
        return nil
    end
    local base = current
    local pending, from, at = state.workspaceTarget, state.workspaceTargetFrom, state.workspaceTargetAt
    if pending ~= nil then
        local fromIndex: number?, pendingIndex: number? = nil, nil
        for index, workspace in list do
            if workspace.id == from then
                fromIndex = index
            end
            if workspace.id == pending then
                pendingIndex = index
            end
        end
        local onTheWay = fromIndex ~= nil and pendingIndex ~= nil and current ~= pendingIndex
            and (current - fromIndex) * (pendingIndex - current) >= 0
        if onTheWay and pendingIndex ~= nil and type(at) == "number" and now - at <= 1 then
            base = pendingIndex
        else
            state.workspaceTarget, state.workspaceTargetFrom, state.workspaceTargetAt = nil, nil, nil
        end
    end
    local index = math.clamp(base - steps, 1, #list)
    local target = list[index]
    if not target or index == base then
        return nil
    end
    -- A flick still under way keeps the workspace it started from.
    local start = if state.workspaceTarget ~= nil then state.workspaceTargetFrom else list[current].id
    state.workspaceTarget, state.workspaceTargetFrom, state.workspaceTargetAt = target.id, start, now
    return target
end

local function spanOf(lengths: { number }, stepGap: number, first: number, last: number): number
    if first > last then
        return 0
    end
    local total = 0
    for index = first, last do
        total += lengths[index]
        if index > first then
            total += stepGap
        end
    end
    return total
end

-- The smallest first index whose tail `first..#lengths` fits in `viewport`
-- without a trailing overflow cue (accounting for the leading cue when
-- `first > 1`). Returns `#lengths` when even the last tile exceeds the budget.
function nav.maxFirst(lengths: { number }, stepGap: number, viewport: number, cueSpan: number): number
    local n = #lengths
    if n <= 1 then
        return 1
    end
    local best = n
    local used = 0
    for index = n, 1, -1 do
        used = if index == n then lengths[index] else used + stepGap + lengths[index]
        local lead = if index > 1 then cueSpan else 0
        if used <= viewport - lead then
            best = index
        else
            break
        end
    end
    return best
end

-- The visible slice starting at `first` inside an overflowing capsule of
-- length `viewport`, reserving `cueSpan` on each edge that hides workspaces.
function nav.windowAt(lengths: { number }, stepGap: number, viewport: number, cueSpan: number, first: number): OverflowWindow
    local n = #lengths
    if n == 0 then
        return {
            first = 1,
            last = 0,
            hiddenBefore = 0,
            hiddenAfter = 0,
            overflowsSingle = false,
            bodyBudget = math.max(0, viewport),
            usedLength = 0,
        }
    end
    local start = math.clamp(math.floor(first), 1, n)
    local leadCost = if start > 1 then cueSpan else 0
    local tailSpan = spanOf(lengths, stepGap, start, n)
    if start == n or tailSpan <= viewport - leadCost then
        local budget = math.max(0, viewport - leadCost)
        return {
            first = start,
            last = n,
            hiddenBefore = start - 1,
            hiddenAfter = 0,
            overflowsSingle = tailSpan > budget,
            bodyBudget = budget,
            usedLength = tailSpan,
        }
    end
    local budget = math.max(0, viewport - leadCost - cueSpan)
    local used = lengths[start]
    local last = start
    local overflowsSingle = used > budget
    if not overflowsSingle then
        while last < n and used + stepGap + lengths[last + 1] <= budget do
            used += stepGap + lengths[last + 1]
            last += 1
        end
    end
    return {
        first = start,
        last = last,
        hiddenBefore = start - 1,
        hiddenAfter = n - last,
        overflowsSingle = overflowsSingle,
        bodyBudget = budget,
        usedLength = used,
    }
end

-- Resolves the current overflow slice from persisted `state`: preserves the
-- user's manual scroll position across unrelated redraws, and auto-reveals
-- `focusedIndex` on initial overflow or whenever the focused workspace changes.
function nav.resolveWindow(lengths: { number }, stepGap: number, viewport: number, cueSpan: number,
    state: { [string]: any }, focusedIndex: number?, focusedId: string?): OverflowWindow
    local limit = nav.maxFirst(lengths, stepGap, viewport, cueSpan)
    local savedFirst = state.workspaceViewFirst
    local isInitial = type(savedFirst) ~= "number"
    local focusedChanged = focusedId ~= nil and focusedId ~= state.workspaceViewFocusedId
    local first = if type(savedFirst) == "number" then math.clamp(math.floor(savedFirst), 1, limit) else 1
    local win = nav.windowAt(lengths, stepGap, viewport, cueSpan, first)

    if (isInitial or focusedChanged) and focusedIndex ~= nil then
        if focusedIndex < win.first then
            win = nav.windowAt(lengths, stepGap, viewport, cueSpan, math.clamp(focusedIndex, 1, limit))
        elseif focusedIndex > win.last then
            local stop = math.min(focusedIndex, limit)
            local chosen = stop
            for cand = win.first + 1, stop do
                if nav.windowAt(lengths, stepGap, viewport, cueSpan, cand).last >= focusedIndex then
                    chosen = cand
                    break
                end
            end
            win = nav.windowAt(lengths, stepGap, viewport, cueSpan, chosen)
        end
    end

    state.workspaceViewFirst = win.first
    state.workspaceViewFocusedId = focusedId
    return win
end

-- Steps the overflow viewport by `delta` steps (positive = forward/down/right,
-- negative = backward/up/left), guaranteeing each forward step advances the
-- trailing edge until clamped at `maxFirst`.
function nav.stepWindow(lengths: { number }, stepGap: number, viewport: number, cueSpan: number,
    currentFirst: number, delta: number): number
    local limit = nav.maxFirst(lengths, stepGap, viewport, cueSpan)
    local cur = math.clamp(math.floor(currentFirst), 1, limit)
    if delta == 0 or limit <= 1 then
        return cur
    end
    for _ = 1, math.abs(delta) do
        if delta > 0 then
            if cur >= limit then
                break
            end
            local curLast = nav.windowAt(lengths, stepGap, viewport, cueSpan, cur).last
            local cand = cur + 1
            while cand < limit and nav.windowAt(lengths, stepGap, viewport, cueSpan, cand).last <= curLast do
                cand += 1
            end
            cur = cand
        else
            if cur <= 1 then
                break
            end
            cur -= 1
        end
    end
    return cur
end

return table.freeze(nav)
