--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Which of OmniWM's calendar events the agenda shows, in what order (see
-- lib/calendar.luau). Plain Luau with no requires, so tests/agenda.test.luau
-- can run it without OmniWM.

local agenda = {}

-- How many of today's finished events the agenda keeps, greyed.
local PAST = 3
-- Events from later in the week the agenda shows when today and tomorrow
-- have none left.
local FALLBACK = 3

-- A day's sort key in local time, the same for every time on that day. Not
-- ctx.format.date: it takes a template, so "yyyyMMdd" comes back in the
-- order the user's region writes dates ("16.12.2026"), which does not sort.
function agenda.dayKey(seconds: number): string
    return os.date("%Y%m%d", math.floor(seconds)) :: string
end

-- About tomorrow's noon (within the hour a clock change moves it), from
-- today's: a day of 23 or 25 hours cannot skip to the day after or stay on
-- today. Worked out from the local time of day, not with os.time, which
-- reads a date table as UTC in Luau and so missed noon by the UTC offset.
function agenda.tomorrowNoon(now: number): number
    local t = os.date("*t", math.floor(now)) :: any
    local sinceMidnight = t.hour * 3600 + t.min * 60 + t.sec
    return math.floor(now) - sinceMidnight + 12 * 3600 + 86400
end

-- The current meeting, one rule for everything that shows or joins one:
-- * Shown: agenda.isNext, with joinBefore = links.JOIN_BEFORE (30 min).
--   The agenda's card and the calendar widget's event (lib/calendar.luau)
--   pass soon = 12 h, the bar's live tile (widgets/mullion-live) its meetingMinutes
--   setting. A meeting that began over 30 minutes ago is no longer shown.
-- * Joined: the panel's Join buttons and the "join" shortcut
--   (widgets/mullion-live, links.current) work from 30 minutes before a meeting
--   until it ends, so a long call can still be joined late. Of several
--   calls, the shortcut joins the first that isNext shows, as the card and
--   the tile do; with none shown, the latest-starting one still on.
--
-- Whether an event can be the next meeting on the agenda's card and in the
-- bar: a timed event, not yet over, that starts within `soon` seconds and
-- began no more than `joinBefore` seconds ago (links.JOIN_BEFORE), so a
-- working day or a trip still on from yesterday does not read "Now" all day
-- and hide the call after it.
function agenda.isNext(
    event: { read allDay: boolean?, read start: number, read ["end"]: number },
    now: number,
    soon: number,
    joinBefore: number
): boolean
    return not event.allDay and event["end"] > now and event.start - now < soon and now - event.start <= joinBefore
end

export type Options = {
    now: number,
    -- Day keys (yyyyMMdd, so they sort as text) of today and tomorrow.
    today: string,
    tomorrow: string,
    -- Most unfinished events of today and tomorrow to show.
    limit: number,
    -- How long after its start a running event can still be the next
    -- meeting (links.JOIN_BEFORE): a call that began a few minutes ago
    -- keeps the card, a working day or a trip that began hours ago does not.
    joinBefore: number,
    -- The day key of a time.
    dayKey: (number) -> string,
    -- An event's entry: built only for the events shown, as the open panel
    -- redraws every second and of up to a hundred events in the week only
    -- a handful are shown. Must keep `key`.
    build: (event: any, key: string, over: boolean) -> any,
}

-- The agenda's entries, in order, then the first upcoming one that is a
-- timed event starting within `soon` seconds and not more than
-- `joinBefore` seconds ago (a call over midnight still counts), and its event (nil when none):
-- * events still on from an earlier day (they sort first, by start), so
--   each day's header shows once, not Today, Yesterday, then Today again;
-- * today's last few finished events;
-- * up to `limit` unfinished events of today and tomorrow, or, with none
--   left there, the next few of the week.
function agenda.pick(events, options: Options, soon: number)
    local now, today, tomorrow = options.now, options.today, options.tomorrow
    local past, later, beyond, upcoming = {}, {}, {}, 0
    local first, firstEvent
    for _, event in events do
        local key = options.dayKey(event.start)
        -- Finished events are collected from the whole list, not only
        -- before the first upcoming one: an event that started earlier and
        -- is still on (a working day, say) comes before them.
        if event["end"] <= now then
            if key == today then
                past[#past + 1] = event
                if #past > PAST then
                    table.remove(past, 1)
                end
            end
        elseif key > tomorrow then
            if #beyond < FALLBACK then
                beyond[#beyond + 1] = event
            end
        elseif upcoming < options.limit then
            upcoming += 1
            local entry = options.build(event, key, false)
            later[#later + 1] = entry
            if first == nil and agenda.isNext(event, now, soon, options.joinBefore) then
                first, firstEvent = entry, event
            end
        elseif first == nil and agenda.isNext(event, now, soon, options.joinBefore) then
            first, firstEvent = options.build(event, key, false), event
        end
    end
    -- The week's events stand in only with today and tomorrow empty.
    local shown = later
    if #later == 0 then
        for index, event in beyond do
            beyond[index] = options.build(event, options.dayKey(event.start), false)
        end
        shown = beyond
    end
    local list = {}
    local index = 1
    while shown[index] and shown[index].key < today do
        list[#list + 1] = shown[index]
        index += 1
    end
    for _, done in past do
        list[#list + 1] = options.build(done, today, true)
    end
    for rest = index, #shown do
        list[#list + 1] = shown[rest]
    end
    return list, first, firstEvent
end

return table.freeze(agenda)
