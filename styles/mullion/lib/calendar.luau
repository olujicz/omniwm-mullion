-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
-- Copyright (C) 2026 olujicz
--
-- OmniWM's Default lib/calendar.luau with local changes:
-- * the next timed event within 12 hours sits on an accent card at the top;
-- * the agenda is grouped under day headers ("Today (Mon, 7 Dec)"), each
--   event shows its start and end, and today's finished events stay greyed;
-- * the agenda covers today and tomorrow, up to the "Upcoming events shown"
--   option; with nothing left in those two days it shows the next few
--   events of the week instead, so it is never empty while some are coming;
-- * an event's countdown ("In 15 min") follows its times under the title,
--   where a long title can't cut it off;
-- * the next meeting names its Google Meet, Zoom or Teams call (links read
--   by the Mullion helper, widgets/helper) and gets a Join button from 30
--   minutes before it starts.

local look = require("./look")
local actions = require("./actions")
local meetings = require("./mullion/meetings")

local calendar = {}
local SOON = 12 * 3600
local AGENDA = 6
-- Events from later in the week the agenda shows when today and tomorrow
-- have none left.
local FALLBACK = 3
local PRECISE_POINTS_PER_STEP = 12
local PREVIOUS = "calendar month previous"
local NEXT = "calendar month next"

local function countdown(now: number, event): string?
    local minutes = math.ceil((event.start - now) / 60)
    if minutes <= 0 then
        return omniwm.l10n("Now")
    end
    if minutes < 60 then
        return omniwm.l10n("In %lld min", minutes)
    end
    return nil
end

-- How many of today's finished events the agenda keeps, greyed.
local PAST = 3

-- A day's sort key, the same for every event that starts on it.
local function dayKey(ctx, seconds: number): string
    return ctx.format.date(seconds, "yyyyMMdd") or tostring(math.floor(seconds / 86400))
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
    return if relative and date then omniwm.l10n("%@ (%@)", event.day, date) else event.day
end

local function scroll(ctx, event)
    local delta = if event.precise then event.dy / PRECISE_POINTS_PER_STEP else event.dy
    local total = ctx.state.monthScroll or 0
    if total * delta < 0 then
        total = 0
    end
    total += delta
    local steps = if total >= 0 then math.floor(total) else math.ceil(total)
    ctx.state.monthScroll = total - steps
    for _ = 1, math.abs(steps) do
        omniwm.run(if steps > 0 then PREVIOUS else NEXT)
    end
end

function calendar.state(ctx)
    local data = ctx.data.calendar
    if not data then
        return nil
    end
    local state = {}
    if data.access ~= "full" then
        return state
    end
    local now = ctx.data.seconds
    for _, event in data.events do
        if not event.allDay and event["end"] > now then
            if event.start - now < SOON then
                state.event = { title = event.title, color = event.color,
                    countdown = countdown(now, event) or event.time }
            end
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
        local today = dayKey(ctx, now)
        -- Tomorrow from today's noon, so a day of 23 or 25 hours (a clock
        -- change) cannot skip to the day after or stay on today.
        local noon = os.date("*t", math.floor(now))
        noon.hour, noon.min, noon.sec = 12, 0, 0
        local tomorrow = dayKey(ctx, os.time(noon) + 86400)
        m.agenda = {}
        local past, later, beyond, upcoming = {}, {}, {}, 0
        -- Each event's bucket is decided before its entry is built: the open
        -- panel redraws every second, and of up to a hundred events in the
        -- week only a handful are shown.
        local function entryFor(event, key: string, over: boolean)
            local when = if event.allDay then omniwm.l10n("All day") else timeRange(ctx, event)
            return { title = event.title, color = event.color, day = event.day,
                allDay = event.allDay, when = when, past = over, location = event.location,
                key = key, header = dayHeader(ctx, event, key == today or key == tomorrow),
                countdown = if event.allDay or over then nil else countdown(now, event),
                join = if event.allDay or over then nil else meetings.link(links, event),
                open = "calendar open " .. event.id }
        end
        for _, event in data.events do
            local key = dayKey(ctx, event.start)
            local over = event["end"] <= now
            -- Today's finished events stay, greyed (the last few); older ones go.
            -- Finished events are collected from the whole list, not only
            -- before the first upcoming one: an event that started earlier
            -- and is still on (a working day, say) comes before them.
            if over then
                if key == today then
                    past[#past + 1] = entryFor(event, key, true)
                    if #past > PAST then
                        table.remove(past, 1)
                    end
                end
            elseif key > tomorrow then
                -- Day keys sort as text (yyyyMMdd); events come in order.
                if #beyond < FALLBACK then
                    beyond[#beyond + 1] = entryFor(event, key, false)
                end
            elseif upcoming < limit then
                upcoming += 1
                local entry = entryFor(event, key, false)
                later[#later + 1] = entry
                if m.upcoming == nil and not event.allDay and event.start - now < SOON then
                    m.upcoming = entry
                    entry.soon = event.start - now <= meetings.JOIN_BEFORE
                end
            end
        end
        for _, done in past do
            m.agenda[#m.agenda + 1] = done
        end
        for _, entry in if #later > 0 then later else beyond do
            m.agenda[#m.agenda + 1] = entry
        end
    elseif data.access == "notDetermined" then
        m.action = { symbol = "calendar.badge.plus", text = omniwm.l10n("Allow Calendar Access"),
            command = "calendar authorize" }
    else
        m.action = { symbol = "lock.fill", text = omniwm.l10n("Open Calendar Privacy Settings"),
            command = "calendar settings" }
    end
    return m
end

local function grid(month, width: number)
    local cell = width / 7
    local rows = { w = width, gap = 1, center = false }
    local header = { gap = 0 }
    for _, symbol in month.weekdays do
        header[#header + 1] = ui.stack{ w = cell, h = 20,
            look.text{ text = symbol, size = 11, weight = "semibold", color = "secondaryForeground" } }
    end
    rows[#rows + 1] = ui.row(header)
    local week = { gap = 0 }
    for _ = 1, month.offset do
        week[#week + 1] = ui.box{ w = cell, h = 28 }
    end
    for day = 1, month.days do
        local today = day == month.today
        week[#week + 1] = ui.column{ w = cell, h = 28, gap = 1, center = true,
            ui.stack{ w = 24, h = 24, radius = look.radius(12), fill = if today then "accent" else nil,
                look.text{ text = tostring(day), size = 12, weight = if today then "semibold" else nil,
                    color = if today then "accentForeground" else "foreground" } },
            ui.box{ w = 4, h = 4, radius = 2,
                fill = if not month.marked[day] then nil elseif today then "accent" else "secondaryForeground/0.65" } }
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
    local row = { w = width, gap = 8, pad = 4, radius = look.radius(10), hover = look.hover, onClick = event.open,
        opacity = if event.past then 0.45 else nil,
        ui.box{ w = 3, h = 32, radius = 1.5, fill = event.color },
        ui.column{ gap = 2, center = false,
            look.text{ text = event.title, size = 13, weight = "medium", maxWidth = width - 24 },
            ui.row{ gap = 0,
                look.text{ text = event.when, size = 11, color = "secondaryForeground", maxWidth = width - 24 },
                if event.countdown then look.text{ text = " · " .. event.countdown, size = 11,
                    weight = "semibold", color = "accent" } else nil } } }
    return ui.row(look.pressable(row, 0.98))
end

local function dayTitle(text: string, width: number)
    return look.text{ text = text, size = 12, weight = "semibold", color = "secondaryForeground",
        maxWidth = width }
end

-- The next timed event within 12 hours, on an accent highlight card at the top.
local function upcomingCard(event, width: number)
    local lead = omniwm.l10n("Next meeting")
    if event.countdown then
        lead ..= " · " .. event.countdown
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
    local room = if join then inner - 92 else inner
    local text = ui.column{ gap = 3, center = false,
        look.text{ text = lead, size = 11, weight = "semibold", color = "accent", maxWidth = room },
        ui.row{ gap = 6,
            ui.box{ w = 3, h = 16, radius = 1.5, fill = event.color },
            look.text{ text = event.title, size = 13, weight = "semibold", maxWidth = room - 9 } },
        look.text{ text = detail, size = 11, color = "secondaryForeground", maxWidth = room } }
    return ui.column(look.pressable({ w = width, pad = 10, radius = 14, fill = "accent/0.14", hover = "accent/0.20",
        center = false, onClick = event.open,
        ui.row{ w = inner, gap = 8, text,
            if join then ui.box{ grow = 1, h = 1 } else nil,
            if join then meetings.joinButton(join) else nil } }, 0.985))
end

function calendar.content(ctx, width: number?, m)
    width = width or look.width
    m = m or calendar.model(ctx)
    if not m then
        return actions.notice(omniwm.l10n("Loading…"), width)
    end
    local function divider()
        return look.divider(ctx, width)
    end
    local rows = { w = width, gap = 10, center = false }
    if m.upcoming then
        rows[#rows + 1] = upcomingCard(m.upcoming, width)
    end
    if m.month then
        rows[#rows + 1] = ui.column{ w = width, gap = 8, center = false, onScroll = m.scroll,
            ui.row{ w = width, gap = 4,
                look.text{ text = m.month.title, size = 13, weight = "semibold", grow = 1, maxWidth = width - 96 },
                look.button("chevron.left", m.previous, { w = 24, h = 24, size = 11, fill = "foreground/0.08",
                    help = omniwm.l10n("Previous") }),
                look.button("circle.fill", m.today, { w = 24, h = 24, size = 5, color = "secondaryForeground",
                    fill = "foreground/0.08", help = omniwm.l10n("Today") }),
                look.button("chevron.right", m.next, { w = 24, h = 24, size = 11, fill = "foreground/0.08",
                    help = omniwm.l10n("Next") }) },
            grid(m.month, width) }
    end
    if m.agenda then
        if m.month or m.upcoming then
            rows[#rows + 1] = divider()
        end
        local agenda = { w = width, gap = 4, center = false }
        local shown = nil
        for _, event in m.agenda do
            if event.key ~= shown then
                if shown ~= nil then
                    agenda[#agenda + 1] = ui.box{ w = 1, h = 4 }
                end
                agenda[#agenda + 1] = dayTitle(event.header or event.day, width)
                shown = event.key
            end
            agenda[#agenda + 1] = agendaRow(event, width)
        end
        if #agenda == 0 then
            agenda[#agenda + 1] = look.text{ text = omniwm.l10n("No upcoming events"), size = 13,
                color = "secondaryForeground", maxWidth = width }
        end
        -- The helper could not read the call links: say so, or a missing
        -- Join button would look like a meeting without a call.
        if m.linksProblem then
            agenda[#agenda + 1] = ui.row{ gap = 6,
                look.glyph{ name = "exclamationmark.triangle.fill", size = 11, color = "warning" },
                look.text{ text = m.linksProblem, size = 11, color = "secondaryForeground", maxWidth = width - 20 } }
        end
        rows[#rows + 1] = ui.column(agenda)
    elseif m.action then
        rows[#rows + 1] = actions.row(m.action.symbol, m.action.text, m.action.command, width, true)
    end
    rows[#rows + 1] = actions.row("arrow.up.forward.app", omniwm.l10n("Open Calendar"), m.open, width, true)
    return ui.column(rows)
end

function calendar.popout(ctx)
    local m = calendar.model(ctx)
    return m and look.calendarPanel and look.calendarPanel(ctx, m) or look.panel(ctx, { calendar.content(ctx, nil, m) })
end

return table.freeze(calendar)
