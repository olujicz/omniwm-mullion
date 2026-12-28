-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Properties OmniWM ignores: gap and center on a stack, dx, dy and align on a
-- child of a row or column, and active, which no element has. Checked on the
-- bar buttons, the clock, the workspace capsule, Control Center's first page
-- and Now Playing.
-- Run: zsh tests/sources.zsh && luau tests/ignored-props.test.luau

local host = require("./host")
local pills = host.lib("mullion/pills")
local controlCenter = host.lib("mullion/control-center")
local mediaPanel = host.lib("mullion/media-panel")
local overflow = host.lib("mullion/workspace-overflow")

-- A look call's props are its first argument.
local function propsOf(node: any): any
    local wrapped = type(node.kind) == "string" and string.match(node.kind, "^look%.") and type(node[1]) == "table"
    return if wrapped and node[1].kind == nil then node[1] else node
end

local function ignored(node: any, found: { string }): { string }
    if type(node) ~= "table" then
        return found
    end
    if node.kind == "ui.stack" then
        for _, name in { "gap", "center" } do
            if node[name] ~= nil then
                table.insert(found, name .. " on ui.stack")
            end
        end
    end
    if propsOf(node).active ~= nil then
        table.insert(found, "active on " .. tostring(propsOf(node).key or node.kind))
    end
    local lays = node.kind == "ui.row" or node.kind == "ui.column"
    for _, child in ipairs(node) do
        if lays and type(child) == "table" then
            local props = propsOf(child)
            for _, name in { "dx", "dy", "align" } do
                if props[name] ~= nil then
                    table.insert(found, name .. " in " .. node.kind .. " on " .. tostring(props.key or child.kind))
                end
            end
        end
        ignored(child, found)
    end
    return found
end

local function check(name: string, tree: any)
    host.check(name, table.concat(ignored(tree, {}), ", "), "")
end

for _, vertical in { true, false } do
    local ctx = host.ctx({ bar = { style = { height = 48, vertical = vertical } } })
    local side = if vertical then "vertical" else "horizontal"
    check(side .. " button, one symbol", pills.barButton(ctx, { gap = 2, { kind = "ui.symbol" } }))
    check(side .. " button, two children", pills.barButton(ctx, { { kind = "ui.symbol" }, { kind = "ui.text" } }))
    local time = { time = "8:05 PM", date = "Wed 23 Dec", hour = "08", minute = "05", meridiem = "pm", showDate = true }
    check(side .. " clock", pills.clockBar(ctx, time))
end

-- The workspace capsule: whole, scrolled with cues, and in a room too small
-- for the cues.
for _, vertical in { true, false } do
    for name, room in { whole = 2000, cues = 200, tiny = 60 } do
        local cells, nodes, workspaces = {}, {}, {}
        for index = 1, 8 do
            local id = tostring(index)
            local workspace = { id = id, name = id, focused = index == 1, windows = {} }
            workspaces[index] = workspace
            cells[index] = { workspace = workspace, length = 40 }
            nodes[index] = { kind = "ui.box", key = "ws-" .. id }
        end
        local ctx = host.ctx({
            bar = {
                workspaces = workspaces,
                workspacesRoom = room,
                badges = "count",
                style = { height = 48, vertical = vertical },
            },
            workspaces = { { id = "1", focused = true } },
        })
        local metrics = { icon = 24.75, slot = 29.25, item = 44, vertical = vertical }
        local tree = overflow.wrap(ctx, cells, nodes, metrics, not vertical)
        local label = (if vertical then "vertical" else "horizontal") .. " workspaces, " .. name
        host.check(label .. ": has the selection", host.find(tree, "selection") ~= nil, true)
        host.check(label .. ": has cues", host.find(tree, "ws-overflow-trail") ~= nil, name == "cues")
        check(label, tree)
    end
end

do
    local ctx = host.ctx({
        volume = 40,
        brightness = { available = true, value = 50, displays = {} },
    })
    ctx.state.ccTitleHover = "sound"
    local page = controlCenter.panel(
        ctx,
        { w = 320, media = { title = "Song", artist = "Artist", bundle = "com.apple.Music", playing = true } },
        0.2,
        0.2
    )
    local chevron = host.find(page, "cc-open-sound")
    host.check("sound title: has its chevron", chevron ~= nil, true)
    host.check("sound title: chevron steps right on hover", chevron and chevron.dx, 2)
    check("control center", page)
end

do
    local page = mediaPanel.rows(host.ctx(), {
        title = "Song",
        artist = "Artist",
        bundle = "com.apple.Music",
        playing = true,
        shuffle = true,
        repeatMode = "all",
        repeating = true,
        repeatSymbol = "repeat",
        toggle = "media toggle",
        previous = "media previous",
        next = "media next",
        shuffleCommand = "media shuffle",
        repeatCommand = "media repeat",
    }, 300, {})
    for _, key in { "shuffle", "repeat" } do
        host.check("now playing: has " .. key, host.find(page, key) ~= nil, true)
    end
    check("now playing", page)
end

host.done("ignored-props")
