-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Menu bar apps (OmniWM's status-item widget) on Mullion's bar: the widget
-- hands pills.barButton one ui.icon (Themed, 18 pt per 32 pt of bar) or one
-- ui.image (Mirror, the menu bar item's own size per 32 pt). At every bar
-- size the child fits Mullion's app icon box (look.size.icon per 32 pt) and
-- keeps its shape; a wide mirror stays inside a vertical capsule and widens
-- a horizontal one.
-- Run: luau tests/status-item.test.luau

local test = require("./check")
local glass = require("../styles/mullion/lib/mullion/glass")
local pills = require("../styles/mullion/lib/mullion/pills")

local ICON = 16.5 -- Mullion's look.size.icon, per 32 pt of bar

local ui = setmetatable({}, {
    __index = function(_, kind: string)
        return function(props)
            props._kind = kind
            return props
        end
    end,
})
for _, fn in { glass.props, pills.barButton } do
    (getfenv(fn) :: any).ui = ui
end
glass.bindLook({
    px = function(ctx, role: string)
        assert(role == "icon", "only the icon size is stubbed")
        return ICON * ctx.select("bar", "style", "height") / 32
    end,
})

local check = test.ok

local function context(height: number, vertical: boolean)
    return {
        select = function(...)
            local path = { ... }
            if path[1] == "bar" and path[2] == "style" then
                if path[3] == "height" then
                    return height
                elseif path[3] == "vertical" then
                    return vertical
                end
            end
            return nil
        end,
        data = { bar = { style = { vertical = vertical } } },
        state = {},
    }
end

-- The node whose children include child.
local function parentOf(node: any, child: any): any
    if type(node) ~= "table" then
        return nil
    end
    for _, value in ipairs(node) do
        if value == child then
            return node
        end
        local found = parentOf(value, child)
        if found then
            return found
        end
    end
    return nil
end

local BARS = {
    { height = 40, vertical = true },
    { height = 44, vertical = true },
    { height = 48, vertical = true },
    { height = 50, vertical = true },
    { height = 32, vertical = false },
    { height = 38, vertical = false },
}

local EPS = 0.01

for _, bar in BARS do
    local name = string.format("%s %d pt", if bar.vertical then "vertical" else "horizontal", bar.height)
    local scale = bar.height / 32
    local box = ICON * scale
    local size = glass.pillWidth(context(bar.height, bar.vertical))

    local cases = {
        { label = "themed icon", child = ui.icon { app = "com.example.app", w = 18 * scale, h = 18 * scale } },
        { label = "square mirror", child = ui.image { image = "img", w = 22 * scale, h = 22 * scale } },
        { label = "tall mirror", child = ui.image { image = "img", w = 24 * scale, h = 37 * scale } },
        { label = "wide mirror", child = ui.image { image = "img", w = 64 * scale, h = 22 * scale } },
    }
    for _, case in cases do
        local what = name .. " " .. case.label
        local child = case.child
        local ratio = child.w / child.h
        local tree = pills.barButton(context(bar.height, bar.vertical), {
            onClick = "status-item activate x menu 1",
            help = "App",
            child,
        })

        check(what .. " height", child.h <= box + EPS, string.format("%.2f over %.2f", child.h, box))
        check(
            what .. " shape",
            math.abs(child.w / child.h - ratio) < EPS,
            string.format("%.3f, was %.3f", child.w / child.h, ratio)
        )
        if bar.vertical then
            check(what .. " width", child.w <= box + EPS, string.format("%.2f over %.2f", child.w, box))
        end

        local parent = parentOf(tree, child)
        check(what .. " drawn", parent ~= nil, "not in the tree")
        if parent then
            check(
                what .. " fits across",
                parent.w == nil or parent.w >= child.w - EPS,
                string.format("%.2f in %s", child.w, tostring(parent.w))
            )
            check(
                what .. " fits along",
                parent.h == nil or parent.h >= child.h - EPS,
                string.format("%.2f in %s", child.h, tostring(parent.h))
            )
            check(
                what .. " capsule",
                (parent.w or size) <= size + EPS or not bar.vertical,
                string.format("%s across a %.2f bar capsule", tostring(parent.w), size)
            )
        end
    end
end

-- A glyph button keeps its sizes (only a lone image or app icon is fitted).
do
    local ctx = context(48, true)
    local glyph = ui.symbol { name = "menubar.rectangle", w = 30, h = 30 }
    pills.barButton(ctx, { help = "Select an app", glyph })
    check("symbol untouched", glyph.w == 30 and glyph.h == 30, string.format("%s x %s", glyph.w, glyph.h))
end

test.done("status-item")
