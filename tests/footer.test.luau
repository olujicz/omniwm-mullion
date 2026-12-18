-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for footer.layout in styles/mullion/lib/mullion/footer.luau: the
-- settings rows that end a panel move to its edge, and their hover
-- highlight reaches into the panel's margin while their text stays put.
-- Run: zsh tests/sources.zsh && luau tests/footer.test.luau

local host = require("./host")
local footer = host.lib("mullion/footer")

local WIDTH, PAD = 300, 14

local function row(text: string): any
    return footer.row(host.look, text, "settings", WIDTH)
end

-- How far node's left edge is from the panel's, by the spacers before it.
local function leading(line: any, node: any): number
    local x = 0
    for _, child in ipairs(line) do
        if child == node then
            return x
        end
        x += child.w
    end
    error("node not in its line")
end

do
    local content = { w = WIDTH }
    local first, second = row("Wi-Fi Settings…"), row("Network Settings…")
    local panel: { [any]: any } = { pad = PAD, gap = 8, content, first, second }
    footer.layout(panel, 1)
    host.check("body keeps the content", panel[1][1], content)
    host.check("footer left the body", #panel[1], 1)
    local lines = panel[2]
    for index, node in { first, second } do
        local line = lines[#lines - 2 + index]
        local name = "row " .. index
        host.check(name .. ": highlight reaches into both margins", node.w, WIDTH + 6)
        host.check(name .. ": text stays flush", panel.pad + leading(line, node) + node[1].w, PAD)
    end
end

-- A panel without a footer is left as it is.
do
    local content = { w = WIDTH }
    local panel: { [any]: any } = { pad = PAD, gap = 8, content }
    footer.layout(panel, 1)
    host.check("no footer: untouched", panel[1] == content and panel.pad == PAD, true)
end

host.done("footer")
