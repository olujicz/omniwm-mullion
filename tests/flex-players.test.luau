-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- When the recipe flex/mullion-players reads the players: one read at a
-- time, slower while nothing plays, and again after a command. The script it
-- runs is tested in tests/flex-players.test.zsh. Run: just test, or
-- zsh tests/sources.zsh && luau tests/flex-players.test.luau

local host = require("./host")
local check = host.check
-- pcall, as in host.luau: the file is made by just test, so the type check
-- may run before it is there.
local _, sources = pcall(require, "./.sources")

local now = 1000
local reads: { (any) -> () } = {} -- the callbacks of the reads started
local launches: { (any) -> () } = {} -- those of the play and pause commands
local commands: { [string]: () -> () } = {}
local timers: { { at: number, every: number?, run: () -> () } } = {}
local published = 0

-- selene: allow(global_usage) -- the stubbed environment falls back to the real globals
local env = setmetatable({
    os = setmetatable({
        time = function()
            return now
        end,
    }, { __index = os }),
    omniwm = {
        launch = function(argv, callback)
            table.insert(if argv[4] == "mullion-players" then reads else launches, callback)
        end,
        command = function(name, callback)
            commands[name] = callback
        end,
        timer = function(interval, callback)
            table.insert(timers, {
                at = now + (interval.afterSeconds or interval.everySeconds),
                every = interval.everySeconds,
                run = callback,
            })
        end,
        dispatch = function()
            published += 1
        end,
    },
}, { __index = _G })
local chunk = assert(loadstring(sources["flex/mullion-players/init"], "@mullion-players"))
setfenv(chunk, env)
chunk()

-- Lets `seconds` pass, running the timers that come due.
local function pass(seconds: number)
    for _ = 1, seconds do
        now += 1
        for index = #timers, 1, -1 do
            local timer = timers[index]
            if timer.at <= now then
                if timer.every then
                    timer.at += timer.every
                else
                    table.remove(timers, index)
                end
                timer.run()
            end
        end
    end
end

local function answer(index: number, playing: boolean)
    reads[index]({
        status = "exited",
        code = 0,
        stdout = string.format(
            '{"at":%d,"players":[{"id":"spotify","playing":%s,"title":"T","artist":"A"}]}\n',
            now,
            tostring(playing)
        ),
    })
end

pass(1)
check("first read", #reads, 1)

-- It hangs: nothing piles up behind it until OmniWM ends it.
pass(29)
check("a hung read is the only one", #reads, 1)
reads[1]({ status = "timed-out", stdout = "" })
pass(5)
check("reads again once it ended", #reads, 2)

-- Playing: every 5 seconds. Paused: every 15.
answer(2, true)
check("published", published, 1)
pass(5)
check("playing: 5 seconds later", #reads, 3)
answer(3, false)
pass(10)
check("paused: not within 10 seconds", #reads, 3)
pass(5)
check("paused: after 15 seconds", #reads, 4)

-- A command while a read runs: it is read again as soon as that one ends,
-- as its answer may be from before the command.
commands["mullion-player-spotify-play"]()
launches[1]({ status = "exited", code = 0, stdout = "" })
pass(2)
check("command: waits for the running read", #reads, 4)
answer(4, false)
check("command: then reads again", #reads, 5)

-- OmniWM never reports a read it refused: the next one starts anyway, and a
-- late answer to the old one does not count.
pass(40)
check("a lost read does not stop the polling", #reads, 6)
local before = published
answer(5, true)
check("a late answer is dropped", published, before)

-- Neither does setting the clock back an hour (the timers do not follow it).
answer(6, false)
now -= 3600
for _, timer in timers do
    timer.at -= 3600
end
pass(15)
check("clock set back: still read", #reads, 7)

host.done("flex-players (luau)")
