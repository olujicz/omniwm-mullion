-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Properties OmniWM ignores: gap and center on a stack, and dx, dy and align
-- on a child of a row or column. Checked on the bar buttons and on Control
-- Center's first page.
-- Run: zsh tests/sources.zsh && luau tests/ignored-props.test.luau

local host = require("./host")
local pills = host.lib("mullion/pills")
local controlCenter = host.lib("mullion/control-center")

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

host.done("ignored-props")
