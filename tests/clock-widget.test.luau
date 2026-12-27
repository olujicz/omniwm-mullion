-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for the clock widget (styles/mullion/widgets/clock): the hour,
-- minute and meridiem it reads from OmniWM's clock text in each locale's
-- form, and its calendar popout before the calendar has loaded.
-- Run: zsh tests/sources.zsh && luau tests/clock-widget.test.luau

local host = require("./host")
local clock = host.widget("clock")

-- What render hands look.clockBar for ctx.data.clock = `text`.
local function parts(text: string)
    local button = clock.render(host.ctx({ clock = text }))
    return button[1]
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

-- OmniWM's own clock widget, for someone who uses it with Mullion, asks
-- look.clockBar for the clock and draws a plain one without it. It hands over
-- no meridiemFirst.
do
    local look = host.lib("look")
    host.check("look offers the clock", look.clockBar, host.lib("mullion/pills").clockBar)
    local ctx = host.ctx({ bar = { style = { vertical = true } } })
    local m = { time = "8:05 PM", date = "Wed 23 Dec", hour = "08", minute = "05", meridiem = "pm", showDate = true }
    host.check("OmniWM's clock: tooltip", look.clockBar(ctx, m).help, "Wed 23 Dec 8:05 PM")
end

host.done("clock-widget")
