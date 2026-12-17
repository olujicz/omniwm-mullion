-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for hold.seek in styles/mullion/lib/mullion/media-hold.luau.
-- Run: luau tests/media-seek.test.luau

local seek = require("../styles/mullion/lib/mullion/media-hold").seek

local runs = {}
local env = setmetatable({
    omniwm = { run = function(command: string)
        runs[#runs + 1] = command
    end },
}, { __index = _G })
setfenv(seek.run, env)

local failures = 0
local function check(name: string, got, want)
    if got ~= want then
        failures += 1
        print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want)))
    end
end

local function media(extra: { [string]: any }?)
    local data = { title = "The Pot", artist = "Tool", playing = false, elapsed = 0.71, sampledAt = 1000,
        rate = 1, duration = 381 }
    if extra then
        for key, value in extra do
            data[key] = value
        end
    end
    return data
end

-- Nothing remembered: the report itself.
local state: { [string]: any } = {}
local reported = media()
check("no seek keeps the report", seek.apply(state, reported, 2000), reported)

-- A seek over a paused report stands in for its timing.
seek.remember(state, reported, 60)
local moved = seek.apply(state, reported, 2000)
check("paused seek elapsed", moved.elapsed, 60)
check("paused seek sampledAt", moved.sampledAt, 2000)
check("report left alone", reported.elapsed, 0.71)

-- Playing, the remembered position advances from the seek.
local playingState = {}
local playing = media({ playing = true })
seek.remember(playingState, playing, 60)
local advanced = seek.apply(playingState, playing, 2000)
check("playing seek starts at target", advanced.elapsed >= 60 and advanced.elapsed < 61, true)

-- Clamped to the track's length.
local endState = {}
seek.remember(endState, reported, 999)
check("clamped to duration", seek.apply(endState, reported, 2000).elapsed, 381)

-- A new report from the player wins, and the seek is forgotten.
local newer = media({ elapsed = 75, sampledAt = 1050 })
check("new report wins", seek.apply(state, newer, 2000), newer)
check("seek forgotten", state.mediaSeek, nil)

-- Another track forgets it too.
local trackState: { [string]: any } = {}
seek.remember(trackState, reported, 60)
local other = media({ title = "Sober" })
check("other track wins", seek.apply(trackState, other, 2000), other)
check("seek forgotten on track change", trackState.mediaSeek, nil)

-- seek.run seeks, remembers and tells the Live Activity tile.
local runState: { [string]: any } = {}
seek.run(runState, reported, 42.25)
check("run seeks", runs[1], "media seek 42.2")
check("run tells live", runs[2], "shell trigger live seek 42.2")
check("run remembers", runState.mediaSeek and runState.mediaSeek.target, 42.25)

-- Junk is ignored.
local junkState: { [string]: any } = {}
seek.remember(junkState, nil, 10)
seek.remember(junkState, reported, 0 / 0)
check("junk not remembered", junkState.mediaSeek, nil)

if failures > 0 then
    error(string.format("%d media-seek test(s) failed", failures))
end
print("media-seek: ok")
