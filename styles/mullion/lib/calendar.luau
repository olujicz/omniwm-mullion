-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
-- Copyright (C) 2026 olujicz
--
-- Modified by olujicz: 2026-12-07 to 2026-12-12.
-- OmniWM's Default lib/calendar.luau with local changes:
-- * the next timed event within 12 hours sits on an accent card under the
--   month;
-- * the agenda is grouped under day headers ("Today (Mon, 7 Dec)"), each
--   event shows its start and end, and today's finished events stay greyed;
-- * the agenda covers today and tomorrow, up to the "Upcoming events shown"
--   option; with nothing left in those two days it shows the next few
--   events of the week instead, so it is never empty while some are coming;
-- * an event's countdown ("In 15 min") follows its times under the title,
--   where a long title can't cut it off;
-- * the next meeting names its Google Meet, Zoom, Teams or Webex call (links read
--   by the Mullion helper, widgets/helper) and gets a Join button from 30
--   minutes before it starts.
-- * under the agenda, Apple Reminders that are overdue or due today, with
--   a checkbox to complete each (lib/mullion/reminders.luau).
-- * a calendar button beside the month's buttons opens the Calendar app,
--   in place of the Open Calendar… row at the bottom;
-- * scrolling counts steps with util.scrollSteps (lib/mullion/util.luau), so
--   a mouse wheel notch is one month however small macOS makes its delta.

local look = require("./look")
local glass = require("./mullion/glass")
local actions = require("./actions")
local meetings = require("./mullion/meetings")
local agenda = require("./mullion/agenda")
local reminders = require("./mullion/reminders")
local util = require("./mullion/util")

local calendar = {}
local SOON = 12 * 3600
local AGENDA = 6
local PRECISE_POINTS_PER_STEP = 12
local PREVIOUS = "calendar month previous"
local NEXT = "calendar month next"

local function countdown(now: number, event): string?
    local minutes = math.ceil((event.start - now) / 60)
    if minutes <= 0 then
        return "Now"
    end
    if minutes < 60 then
        return string.format("In %d min", minutes)
    end
    return nil
end

-- "18 min left" or "1 h 5 min left" for a meeting under way.
local function remaining(now: number, finish: number): string
    local minutes = math.max(1, math.ceil((finish - now) / 60))
    if minutes < 60 then
        return string.format("%d min left", minutes)
    end
    local hours = math.floor(minutes / 60)
    local rest = minutes % 60
    return if rest == 0 then string.format("%d h left", hours) else string.format("%d h %d min left", hours, rest)
end

-- "14:30–14:45": start and end in the user's 12- or 24-hour clock ("jmm"
-- follows it, whatever the locale writes between hours and minutes).
local function timeRange(ctx, event): string
    local start = ctx.format.date(event.start, "jmm") or event.time
    local finish = ctx.format.date(event["end"], "jmm")
    return if finish then start .. "–" .. finish else start
end

-- "Today (Mon, 7 Dec)" for today and tomorrow, else OmniWM's day name.
local function dayHeader(ctx, event, relative: boolean): string
    local date = ctx.format.date(event.start, "EEEdMMM")
    return if relative and date then string.format("%s (%s)", event.day, date) else event.day
end

-- Local change: util.scrollSteps, where a wheel notch is one step.
local function scroll(ctx, event)
    local steps = util.scrollSteps(ctx, "monthScroll", event, PRECISE_POINTS_PER_STEP)
    for _ = 1, math.abs(steps) do
        omniwm.run(if steps > 0 then PREVIOUS else NEXT)
    end
end

-- Local change: ctx is typed any. OmniWM's calendar widget reads more of its
-- ctx (ctx.data.bar) after passing it here, and the type inferred from what
-- this function reads would not let it.
function calendar.state(ctx: any)
    local data = ctx.data.calendar
    if not data then
        return nil
    end
    local state = {}
    if data.access ~= "full" then
        return state
    end
    local now = ctx.data.seconds
    -- The same next meeting as the agenda's card (agenda.isNext).
    for _, event in data.events do
        if agenda.isNext(event, now, SOON, meetings.JOIN_BEFORE) then
            state.event = { title = event.title, color = event.color,
                countdown = countdown(now, event) or event.time }
            break
        end
    end
    return state
end

function calendar.model(ctx, compact: boolean?)
    local data = ctx.data.calendar
    if not data then
        return nil
    end
    local m = { access = data.access, previous = PREVIOUS, next = NEXT, today = "calendar month today",
        open = "calendar open", scroll = scroll }
    local month = data.month
    if month then
        local marked = {}
        for _, day in month.marked do
            marked[day] = true
        end
        m.month = { title = month.title, year = month.year, month = month.month,
            weekdays = month.weekdays, offset = month.offset, days = month.days,
            today = month.today, marked = marked }
    end
    if data.access == "full" then
        if compact then
            return m
        end
        local now = ctx.data.seconds
        local limit = tonumber((ctx.data.settings or {}).agendaEvents) or AGENDA
        local links = meetings.list(ctx)
        m.linksProblem = meetings.problem(ctx)
        local today = agenda.dayKey(now)
        local tomorrow = agenda.dayKey(agenda.tomorrowNoon(now))
        local first, firstEvent
        m.agenda, first, firstEvent = agenda.pick(data.events, {
            now = now, today = today, tomorrow = tomorrow, limit = limit,
            joinBefore = meetings.JOIN_BEFORE,
            dayKey = agenda.dayKey,
            build = function(event, key: string, over: boolean)
                local when = if event.allDay then "All day" else timeRange(ctx, event)
                return { title = event.title, color = event.color, day = event.day,
                    allDay = event.allDay, when = when, past = over, location = event.location,
                    key = key, header = dayHeader(ctx, event, key == today or key == tomorrow),
                    countdown = if event.allDay or over then nil else countdown(now, event),
                    join = if event.allDay or over then nil else meetings.link(links, event),
                    soon = not event.allDay and not over and event.start - now <= meetings.JOIN_BEFORE,
                    open = "calendar open " .. event.id }
            end,
        }, SOON)
        if first then
            m.upcoming = first
            first.running = firstEvent.start <= now
            local finish = firstEvent["end"]
            if first.running and finish and finish > firstEvent.start then
                first.left = remaining(now, finish)
                first.elapsed = math.clamp((now - firstEvent.start) / (finish - firstEvent.start), 0, 1)
            end
        end
    elseif data.access == "notDetermined" then
        m.action = { symbol = "calendar.badge.plus", text = "Allow Calendar access",
            command = "calendar authorize" }
    else
        m.action = { symbol = "lock.fill", text = "Open Calendar Privacy Settings…",
            command = "calendar settings" }
    end
    return m
end

-- The month's weekend columns (0 is the first), or nothing when they cannot
-- be told. OmniWM gives neither the weekend nor the first column's weekday,
-- so that comes from the month's 1st, and only in the Gregorian calendar
-- (another one numbers its years far from this one's). The weekend is
-- Saturday and Sunday, but Friday and Saturday where the week starts on
-- Saturday, or on Sunday with Hebrew or Arabic weekday names.
local function weekendColumns(month): { [number]: boolean }
    if type(month.year) ~= "number" or type(month.month) ~= "number" then
        return {}
    end
    local thisYear = (os.date("*t", os.time()) :: any).year
    if math.abs(month.year - thisYear) > 5 then
        return {}
    end
    local first = os.date("!*t", os.time({ year = month.year, month = month.month, day = 1, hour = 12 })) :: any
    -- 1 is Sunday, 7 Saturday.
    local start = (first.wday - 1 - month.offset) % 7 + 1
    local symbol = month.weekdays[1] or ""
    local letter = if symbol ~= "" and utf8.len(symbol) then utf8.codepoint(symbol) else 0
    local fridayFirst = start == 7 or (start == 1 and letter >= 0x590 and letter <= 0x6FF)
    return { [(7 - start) % 7] = true, [((if fridayFirst then 6 else 1) - start) % 7] = true }
end

local function grid(month, width: number)
    local cell = width / 7
    local weekend = weekendColumns(month)
    local rows = { w = width, gap = 2, center = false }
    local header = { gap = 0 }
    for _, symbol in month.weekdays do
        header[#header + 1] = ui.stack{ w = cell, h = 20,
            look.text{ text = symbol, size = 11, weight = "semibold", color = "secondaryForeground" } }
    end
    rows[#rows + 1] = ui.row(header)
    local week = { gap = 0 }
    for _ = 1, month.offset do
        week[#week + 1] = ui.box{ w = cell, h = 30 }
    end
    for day = 1, month.days do
        local today = day == month.today
        week[#week + 1] = ui.column{ w = cell, h = 30, gap = 1.5, center = true,
            ui.stack{ w = 24, h = 24, radius = look.radius(12), fill = if today then "accent" else nil,
                look.text{ text = tostring(day), size = 12, weight = if today then "semibold" else nil,
                    color = if today then "accentForeground" elseif weekend[#week] then "secondaryForeground" else "foreground" } },
            ui.box{ w = 3, h = 3, radius = 1.5,
                fill = if not month.marked[day] then nil elseif today then "accent" else "secondaryForeground/0.72" } }
        if #week == 7 then
            rows[#rows + 1] = ui.row(week)
            week = { gap = 0 }
        end
    end
    if #week > 0 then
        rows[#rows + 1] = ui.row(week)
    end
    return ui.column(rows)
end

-- One event under its day's header: title, then its times and countdown.
-- Finished events recede.
local function agendaRow(event, width: number)
    -- Join, compact, only when the meeting is close (as on the card above).
    local join = if event.join and event.soon then event.join else nil
    local textRoom = width - 22 - (if join then 32 else 0)
    local whenRoom = if event.countdown then math.max(40, textRoom - 68) else textRoom
    local row = { w = width, gap = 8, pad = 3, radius = look.radius(8), hover = look.hover, onClick = event.open,
        help = "Open in Calendar",
        opacity = if event.past then 0.55 else nil,
        ui.box{ w = 3, h = 26, radius = 1.5, fill = event.color },
        ui.column{ gap = 2, center = false,
            look.text{ text = event.title, size = 13, weight = "medium", maxWidth = textRoom },
            ui.row{ gap = 0,
                look.text{ text = event.when, size = 11, color = "secondaryForeground", maxWidth = whenRoom },
                if event.countdown then look.text{ text = " · " .. event.countdown, size = 11,
                    weight = "semibold", color = "accent" } else nil } } }
    if join then
        row[#row + 1] = ui.box{ grow = 1 }
        row[#row + 1] = meetings.joinButton(join, true)
    end
    return glass.bleed(look.pressable(row, glass.PRESS_ROW), width)
end


-- The next timed event within 12 hours, on an accent highlight card under
-- the month; the agenda below leaves it out.
local function upcomingCard(event, width: number)
    -- A meeting under way reads "Now · 18 min left", not "Next meeting · Now".
    local lead = if event.left then "Now · " .. event.left else "Now"
    if not event.running then
        lead = "Next meeting"
        if event.countdown then
            lead ..= " · " .. event.countdown
        end
    end
    local detail = event.when
    local via = event.join and meetings.service(event.join)
    if via then
        detail ..= " · " .. via
    elseif event.location and event.location ~= "" then
        detail ..= " · " .. event.location
    end
    -- Join only when the meeting is close: until then the card names the service.
    local join = if event.join and event.soon then event.join else nil
    local inner = width - 20
    local room = if join then inner - 84 else inner
    local text = ui.column{ gap = 3, grow = 1, center = false,
        look.text{ text = lead, size = 11, weight = "semibold", color = "accent", maxWidth = room },
        ui.row{ gap = 6,
            ui.box{ w = 3, h = 14, radius = 1.5, fill = event.color },
            look.text{ text = event.title, size = 13, weight = "semibold", maxWidth = room - 9 } },
        look.text{ text = detail, size = 11, color = "secondaryForeground", maxWidth = room } }
    return ui.column(look.pressable(glass.raised({ w = width, pad = 10, radius = 14, fill = "accent/0.14",
        center = false, onClick = event.open, help = "Open in Calendar",
        ui.row{ w = inner, gap = 8, text,
            if join then meetings.joinButton(join) else nil },
        -- How far a running meeting has got.
        if event.elapsed then ui.box{ w = 1, h = 6 } else nil,
        if event.elapsed then ui.progress{ value = event.elapsed, w = inner, h = 3, radius = 1.5,
            fill = "accent/0.18", color = "accent" } else nil }), glass.PRESS_ROW))
end

function calendar.content(ctx, width: number?, m)
    width = width or look.width
    m = m or calendar.model(ctx)
    if not m then
        return actions.notice("Loading…", width)
    end
    local function divider()
        return look.divider(ctx, width)
    end
    local rows = { w = width, gap = 8, center = false }
    if m.month then
        local onToday = type(m.month.today) == "number" and m.month.today >= 1 and m.month.today <= m.month.days
        rows[#rows + 1] = ui.column{ w = width, gap = 8, center = false, onScroll = m.scroll,
            ui.row{ w = width, gap = 8,
                look.text{ text = m.month.title, size = 13, weight = "bold", grow = 1, maxWidth = width - 112 },
                -- macOS 27 toolbar button group: 24 pt capsule holding 20 pt buttons (2 pt inset).
                ui.row{ h = 24, pad = 2, gap = 0, radius = 12, fill = "foreground/0.08",
                    look.button("chevron.left", m.previous, { w = 22, h = 20, radius = 10, size = 10,
                        help = "Previous Month" }),
                    look.button("smallcircle.filled.circle", m.today, { w = 22, h = 20, radius = 10, size = 10,
                        color = if onToday then "secondaryForeground" else "accent", help = "Today" }),
                    look.button("chevron.right", m.next, { w = 22, h = 20, radius = 10, size = 10,
                        help = "Next Month" }) },
                -- Opens the Calendar app, in place of an "Open Calendar…" footer row.
                look.button("calendar", m.open, look.smallButton{ w = 24, h = 24, radius = 12, size = 10,
                    help = "Open Calendar" }) },
            grid(m.month, width) }
    end
    if m.upcoming then
        rows[#rows + 1] = upcomingCard(m.upcoming, width)
    end
    if m.agenda then
        local agenda = { w = width, gap = 2, center = false }
        local shown = nil
        for _, event in m.agenda do
            -- The next meeting has its own card above.
            if event == m.upcoming then
                continue
            end
            if event.key ~= shown then
                if shown ~= nil then
                    agenda[#agenda + 1] = ui.box{ w = 1, h = 4 }
                end
                agenda[#agenda + 1] = ui.row{ w = width, h = 20,
                    look.sectionLabel(event.header or event.day, width) }
                shown = event.key
            end
            agenda[#agenda + 1] = agendaRow(event, width)
        end
        if #agenda == 0 and not m.upcoming then
            agenda[#agenda + 1] = look.text{ text = "No upcoming events", size = 13,
                color = "secondaryForeground", maxWidth = width }
        end
        -- The helper could not read the call links: say so, or a missing
        -- Join button would look like a meeting without a call.
        if m.linksProblem then
            agenda[#agenda + 1] = ui.row{ w = width, gap = 6,
                look.glyph{ name = "exclamationmark.triangle.fill", size = 11, color = "warning" },
                look.text{ text = m.linksProblem, size = 11, color = "secondaryForeground",
                    maxWidth = width - 20, lines = 2 } }
        end
        if #agenda > 0 then
            if m.month or m.upcoming then
                rows[#rows + 1] = divider()
            end
            rows[#rows + 1] = ui.column(agenda)
        end
    elseif m.action then
        if m.month then
            rows[#rows + 1] = divider()
        end
        rows[#rows + 1] = look.promptRow(m.action.text, m.action.command, width, m.action.symbol)
    end
    -- Reminders due today under the agenda (lib/mullion/reminders.luau).
    local todo = reminders.section(ctx, width)
    if todo then
        rows[#rows + 1] = divider()
        rows[#rows + 1] = todo
    end
    return ui.column(rows)
end

function calendar.popout(ctx)
    local m = calendar.model(ctx)
    return m and look.calendarPanel and look.calendarPanel(ctx, m)
        or look.panel(ctx, { w = look.panelOuter(look.width), calendar.content(ctx, nil, m) })
end

return table.freeze(calendar)
