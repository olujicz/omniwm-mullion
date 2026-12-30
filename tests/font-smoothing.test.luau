-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- The bar's text is drawn without font smoothing in Dark Mode, where it
-- makes light text heavy enough to run together, and with it in Light Mode
-- (glass.fontSmoothing). Renders the text of every bar part in both.
-- Run: zsh tests/sources.zsh && luau tests/font-smoothing.test.luau

local host = require("./host")
local test = require("./check")
local check = test.check
local glass = host.lib("mullion/glass")
local pills = host.lib("mullion/pills")
local render = host.lib("mullion/workspace-render")
local badges = host.lib("mullion/workspace-badges")
local marks = host.lib("mullion/workspace-marks")
local scrollHud = host.lib("mullion/scroll-hud")
local clock = host.widget("clock")
local controls = host.widget("mullion-controls")
local live = host.widget("mullion-live")
local tray = host.widget("mullion-tray")

check("dark", glass.fontSmoothing(host.ctx({ appearance = "dark" })), false)
check("light", glass.fontSmoothing(host.ctx({ appearance = "light" })), true)

-- The visible texts under `node`, each as "<text>=<its fontSmoothing>".
local function texts(node: any, out: { string }): { string }
    if type(node) == "table" then
        if node.kind == "ui.text" and node.opacity ~= 0 then
            out[#out + 1] = tostring(node.text) .. "=" .. tostring(node.fontSmoothing)
        end
        for _, child in ipairs(node) do
            texts(child, out)
        end
    end
    return out
end

local M = { icon = 28, slot = 32, item = 44 }
-- Each part: a text it must show, and how it is drawn.
local PARTS: { [string]: { any } } = {
    clock = {
        "5",
        { clock = "8:05 PM", date = "Wed 23 Dec", settings = { date = true } },
        function(ctx)
            return pills.clockBar(ctx, clock.render(ctx)[1])
        end,
    },
    ["captioned tile"] = {
        "87%",
        {},
        function(ctx)
            return pills.captionedTile(ctx, 36, 16, "cpu", "87%")
        end,
    },
    weather = {
        "21°",
        {},
        function(ctx)
            return pills.weatherBar(ctx, { symbol = "sun.max", temp = "21°" })
        end,
    },
    ["input source"] = {
        "US",
        { inputSource = { id = "us", name = "U.S.", short = "US", sources = { { id = "us" }, { id = "de" } } } },
        controls.render,
    },
    ["hidden items"] = {
        "2",
        { hiddenBar = { available = true, enabled = true, items = { {}, {} } } },
        tray.render,
    },
    ["unread count"] = {
        "12",
        {},
        function()
            return badges.notificationBadge({ badge = "12" }, "count", M)
        end,
    },
    ["window count"] = {
        "3",
        {},
        function()
            return badges.countBadge("3", M)
        end,
    },
    ["workspace label"] = {
        "7",
        {},
        function(ctx)
            local style = { vertical = ctx.select("bar", "style", "vertical"), position = "left" }
            return marks.workspaceMarker(ctx, { id = "7", name = "7", focused = true, windows = {} }, style, M, true)
        end,
    },
    ["volume level"] = {
        "40",
        { volume = 40 },
        function(ctx)
            scrollHud.touch(ctx.state, "volumeHud", 40)
            return controls.render(ctx)
        end,
    },
    ["scratchpad count"] = {
        "4",
        {},
        function()
            return badges.scratchpadCount("4", {}, nil, M)
        end,
    },
}
for name, part in PARTS do
    for _, vertical in { true, false } do
        for appearance, want in { dark = "false", light = "true" } do
            local data = table.clone(part[2])
            data.appearance = appearance
            data.bar = { style = { height = 48, vertical = vertical } }
            local ctx = host.ctx(data)
            render.ctx = ctx
            local found = texts(part[3](ctx), {})
            render.ctx = nil
            local case = name .. ", " .. appearance .. (if vertical then ", vertical" else ", horizontal")
            check(case .. ": drawn", table.find(found, part[1] .. "=" .. want) ~= nil, true)
            for _, text in found do
                check(case, text, (string.gsub(text, "=.*", "=" .. want)))
            end
        end
    end
end

-- The minutes left before a meeting, in the ring of a vertical bar.
for appearance, want in { dark = false, light = true } do
    host.reset()
    local start = host.now + 720
    local tree = live.render(host.ctx({
        appearance = appearance,
        calendar = {
            access = "full",
            events = { { id = "M@" .. start, title = "Sync", start = start, ["end"] = start + 1800 } },
        },
    }))
    local minutes = host.find(tree, "meeting-minutes")
    check("meeting minutes, " .. appearance, minutes and minutes.fontSmoothing, want)
end

test.done("font-smoothing")
