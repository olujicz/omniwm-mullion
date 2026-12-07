-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
-- Copyright (C) 2026 olujicz
--
-- OmniWM's Default lib/calendar.luau with local changes:
-- * the next timed event within 12 hours sits on an accent card at the top;
-- * the agenda is grouped under day headers ("Today (Mon, 7 Dec)"), each
--   event shows its start and end, and today's finished events stay greyed;
-- * an event's countdown ("In 15 min") follows its times under the title,
--   where a long title can't cut it off;
-- * the next meeting names its Google Meet, Zoom or Teams call (links read
--   by the Mullion helper, widgets/helper) and gets a Join button from 30
--   minutes before it starts.

local look = require("./look")
local actions = require("./actions")

local calendar = {}
local SOON = 12 * 3600
local AGENDA = 6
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

-- Join shows from JOIN_BEFORE seconds before a meeting until it ends.
local JOIN_BEFORE = 30 * 60

-- How many of today's finished events the agenda keeps, greyed.
local PAST = 3

-- A day's sort key, the same for every event that starts on it.
local function dayKey(ctx, seconds: number): string
    return ctx.format.date(seconds, "yyyyMMdd") or tostring(math.floor(seconds / 86400))
end

-- "14:30–14:45": the end in the same 12- or 24-hour style as OmniWM's start.
local function timeRange(ctx, event): string
    local pattern = if string.match(event.time, "^%d%d?[:.]%d%d$") then "HH:mm" else "h:mm a"
    local finish = ctx.format.date(event["end"], pattern)
    return if finish then event.time .. "–" .. finish else event.time
end

-- "Today (Mon, 7 Dec)" for today and tomorrow, else OmniWM's day name.
local function dayHeader(ctx, event, relative: boolean): string
    local date = ctx.format.date(event.start, "EEE, d MMM")
    return if relative and date then event.day .. " (" .. date .. ")" else event.day
end

-- Video-call links from the Mullion helper (widgets/helper), by meeting.
-- A reading older than 10 minutes counts as gone (helper stopped).
local LINKS_STALE = 600

local function trim(text: string): string
    return (string.gsub(text, "^%s*(.-)%s*$", "%1"))
end

local function meetingLinks(ctx)
    local text = (ctx.data.vars or {})["mullion.meetings"]
    if type(text) ~= "string" then
        return nil
    end
    local ok, value = pcall(json.decode, text)
    if not ok or type(value) ~= "table" or type(value.meetings) ~= "table" then
        return nil
    end
    if type(value.at) == "number" and ctx.data.seconds - value.at > LINKS_STALE then
        return nil
    end
    return value.meetings
end

-- The link for an event: same start, and the same title when two meetings
-- start together. Only https links, as the helper only reads those.
local function joinLink(links, event): string?
    if not links then
        return nil
    end
    local found, count = nil, 0
    for _, meeting in links do
        if meeting.start == event.start and type(meeting.url) == "string"
            and string.sub(meeting.url, 1, 8) == "https://" then
            count += 1
            found = found or meeting.url
            if trim(meeting.title or "") == trim(event.title) then
                return meeting.url
            end
        end
    end
    return if count == 1 then found else nil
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
        local links = meetingLinks(ctx)
        local today = dayKey(ctx, now)
        local tomorrow = dayKey(ctx, now + 86400)
        m.agenda = {}
        local past, upcoming = {}, 0
        for _, event in data.events do
            local key = dayKey(ctx, event.start)
            local over = event["end"] <= now
            -- Today's finished events stay, greyed (the last few); older ones go.
            if not over or key == today then
                local when = if event.allDay then omniwm.l10n("All day") else timeRange(ctx, event)
                local entry = { title = event.title, color = event.color, day = event.day,
                    allDay = event.allDay, when = when, past = over, location = event.location,
                    key = key, header = dayHeader(ctx, event, key == today or key == tomorrow),
                    countdown = if event.allDay or over then nil else countdown(now, event),
                    join = if event.allDay or over then nil else joinLink(links, event),
                    open = "calendar open " .. event.id }
                if over then
                    past[#past + 1] = entry
                    if #past > PAST then
                        table.remove(past, 1)
                    end
                else
                    if upcoming == 0 then
                        for _, done in past do
                            m.agenda[#m.agenda + 1] = done
                        end
                    end
                    upcoming += 1
                    m.agenda[#m.agenda + 1] = entry
                    if m.upcoming == nil and not event.allDay and event.start - now < SOON then
                        m.upcoming = entry
                        entry.soon = event.start - now <= JOIN_BEFORE
                    end
                    if upcoming >= limit then
                        break
                    end
                end
            end
        end
        if upcoming == 0 then
            for _, done in past do
                m.agenda[#m.agenda + 1] = done
            end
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
    local cell = (width - 24) / 7
    local rows = { gap = 2, center = false }
    local header = { gap = 0 }
    for _, symbol in month.weekdays do
        header[#header + 1] = ui.stack{ w = cell, h = 22,
            look.text{ text = symbol, size = 11, color = "secondaryForeground" } }
    end
    rows[#rows + 1] = ui.row(header)
    local week = { gap = 0 }
    for _ = 1, month.offset do
        week[#week + 1] = ui.box{ w = cell, h = 34 }
    end
    for day = 1, month.days do
        local today = day == month.today
        week[#week + 1] = ui.column{ w = cell, h = 34, gap = 2, center = true,
            ui.stack{ w = 26, h = 26, radius = look.radius(13), fill = if today then "accent" else nil,
                look.text{ text = tostring(day), size = 13, weight = if today then "semibold" else nil,
                    color = if today then "accentForeground" else "foreground" } },
            ui.box{ w = 4, h = 4, radius = 2, fill = if month.marked[day] then "secondaryForeground" else nil } }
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

-- The video service of a meeting link, for the card's details.
local function service(url: string): string?
    if string.find(url, "meet.google.com", 1, true) then
        return "Google Meet"
    elseif string.find(url, "zoom.us", 1, true) then
        return "Zoom"
    elseif string.find(url, "teams.microsoft.com", 1, true) then
        return "Microsoft Teams"
    end
    return nil
end

local JOIN_SPRING = table.freeze({ response = 0.3, bounce = 0.3 })

-- A capsule with a camera, like the Join buttons of macOS meeting apps,
-- that opens the call in the browser.
local function joinButton(url: string)
    return ui.row{ h = 28, gap = 5, radius = 14, fill = "accent", help = url,
        hoverScale = 1.04, hoverAnimate = JOIN_SPRING, pressScale = 0.94, pressAnimate = JOIN_SPRING,
        onClick = function()
            omniwm.open(url)
        end,
        ui.box{ w = 6, h = 1 },
        ui.symbol{ name = "video.fill", size = 11, color = "accentForeground" },
        look.text{ text = omniwm.l10n("Join"), size = 13, weight = "semibold", color = "accentForeground" },
        ui.box{ w = 7, h = 1 } }
end

-- One event under its day's header: title, then its times and countdown.
-- Finished events recede.
local function agendaRow(event, width: number)
    local row = { w = width - 24, gap = 8, pad = 4, radius = look.radius(6), hover = look.hover, onClick = event.open,
        opacity = if event.past then 0.45 else nil,
        ui.box{ w = 3, h = 34, radius = 1.5, fill = event.color },
        ui.column{ gap = 3, center = false,
            look.text{ text = event.title, size = 13, weight = "medium", maxWidth = width - 48 },
            ui.row{ gap = 0,
                look.text{ text = event.when, size = 11, color = "secondaryForeground", maxWidth = width - 48 },
                if event.countdown then look.text{ text = " · " .. event.countdown, size = 11,
                    weight = "semibold", color = "accent" } else nil } } }
    return ui.row(row)
end

local function dayTitle(text: string, width: number)
    return look.text{ text = text, size = 11, weight = "semibold", color = "secondaryForeground",
        maxWidth = width - 24 }
end

-- The next timed event within 12 hours, on an accent card at the top.
local function upcomingCard(event, width: number)
    local lead = omniwm.l10n("Next meeting")
    if event.countdown then
        lead ..= " · " .. event.countdown
    end
    local detail = event.when
    local via = event.join and service(event.join)
    if via then
        detail ..= " · " .. via
    elseif event.location and event.location ~= "" then
        detail ..= " · " .. event.location
    end
    -- Join only when the meeting is close: until then the card names the service.
    local join = if event.join and event.soon then event.join else nil
    local room = if join then width - 96 else width - 20
    local text = ui.column{ gap = 3, center = false,
        look.text{ text = lead, size = 11, weight = "semibold", color = "accent", maxWidth = room },
        ui.row{ gap = 6,
            ui.box{ w = 3, h = 16, radius = 1.5, fill = event.color },
            look.text{ text = event.title, size = 14, weight = "semibold", maxWidth = room - 12 } },
        look.text{ text = detail, size = 11, color = "secondaryForeground", maxWidth = room } }
    return look.group{ w = width, pad = 10, radius = 12, fill = "accent/0.14", hover = "accent/0.2",
        onClick = event.open,
        ui.row{ w = width - 20, gap = 8, text,
            if join then ui.box{ grow = 1, h = 1 } else nil,
            if join then joinButton(join) else nil } }
end

function calendar.content(ctx, width: number?, m)
    width = width or look.width
    m = m or calendar.model(ctx)
    if not m then
        return actions.notice(omniwm.l10n("Loading…"), width)
    end
    local rows = { w = width, gap = 12, center = false }
    if m.upcoming then
        rows[#rows + 1] = upcomingCard(m.upcoming, width)
    end
    if m.month then
        rows[#rows + 1] = ui.row{ w = width, gap = 4,
            look.text{ text = m.month.title, size = 14, weight = "semibold", grow = 1, maxWidth = width - 104 },
            look.button("chevron.left", m.previous),
            look.button("circle.fill", m.today),
            look.button("chevron.right", m.next) }
        rows[#rows + 1] = look.group{ w = width, onScroll = m.scroll, grid(m.month, width) }
    end
    if m.agenda then
        local agenda = { w = width }
        local shown = nil
        for _, event in m.agenda do
            if event.key ~= shown then
                -- A little room between one day and the next.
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
                color = "secondaryForeground", maxWidth = width - 24 }
        end
        rows[#rows + 1] = look.group(agenda)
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
