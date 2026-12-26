-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for the clock widget (styles/mullion/widgets/clock): the hour,
-- minute and meridiem it shows for OmniWM's clock text in each locale's
-- form, and its calendar popout before the calendar has loaded.
-- Run: zsh tests/sources.zsh && luau tests/clock-widget.test.luau

local host = require("./host")
local clock = host.widget("clock")

-- The digits a rolled number shows: each is a column of 0 to 9, slid up by
-- as many cells as its digit.
local function digits(row: any): string
    local shown = ""
    for _, cell in ipairs(row) do
        local strip = host.find(cell, "strip")
        shown ..= string.format("%d", -strip.dy / cell.h)
    end
    return shown
end

-- What a horizontal bar's clock shows for ctx.data.clock = `text`: its hour
-- and minute, its meridiem, and whether that comes before the hour.
local function parts(text: string)
    local button = clock.render(host.ctx({
        clock = text,
        settings = { date = false },
        bar = { style = { vertical = false } },
    }))
    local m = { hour = digits(host.find(button, "hour")), minute = digits(host.find(button, "minute")) } :: any
    local pastHour = false
    local function walk(node: any)
        if node.key == "hour" or node.key == "minute" then
            pastHour = true
            return
        end
        if type(node.text) == "string" and node.text ~= ":" then
            m.meridiem, m.meridiemFirst = node.text, not pastHour
        end
        for _, child in ipairs(node) do
            walk(child)
        end
    end
    walk(button)
    return m
end

for _, case in
    {
        { "20:05", "20", "05", nil },
        { "8:05\u{202F}PM", "08", "05", "pm" },
        { "8:05\u{202F}p.m.", "08", "05", "p.m." },
        { "오후 8:05", "08", "05", "오후" },
        { "晚上8:05", "08", "05", "晚上" },
    }
do
    local m = parts(case[1])
    host.check(case[1] .. ": hour", m.hour, case[2])
    host.check(case[1] .. ": minute", m.minute, case[3])
    host.check(case[1] .. ": meridiem", m.meridiem, case[4])
end
-- Korean and Chinese put the meridiem first; the bar draws it there.
host.check("오후 8:05: meridiem first", parts("오후 8:05").meridiemFirst, true)
host.check("8:05 PM: meridiem after", parts("8:05\u{202F}PM").meridiemFirst, false)

-- Before the calendar has loaded, the popout says so instead of nothing.
do
    local function says(tree: any, text: string): boolean
        if type(tree) ~= "table" then
            return false
        end
        if tree.text == text then
            return true
        end
        for k, child in tree do
            if k ~= "kind" and says(child, text) then
                return true
            end
        end
        return false
    end
    local panel = clock.popout(host.ctx())
    host.check("no calendar: a panel", panel ~= nil, true)
    host.check("no calendar: loading", says(panel, "Loading…"), true)
end

host.done("clock-widget")
