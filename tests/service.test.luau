-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for styles/mullion/lib/mullion/service.luau and the settings reads
-- in util.luau: a refused timer or save is logged once until it works again,
-- rearm keeps one timer per key, and util.setting reads one option and drops
-- a value that isn't a number.
-- Run: zsh tests/sources.zsh && luau tests/service.test.luau

local host = require("./host")
local check = host.check
local service = host.lib("mullion/service")
local util = host.lib("mullion/util")

local function logs(): number
    local n = 0
    for _, call in host.calls do
        if call[1] == "log" then
            n += 1
        end
    end
    return n
end

-- A refused timer: nil, logged once however often it is refused, and logged
-- again after the timers worked in between.
do
    host.reset()
    host.refuse.after = "too many jobs"
    check("refused timer: no handle", service.after(1, function() end), nil)
    service.after(1, function() end)
    check("refused timer: logged once", logs(), 1)
    host.refuse.after = nil
    check("timer works again", service.after(1, function() end) ~= nil, true)
    host.refuse.after = "too many jobs"
    service.after(1, function() end)
    check("refused again: logged again", logs(), 2)
end

-- rearm: a second call cancels the first timer, so only the newest runs,
-- and the state slot is empty once it ran.
do
    host.reset()
    local state: { [string]: any }, ran = {}, {}
    service.rearm(state, "t", 1, function()
        table.insert(ran, "first")
    end)
    service.rearm(state, "t", 1, function()
        table.insert(ran, "second")
    end)
    host.fire()
    check("rearm: only the newest ran", table.concat(ran, ","), "second")
    check("rearm: slot cleared", state.t, nil)
end

-- rearm while OmniWM refuses: nothing waits, nothing breaks.
do
    host.reset()
    host.refuse.after = "too many jobs"
    local state: { [string]: any } = {}
    service.rearm(state, "t", 1, function() end)
    check("refused rearm: slot empty", state.t, nil)
end

-- A refused save is reported and logged; a working one is saved.
do
    host.reset()
    check("save works", service.save("k", 1), true)
    check("save stored", host.store.k, 1)
    host.refuse.store = "disk full"
    check("refused save: false", service.save("k", 2), false)
    check("refused save: kept the old value", host.store.k, 1)
    check("refused save: logged", logs(), 1)
end

-- Ignoring a meeting goes through service.save: a refused save is logged
-- instead of passing unseen.
do
    host.reset()
    host.refuse.store = "disk full"
    local meetings = host.lib("mullion/meetings")
    meetings.ignore({ title = "Standup", start = host.now + 60, finish = host.now + 960 })
    check("ignore, refused: logged", logs(), 1)
end

-- So do the timers of Now Playing's holds and of Control Center's sheet.
do
    host.reset()
    service.after(1, function() end) -- timers work, so a refusal is news
    local hold = host.lib("mullion/media-hold")
    local ctx: any = { state = {} }
    hold.media(ctx, "live", { title = "The Pot", bundle = "com.apple.Music", playing = true })
    host.refuse.after = "too many jobs"
    hold.media(ctx, "live", nil)
    check("media hold, refused timer: logged", logs(), 1)
    host.refuse.after = nil
    service.after(1, function() end)

    host.reset()
    host.refuse.after = "too many jobs"
    host.lib("mullion/control-center").panel(host.ctx({}), { w = 308 }, 0, 0)
    check("control center, refused timer: logged", logs(), 1)
end

-- util.setting reads the one option through ctx.select, and falls back on
-- NaN and on a value of another type.
do
    host.reset()
    local ctx = host.ctx({ settings = { count = 3, nan = 0 / 0, flag = "yes" } })
    check("setting: number", util.setting(ctx, "count", 1), 3)
    check("setting: NaN falls back", util.setting(ctx, "nan", 5), 5)
    check("setting: wrong type falls back", util.setting(ctx, "flag", true), true)
    check("setting: unset falls back", util.setting(ctx, "missing", 2), 2)
    -- A context that only answers select, as a widget reading one option sees.
    local selectOnly = {
        data = {},
        select = function(_, key)
            return if key == "count" then 4 else nil
        end,
    }
    check("setting: reads through select", util.setting(selectOnly, "count", 1), 4)
end

host.done("service")
