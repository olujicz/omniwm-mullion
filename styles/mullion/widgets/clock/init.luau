-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
-- Copyright (C) 2026 olujicz
--
-- Modified by olujicz: 2026-12-11 to 2026-12-27.
-- OmniWM's Default clock widget with Mullion's own clock: digits that roll,
-- on the glass tile of pills.barButton. Its options (settings.luau): the
-- date, the icon, how many events and how many reminders the calendar panel
-- shows.

local look = require("../lib/look")
local calendar = require("../lib/calendar")
local glass = require("../lib/mullion/glass")
local menubar = require("../lib/mullion/menubar")
local pills = require("../lib/mullion/pills")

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

-- Clock digits that roll: each digit is a column of 0 to 9 behind a mask,
-- slid to its value with a soft spring when the minute turns, like an
-- odometer. Keyed from the right, so a ones digit keeps its column when
-- the hour gains a digit; other characters (a 12-hour clock's "AM") are
-- plain text. The cell is a fixed width so the column never jitters.
local ROLL = table.freeze({ response = 0.42, bounce = 0.08 })

local function rolling(ctx, key: string, text: string, label: { [string]: any })
    label.fontSmoothing = glass.fontSmoothing(ctx)
    local size = label.size
    -- 0.60 gives the 18 pt hour and minute an 11 pt cell width on the 48 pt
    -- bar, keeping stacked digits aligned and preventing narrow digits like
    -- "1" from drifting apart. A row as tall as the size keeps the hour and
    -- minute closer together than the time is to the date.
    local width = math.ceil(size * 0.60)
    local height = math.ceil(size)
    local count = utf8.len(text) or 0
    local row = { key = key, gap = 0 }
    local index = 0
    for _, code in utf8.codes(text) do
        index += 1
        local place = tostring(count - index)
        if code >= 48 and code <= 57 then
            local strip = {
                key = "strip",
                w = width,
                gap = 0,
                align = "topLeading",
                dy = -(code - 48) * height,
                animate = ROLL,
                appear = { animate = "none" },
            }
            for digit = 0, 9 do
                local props = table.clone(label)
                props.text = tostring(digit)
                strip[#strip + 1] = ui.box { key = tostring(digit), w = width, h = height, ui.text(props) }
            end
            row[#row + 1] = ui.stack {
                key = "digit:" .. place,
                w = width,
                h = height,
                decorative = true,
                ui.path {
                    key = "clip",
                    d = "M0 0 H1 V1 H0 Z",
                    viewBox = { 0, 0, 1, 1 },
                    w = width,
                    h = height,
                    mask = true,
                },
                ui.column(strip),
            }
        else
            local props = table.clone(label)
            props.text = utf8.char(code)
            row[#row + 1] = ui.box { key = "literal:" .. place, h = height, ui.text(props) }
        end
    end
    return ui.row(row)
end

-- The weekday and the day of the month under the vertical clock, worked out
-- once per date (`date` is ctx.data.date, which changes at midnight in the
-- same update as ctx.data.clock). OmniWM counts any os.time() call during a
-- draw as reading ctx.data.seconds, but only for that draw: it collects a
-- draw's reads afresh each time. So the draw after a date change brings one
-- extra redraw a second later, and otherwise the clock redraws only when
-- ctx.data.clock changes, once a minute.
local day = { date = nil :: string?, weekday = "", monthDay = "" }

local function dayParts(ctx, date: string): (string, string)
    if day.date ~= date then
        local now = os.time()
        day.date = date
        day.weekday = ctx.format.date(now, "EEE") or ""
        day.monthDay = ctx.format.date(now, "d") or ""
    end
    return day.weekday, day.monthDay
end

-- Clock on vertical and horizontal bars: rolling odometer digits, plus the
-- date when the clock's "Show date" option is on. Click opens the calendar
-- (month and events). It reads no time while drawing (dayParts aside), and
-- menubar.shows does not age the helper's reading for it, so it redraws
-- once a minute, not every second.
local function draw(ctx, m)
    if not menubar.shows(ctx, "clock") then
        return pills.anchor(ctx)
    end
    local dark = not glass.isLight(ctx)
    local shadow = if dark then glass.TEXT_SHADOW else nil
    local shadowRadius = if dark then 2 else nil
    local shadowOffset = if dark then glass.TEXT_LIFT else nil

    if not glass.isVertical(ctx) then
        local textSize = glass.barTextSize(ctx)
        local props: { [any]: any } = { gap = 0, hover = glass.HOVER }
        if m.showIcon then
            props[#props + 1] =
                look.barGlyph(ctx, { name = "calendar", size = textSize - 1, color = glass.idleSymbol(ctx) })
            props[#props + 1] = ui.box { w = 5, h = 1 }
        end
        if m.showDate then
            -- ctx.data.date, which OmniWM formats from the same EEEdMMM
            -- template, so the clock reads no time while drawing.
            props[#props + 1] = ui.text {
                text = m.date,
                size = textSize - 1,
                weight = "medium",
                color = glass.IDLE_HINT,
                fontSmoothing = glass.fontSmoothing(ctx),
            }
            props[#props + 1] = ui.box { w = 7, h = 1 }
        end
        local digitStyle = {
            size = textSize,
            weight = "semibold",
            style = "rounded",
            color = "foreground/0.94",
            shadow = shadow,
            shadowRadius = shadowRadius,
            shadowOffset = shadowOffset,
        }
        -- "下午8:05", "오후 8:05": the meridiem goes where the locale puts it.
        local function meridiem()
            return ui.text {
                fontSmoothing = glass.fontSmoothing(ctx),
                text = m.meridiem,
                size = math.max(10, textSize - 2),
                weight = "semibold",
                color = glass.IDLE_HINT,
            }
        end
        if m.meridiem and m.meridiemFirst then
            props[#props + 1] = meridiem()
            props[#props + 1] = ui.box { w = 3, h = 1 }
        end
        props[#props + 1] = rolling(ctx, "hour", m.hour, digitStyle)
        props[#props + 1] = ui.text {
            fontSmoothing = glass.fontSmoothing(ctx),
            text = ":",
            size = textSize,
            weight = "semibold",
            style = "rounded",
            dy = -0.5,
            color = "foreground/0.72",
            shadow = shadow,
            shadowRadius = shadowRadius,
            shadowOffset = shadowOffset,
        }
        props[#props + 1] = rolling(ctx, "minute", m.minute, digitStyle)
        if m.meridiem and not m.meridiemFirst then
            props[#props + 1] = ui.box { w = 3, h = 1 }
            props[#props + 1] = meridiem()
        end
        props.help = m.date .. " " .. m.time
        return pills.barButton(ctx, props)
    end

    local w = glass.pillWidth(ctx)
    local factor = w / 32
    local hourSize = math.round(16 * factor)
    -- One size for both rows: the hour leads by weight and tone, as a 1 pt
    -- step read as a mistake.
    local minuteSize = hourSize
    local smallSize = math.max(10, math.round(10 * factor))
    local iconSize = math.round(11 * factor)
    -- hover: the clock widget adds its click after this returns; barButton
    -- adds pressable motion whenever hover is set.
    local props = { gap = 0, hover = glass.HOVER }
    if m.showIcon then
        props[#props + 1] = look.barGlyph(ctx, { name = "calendar", size = iconSize, color = glass.idleSymbol(ctx) })
        props[#props + 1] = ui.box { w = 1, h = 2 }
    else
        -- Clear the top 21 pt capsule curve evenly with the date at the bottom.
        props[#props + 1] = ui.box { w = 1, h = glass.px(ctx, 2.5) }
    end
    -- The hour leads, bold; the minutes sit lighter under it. A subtle 1 pt
    -- shadow keeps white digits crisp over bright wallpaper in Dark Mode,
    -- while Light Mode stays clean without a dark halo behind dark text.
    props[#props + 1] = rolling(ctx, "hour", m.hour, {
        size = hourSize,
        weight = "bold",
        style = "rounded",
        shadow = shadow,
        shadowRadius = shadowRadius,
        shadowOffset = shadowOffset,
    })
    props[#props + 1] = rolling(ctx, "minute", m.minute, {
        size = minuteSize,
        weight = "medium",
        style = "rounded",
        color = "foreground/0.86",
        shadow = shadow,
        shadowRadius = shadowRadius,
        shadowOffset = shadowOffset,
    })
    if m.meridiem then
        props[#props + 1] = ui.text {
            fontSmoothing = glass.fontSmoothing(ctx),
            text = m.meridiem,
            size = smallSize,
            weight = "semibold",
            color = glass.IDLE_HINT,
            maxWidth = w - 2,
        }
    end
    if m.showDate then
        local weekday, monthDay = dayParts(ctx, m.date)
        props[#props + 1] = ui.box { w = 1, h = 4 }
        props[#props + 1] = glass.insetRule(ctx, w)
        props[#props + 1] = ui.box { w = 1, h = 4 }
        props[#props + 1] = ui.text {
            text = weekday,
            size = smallSize,
            weight = "medium",
            color = glass.CAPTION_COLOR,
            maxWidth = w - 2,
            fontSmoothing = glass.fontSmoothing(ctx),
        }
        props[#props + 1] = ui.text {
            fontSmoothing = glass.fontSmoothing(ctx),
            text = monthDay,
            size = smallSize + 1,
            weight = "semibold",
            style = "rounded",
            color = "foreground/0.9",
            maxWidth = w - 2,
        }
        props[#props + 1] = ui.box { w = 1, h = glass.px(ctx, 1.5) }
    elseif not m.showIcon then
        -- Balance the 2.5 pt top spacer when showing time alone.
        props[#props + 1] = ui.box { w = 1, h = glass.px(ctx, 2.5) }
    end
    props.help = m.date .. " " .. m.time
    return pills.barButton(ctx, props)
end

function render(ctx)
    local button = draw(ctx, parts(ctx))
    button.onClick = ui.popout
    return button
end

function popout(ctx)
    return calendar.popout(ctx)
end
