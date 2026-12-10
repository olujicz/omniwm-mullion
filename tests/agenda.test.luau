-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for styles/mullion/lib/mullion/agenda.luau. Run: luau tests/agenda.test.luau
--
-- Times are whole days and hours from a made-up day 10; day keys are
-- "d<day>" padded to sort as text, as yyyyMMdd keys do.
local agenda = require("../styles/mullion/lib/mullion/agenda")

local failures = 0
local function check(name: string, got, want)
    if got ~= want then
        failures += 1
        print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want)))
    end
end

local DAY, HOUR = 86400, 3600
local function at(day: number, hour: number): number
    return day * DAY + hour * HOUR
end
local function key(seconds: number): string
    return string.format("d%03d", seconds // DAY)
end
local function event(name: string, start: number, finish: number, allDay: boolean?)
    return { title = name, start = start, ["end"] = finish, allDay = allDay }
end

local built = 0
local function pick(events, now: number, limit: number?)
    return agenda.pick(events, {
        now = now, today = key(now), tomorrow = key(now + DAY), limit = limit or 6,
        joinBefore = 30 * 60,
        dayKey = key,
        build = function(e, k: string, over: boolean)
            built += 1
            return { title = e.title, key = k, past = over }
        end,
    }, 12 * HOUR)
end
local function titles(list): string
    local names = {}
    for _, entry in list do
        names[#names + 1] = entry.title
    end
    return table.concat(names, ",")
end

-- tomorrowNoon: about noon of the next local day, from any hour of every
-- day for a year and a half, clock changes included, in this time zone.
do
    local start = 1767225600 -- 1 January 2026, 00:00 UTC
    local wrong = 0
    for now = start, start + 550 * 86400, 3600 do
        local noon = agenda.tomorrowNoon(now)
        local today = os.date("%Y%m%d", now)
        local hour = (os.date("*t", noon) :: any).hour
        -- A day later than a time of today, yet no longer today: tomorrow.
        if os.date("%Y%m%d", noon) == today or os.date("%Y%m%d", noon - 86400) ~= today
            or hour < 11 or hour > 13 then
            wrong += 1
        end
    end
    check("tomorrow: always tomorrow's noon", wrong, 0)
end

-- Order: still on from yesterday, today's finished, then the rest.
do
    local now = at(10, 14)
    local list, first = pick({
        event("Trip", at(9, 9), at(11, 18)),
        event("Standup", at(10, 9), at(10, 10)),
        event("Review", at(10, 15), at(10, 16)),
        event("Tomorrow", at(11, 9), at(11, 10)),
    }, now)
    check("order", titles(list), "Trip,Standup,Review,Tomorrow")
    check("finished greyed", list[2].past, true)
    check("first: not a trip still on from yesterday", first and first.title, "Review")
end

-- A block that began hours ago and is still on (a working day) does not
-- take the next-meeting card from the call after it; a meeting that began
-- within the Join lead time still does.
do
    local now = at(10, 14)
    local _, first = pick({
        event("Workday", at(10, 9), at(10, 17)),
        event("Call", at(10, 15), at(10, 16)),
    }, now)
    check("running hours: skipped", first and first.title, "Call")
    _, first = pick({
        event("Sync", now - 10 * 60, now + 20 * 60),
        event("Call", at(10, 15), at(10, 16)),
    }, now)
    check("running minutes: kept", first and first.title, "Sync")
    _, first = pick({ event("Late", now - 40 * 60, now + 20 * 60) }, now)
    check("running past the lead time: none", first, nil)
end

-- Only the last few of today's finished events stay; older days' go.
do
    local now = at(10, 20)
    local events = { event("Old", at(9, 9), at(9, 10)) }
    for hour = 8, 12 do
        events[#events + 1] = event("E" .. hour, at(10, hour), at(10, hour) + 1800)
    end
    check("past kept", titles((pick(events, now))), "E10,E11,E12")
end

-- With today and tomorrow empty, the next few of the week stand in.
do
    local now = at(10, 8)
    local events = {}
    for day = 12, 16 do
        events[#events + 1] = event("D" .. day, at(day, 9), at(day, 10))
    end
    local list, first = pick(events, now)
    check("fallback", titles(list), "D12,D13,D14")
    check("fallback: none soon", first, nil)
end

-- The limit counts today's and tomorrow's unfinished events, and entries
-- are built only for what is shown: not for the week's events while today
-- and tomorrow have some, nor for finished ones past the last few.
do
    local now = at(10, 8)
    local events = {}
    for hour = 1, 6 do
        events[#events + 1] = event("P" .. hour, at(10, hour), at(10, hour) + 1800)
    end
    for hour = 9, 20 do
        events[#events + 1] = event("H" .. hour, at(10, hour), at(10, hour) + 1800)
    end
    for day = 12, 40 do
        events[#events + 1] = event("W" .. day, at(day, 9), at(day, 10))
    end
    built = 0
    local list = pick(events, now, 2)
    check("limit", titles(list), "P4,P5,P6,H9,H10")
    check("built only shown", built, 3 + 2)
    built = 0
    list = pick({ event("W12", at(12, 9), at(12, 10)), event("W13", at(13, 9), at(13, 10)) }, now)
    check("fallback built", built, 2)
end

-- All-day events are not the upcoming card.
do
    local now = at(10, 8)
    local _, first = pick({ event("Holiday", at(10, 0), at(11, 0), true), event("Call", at(10, 9), at(10, 10)) }, now)
    check("all day skipped", first and first.title, "Call")
end

-- A call over midnight, a few minutes in, still has the card.
do
    local now = at(11, 0) + 5 * 60
    local _, first = pick({ event("Late call", at(10, 23) + 50 * 60, at(11, 0) + 30 * 60) }, now)
    check("over midnight", first and first.title, "Late call")
end

-- isNext: the rule the agenda's card and the bar's next meeting share.
do
    local now = at(10, 8)
    local soon, join = 12 * HOUR, 10 * 60
    check("next soon", agenda.isNext(event("Call", at(10, 9), at(10, 10)), now, soon, join), true)
    check("next too far", agenda.isNext(event("Call", at(11, 9), at(11, 10)), now, soon, join), false)
    check("next all day", agenda.isNext(event("Holiday", at(10, 0), at(11, 0), true), now, soon, join), false)
    check("next over", agenda.isNext(event("Done", at(10, 6), at(10, 7)), now, soon, join), false)
    check("next just begun", agenda.isNext(event("Call", now - 5 * 60, now + HOUR), now, soon, join), true)
    check("next long running", agenda.isNext(event("Day", at(10, 6), at(10, 17)), now, soon, join), false)
end

if failures > 0 then
    error(string.format("%d agenda test(s) failed", failures))
end
print("agenda: ok")
