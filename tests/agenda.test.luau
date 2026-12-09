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
    check("first soon", first and first.title, "Trip")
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
-- are built only for what is shown.
do
    local now = at(10, 8)
    local events = {}
    for hour = 9, 20 do
        events[#events + 1] = event("H" .. hour, at(10, hour), at(10, hour) + 1800)
    end
    for day = 12, 40 do
        events[#events + 1] = event("W" .. day, at(day, 9), at(day, 10))
    end
    built = 0
    local list = pick(events, now, 2)
    check("limit", titles(list), "H9,H10")
    check("built only shown and fallback", built, 2 + 3)
end

-- All-day events are not the upcoming card.
do
    local now = at(10, 8)
    local _, first = pick({ event("Holiday", at(10, 0), at(11, 0), true), event("Call", at(10, 9), at(10, 10)) }, now)
    check("all day skipped", first and first.title, "Call")
end

if failures > 0 then
    error(string.format("%d agenda test(s) failed", failures))
end
print("agenda: ok")
