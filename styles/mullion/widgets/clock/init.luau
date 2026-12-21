-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
-- Copyright (C) 2026 olujicz
--
-- Modified by olujicz: 2026-12-11 to 2026-12-19.
-- OmniWM's Default clock widget, drawn only by look.clockBar; Mullion ships
-- it to give it its own options (settings.luau): the date, the icon, how
-- many events and how many reminders the calendar panel shows.

local look = require("../lib/look")
local calendar = require("../lib/calendar")

local function parts(ctx)
    local data = ctx.data
    -- data.clock is the locale's short time: "20:05", "8:05 PM", "8:05 p.m.",
    -- "오후 8:05", "下午8:05". Whatever is around the digits is the meridiem.
    local before, hour, minute, after =
        string.match(string.gsub(data.clock, "\u{202F}", " "), "^(.-)%s*(%d+)[:.](%d%d)%s*(.-)$")
    local meridiem = if before and before ~= "" then before else after
    if not hour then
        hour, minute, meridiem = os.date("%H"), os.date("%M"), ""
    end
    return {
        time = data.clock,
        date = data.date,
        hour = string.format("%02d", tonumber(hour)),
        minute = minute,
        meridiem = if meridiem ~= "" then string.lower(meridiem) else nil,
        meridiemFirst = before ~= nil and before ~= "",
        showDate = ctx.select("settings", "date") ~= false,
        showIcon = ctx.select("settings", "icon") == true,
    }
end

function render(ctx)
    local button = look.clockBar(ctx, parts(ctx))
    button.onClick = ui.popout
    return button
end

function popout(ctx)
    return calendar.popout(ctx)
end
