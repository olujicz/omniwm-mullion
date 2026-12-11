--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- The workspace bar's plain logic, apart from its drawing
-- (workspace-hooks.luau), so tests can run it: a workspace's label, and the
-- workspace a scroll steps to.

local nav = {}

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

return table.freeze(nav)
