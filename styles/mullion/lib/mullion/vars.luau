--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Shell values the Mullion providers publish as JSON objects (widgets/mullion-helper:
-- mullion.menubar, mullion.meetings, mullion.idevices, mullion.logitech,
-- mullion.hyper, mullion.scratchpadHints).

local agenda = require("./agenda")

local vars = {}

-- The last text decoded per key, and what it decoded to. Every menu bar tile
-- reads mullion.menubar on each render; the text only changes when the
-- helper publishes, so it is decoded once per change instead. Callers must
-- not change the tables they get.
local cache: { [string]: { text: string, value: any } } = {}

-- The value `key` decoded, or nil when it is unset or not a JSON object.
-- With `stale` given, a value whose `at` (Unix seconds) is more than
-- `stale` seconds old is nil too, and the second result is true: the
-- provider stopped or died without saying so. The age is measured with
-- os.time(), which OmniWM counts as reading ctx.data.seconds: a widget that
-- calls this with `stale` redraws on every timed update unless it declares
-- an interval, as every caller does (60 s, or 5 s for widgets/mullion-live; the
-- helper's and notifications' are set in shell.luau). The clock cannot, so
-- menubar.luau reads its tile's value without `stale`. An interval holds back
-- only timed redraws: a change to what a widget reads redraws it at once.
function vars.read(ctx, key: string, stale: number?): (any, boolean)
    -- Only this key: reading all of ctx.data.vars would redraw the caller
    -- whenever any provider publishes.
    local text = ctx.select("vars", key)
    if type(text) ~= "string" then
        return nil, false
    end
    local entry = cache[key]
    local value
    if entry and entry.text == text then
        value = entry.value
    else
        local ok, decoded = pcall(json.decode, text)
        value = if ok and type(decoded) == "table" then decoded else nil
        cache[key] = { text = text, value = value }
    end
    if value == nil then
        return nil, false
    end
    if stale and type(value.at) == "number" and os.time() - value.at > stale then
        return nil, true
    end
    return value, false
end

-- Demo mode, for screenshots: while the shell value mullion.demo is set (any
-- JSON object; tools/screenshots.sh sets it and unsets it after), panels show
-- made-up personal data in place of the real Wi-Fi network name, Mac name,
-- owners in device names, calendar events and reminders, through vars.demo.
-- Everything else on screen stays real.
--
--   omniwmctl shell set mullion.demo '{}'
--   omniwmctl shell unset mullion.demo

local demo = {}

local HOUR = 3600
local NETWORK = "Studio"
local HOST = "Studio Mac"

function demo.on(ctx: any): boolean
    return (vars.read(ctx, "mullion.demo")) ~= nil
end

-- ctx.data.wifi with a made-up network name.
function demo.wifi<T>(ctx: any, given: T): T
    local data = given :: any
    if data == nil or data.ssid == nil or not demo.on(ctx) then
        return data
    end
    local copy = table.clone(data)
    copy.ssid = NETWORK
    return copy :: any
end

-- A network name as shown (OmniWM's Wi-Fi model and tooltip take the real
-- SSID from ctx.data.wifi).
function demo.network(ctx: any, name: string): string
    return if demo.on(ctx) then NETWORK else name
end

function demo.hostName(ctx: any, name: string): string
    return if demo.on(ctx) then HOST else name
end

-- A device's name without its owner's: "Ana's iPhone" shows as "iPhone".
function demo.device(ctx: any, name: string): string
    if not demo.on(ctx) then
        return name
    end
    return string.match(name, "^[^']-'s (.+)$") or string.match(name, "^.-\u{2019}s (.+)$") or name
end

-- On the half hour, `steps` half hours from now.
local function halfHour(now: number, steps: number): number
    return now - now % (HOUR / 2) + steps * HOUR / 2
end

local function dayName(ctx: any, at: number, now: number): string
    local key = agenda.dayKey(at)
    if key == agenda.dayKey(now) then
        return "Today"
    elseif key == agenda.dayKey(agenda.tomorrowNoon(now)) then
        return "Tomorrow"
    end
    return ctx.format.date(at, "EEEE") or ""
end

-- ctx.data.calendar with made-up events around now, marked on the month.
function demo.calendar<T>(ctx: any, given: T): T
    local data = given :: any
    if data == nil or data.access ~= "full" or not demo.on(ctx) then
        return data
    end
    local now = os.time()
    local tomorrow = agenda.tomorrowNoon(now)
    local list: { { title: string, start: number, length: number, color: string, location: string? } } = {
        { title = "Standup", start = halfHour(now, -3), length = HOUR / 2, color = "#0A84FFFF" },
        {
            title = "Design review",
            start = halfHour(now, 2),
            length = HOUR,
            color = "#FF9F0AFF",
            location = "Studio 2",
        },
        { title = "Release planning", start = tomorrow - 2 * HOUR, length = HOUR, color = "#30D158FF" },
    }
    local events = {}
    local marked = {}
    for index, entry in list do
        local start = entry.start
        events[index] = {
            id = "demo-" .. index,
            title = entry.title,
            start = start,
            ["end"] = start + entry.length,
            allDay = false,
            color = entry.color,
            location = entry.location,
            day = dayName(ctx, start, now),
            time = ctx.format.date(start, "jmm"),
        }
        local t = os.date("*t", start) :: any
        if data.month and t.month == data.month.month and t.year == data.month.year then
            marked[#marked + 1] = t.day
        end
    end
    local copy = table.clone(data)
    copy.events = events
    if data.month then
        copy.month = table.clone(data.month)
        copy.month.marked = marked
    end
    return copy :: any
end

-- ctx.data.reminders with two made-up reminders due today.
function demo.reminders<T>(ctx: any, given: T): T
    local data = given :: any
    if data == nil or data.access ~= "full" or not demo.on(ctx) then
        return data
    end
    local now = os.time()
    local copy = table.clone(data)
    copy.error = nil
    copy.items = {
        {
            id = "demo-1",
            title = "Send the invoices",
            due = halfHour(now, -2),
            allDay = false,
            list = "Work",
            color = "#FF9F0AFF",
            priority = 0,
            canComplete = true,
        },
        {
            id = "demo-2",
            title = "Water the plants",
            due = halfHour(now, 4),
            allDay = false,
            list = "Home",
            color = "#30D158FF",
            priority = 0,
            canComplete = true,
        },
    }
    return copy :: any
end

vars.demo = table.freeze(demo)

return table.freeze(vars)
