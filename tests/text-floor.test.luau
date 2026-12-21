-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Text floor at every bar size: renders the clock and the workspace badge
-- counts, whose sizes tests/text-floor.test.zsh cannot read from the code,
-- and finds no text under 10 pt. On a window icon too narrow for a 10 pt
-- count (a badge under 14 pt), the unread badge becomes the dot and the
-- window count goes; the scratchpad count stands alone and always fits.
-- Run: zsh tests/sources.zsh && luau tests/text-floor.test.luau

local test = require("./check")
local glass = require("../styles/mullion/lib/mullion/glass")
local pills = require("../styles/mullion/lib/mullion/pills")
local hooks = require("../styles/mullion/lib/mullion/workspace-hooks")

local FLOOR = 10

local texts: { any } = {}
local ui = setmetatable({}, {
    __index = function(_, kind: string)
        return function(props)
            props._kind = kind
            if kind == "text" then
                texts[#texts + 1] = props
            end
            return props
        end
    end,
})
for _, fn in { glass.divider, pills.clockBar, hooks.countBadge } do
    (getfenv(fn) :: any).ui = ui
end

local check = test.check

-- Every text drawn since the last call, at or over the floor; returns their
-- texts, joined by spaces.
local function floorHolds(name: string): string
    local drawn = {}
    for _, props in texts do
        drawn[#drawn + 1] = tostring(props.text)
        if type(props.size) ~= "number" or props.size < FLOOR then
            test.fail(name, string.format("%q at %s pt", tostring(props.text), tostring(props.size)))
        end
    end
    table.clear(texts)
    return table.concat(drawn, " ")
end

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
        format = {
            date = function(_, pattern: string)
                return if pattern == "d" then "28" else "Wed"
            end,
        },
        data = {},
        state = {},
    }
end

-- Mullion's look.size, per 32 pt of bar (glass.SIZE, which lib/look.luau
-- hands the skin), so the sizes tested are the ones drawn.
local SIZE = require("./host").lib("mullion/glass").SIZE
local ICON = assert(SIZE.icon, "no glass.SIZE.icon")
local SLOT = assert(SIZE.slot, "no glass.SIZE.slot")

-- OmniWM's workspace metrics for a bar this thick (the item is the bar less
-- 4 pt).
local function metrics(height: number)
    return { icon = ICON * height / 32, slot = SLOT * height / 32, item = height - 4 }
end

-- Vertical bars from docs/bar-size.md; horizontal at OmniWM's 32 pt default
-- and a taller 38 pt.
local BARS = {
    { height = 40, vertical = true },
    { height = 44, vertical = true },
    { height = 48, vertical = true },
    { height = 50, vertical = true },
    { height = 32, vertical = false },
    { height = 38, vertical = false },
}

check("caption size", glass.CAPTION_SIZE, FLOOR)

-- Every vertical bar has room for counts; horizontal ones this slim do not.
for _, bar in BARS do
    local name = string.format("%s %d pt", if bar.vertical then "vertical" else "horizontal", bar.height)
    local ctx = context(bar.height, bar.vertical)

    pills.clockBar(
        ctx,
        { hour = "10", minute = "42", meridiem = "pm", showDate = true, date = "Wed 28", time = "10:42 pm" }
    )
    -- The clock keeps its AM/PM and its date (the digits roll, so each
    -- digit 0-9 is drawn per place).
    local clock = " " .. floorHolds(name .. " clock") .. " "
    local parts: { string } = if bar.vertical then { "pm", "Wed", "28" } else { "pm", "Wed" }
    for _, part in parts do
        check(name .. " clock shows " .. part, string.find(clock, " " .. part .. " ", 1, true) ~= nil, true)
    end

    local m = metrics(bar.height)
    -- A 10 pt count needs a 14 pt badge; icons in a slot under 24 pt get a
    -- smaller one.
    local fits = m.slot >= 24
    check(name .. " fits a count", fits, bar.vertical)

    local count = hooks.countBadge("3", m)
    check(name .. " count text", floorHolds(name .. " count"), if fits then "3" else "")
    check(name .. " count badge", count.fill, if fits then "background/0.85" else nil)
    check(name .. " count badge size", count.h, if fits then 14 else 1)

    local unread = hooks.notificationBadge({ badge = "12" }, "count", m)
    check(name .. " unread text", floorHolds(name .. " unread"), if fits then "12" else "")
    check(name .. " unread fill", unread.fill, "badge")
    check(name .. " unread shape", unread._kind, if fits then "stack" else "box")

    local scratchpad = hooks.scratchpadCount("2", {}, nil, { icon = m.icon, slot = m.icon, item = m.item })
    check(name .. " scratchpad text", floorHolds(name .. " scratchpad"), "2")
    check(name .. " scratchpad badge", scratchpad.h, 14)
end

-- A leading meridiem ("오후 8:05") is drawn before the hour on a horizontal bar.
do
    local function inOrder(tree: any, out: { string })
        if type(tree) ~= "table" then
            return out
        end
        if type(tree.text) == "string" then
            table.insert(out, tree.text)
        end
        for _, child in ipairs(tree) do
            inOrder(child, out)
        end
        return out
    end
    local function order(first: boolean): { string }
        local drawn = pills.clockBar(context(32, false), {
            hour = "08",
            minute = "05",
            meridiem = "오후",
            meridiemFirst = first,
            showDate = false,
            date = "Wed 28",
            time = "오후 8:05",
        })
        return inOrder(drawn, {})
    end
    local first, after = order(true), order(false)
    check("meridiem first: leads", first[1], "오후")
    check("meridiem after: trails", after[#after], "오후")
end

-- White ink at the given opacity on a Dark Mode capsule over a white
-- wallpaper (#F4F4F2), where the glass adds almost nothing and the capsule
-- is its tint composited over the wallpaper.
local function channel(v: number): number
    local c = v / 255
    return if c <= 0.03928 then c / 12.92 else ((c + 0.055) / 1.055) ^ 2.4
end
local function contrastOnBright(color: string?): number
    local fill = glass.props({}, nil).fill
    local alpha = (tonumber(fill:sub(8, 9), 16) :: number) / 255
    local grey = (tonumber(fill:sub(2, 3), 16) :: number) * alpha + 244 * (1 - alpha)
    local ink = tonumber(if color then color:match("^foreground/([%d.]+)$") else nil) or 1
    local text = 255 * ink + grey * (1 - ink)
    return (channel(text) + 0.05) / (channel(grey) + 0.05)
end

-- The vertical clock's texts keep 4.5:1 on a capsule over a white wallpaper.
do
    table.clear(texts)
    pills.clockBar(context(48, true), { hour = "10", minute = "42", showDate = true, date = "Wed 28", time = "10:42" })
    for _, props in texts do
        check("clock " .. tostring(props.text) .. ": 4.5:1 over white", contrastOnBright(props.color) >= 4.5, true)
    end
    table.clear(texts)
end

-- The clock reads no time while drawing, as OmniWM counts any os.time()
-- call as reading ctx.data.seconds and would redraw it every second: the
-- date comes from ctx.data.date, and the vertical clock's weekday and day
-- are worked out again only when that changes.
do
    local calls = 0
    local counting = setmetatable({
        time = function(...)
            calls += 1
            return os.time(...)
        end,
    }, { __index = os })
    local env = getfenv(pills.clockBar) :: any
    env.os = counting
    local function draw(vertical: boolean, date: string): number
        calls = 0
        pills.clockBar(
            context(48, vertical),
            { hour = "10", minute = "42", showDate = true, date = date, time = "10:42" }
        )
        table.clear(texts)
        return calls
    end
    draw(true, "Wed 28")
    check("vertical clock: no time read", draw(true, "Wed 28"), 0)
    check("horizontal clock: no time read", draw(false, "Wed 28"), 0)
    check("vertical clock: date changed", draw(true, "Thu 29"), 1)
    check("vertical clock: then none", draw(true, "Thu 29"), 0)
    env.os = nil
end

test.done("text-floor (luau)")
