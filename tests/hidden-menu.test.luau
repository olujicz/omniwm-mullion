-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- The Hidden Bar menus (look.hiddenMenuRow and look.hiddenMenuPanel) draw
-- separators and shortcuts as Mullion's other menus do: the parts in
-- lib/mullion/glass.luau. The rows are built as OmniWM's hidden-bar-menu
-- widget (OmniWM 0.9.7) builds them. Run: just test, or
-- zsh tests/sources.zsh && luau tests/hidden-menu.test.luau

local host = require("./host")
local check = host.check
local glass = host.lib("mullion/glass")
local look = host.lib("look")

local WIDTH = 304

local function item(shortcut: string): any
    local props = {
        w = WIDTH,
        h = 28,
        pad = 5,
        gap = 6,
        { text = "", w = 14, size = 13 },
        { text = "Open", grow = 1, maxWidth = 184, size = 13 },
        { text = shortcut, maxWidth = 80, size = 12 },
        { w = 10, h = 10 },
    }
    look.hiddenMenuRow(props, { title = "Open", shortcut = shortcut }, "item")
    return props
end

-- What a node draws, as text: "symbol:command" or the text itself.
local function drawn(node: any, out: { string }): { string }
    if node.kind == "ui.symbol" then
        out[#out + 1] = "symbol:" .. node.name
    elseif node.text and node.text ~= "" then
        out[#out + 1] = node.text
    end
    for _, child in ipairs(node) do
        drawn(child, out)
    end
    return out
end

-- Shortcuts.
check(
    "shortcut: modifier symbols and the key",
    table.concat(drawn(item("⇧⌘Q"), {}), " "),
    "Open symbol:shift symbol:command Q"
)
check("shortcut: none", table.concat(drawn(item(""), {}), " "), "Open")
check(
    "shortcut: a named key stays whole",
    table.concat(drawn(glass.menuShortcut("⌘F12"), {}), " "),
    "symbol:command F12"
)

-- Separators.
do
    local separator = { w = WIDTH, h = 9, pad = 4, { h = 1, grow = 1, fill = "border" } }
    look.hiddenMenuRow(separator, { separator = true }, "separator")
    local rows = { w = 320, pad = 8, gap = 0, item(""), separator, item("") }
    local menu = look.hiddenMenuPanel(host.ctx(), rows)
    local inner = 320 - glass.MENU.pad * 2
    check("separator: inset to the labels", menu[2][1].w, inner - glass.MENU.inset * 2)
    check("separator: does not grow past it", menu[2][1].grow, nil)
    check("separator: height", menu[2].h, glass.MENU.separatorH)
    check("menu: height fits its rows", menu.h, glass.MENU.pad * 2 + glass.MENU.rowH * 2 + glass.MENU.separatorH)
end

host.done("hidden-menu")
