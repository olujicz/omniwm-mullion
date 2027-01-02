-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for audio.openSoundSettings and audio.openInputSettings in
-- styles/mullion/lib/audio.luau: OmniWM calls a click handler with the
-- click's context and event, so neither may read them as a tab name. And a
-- paused app's name in the mixer, which dims less than its icon. And the
-- prompt for the permission that app volumes need.
-- Run: zsh tests/sources.zsh && luau tests/sound-settings.test.luau

local test = require("./check")
local host = require("./host")
local audio = host.lib("audio")

local check = test.check

local SOUND = "x-apple.systempreferences:com.apple.Sound-Settings.extension?"
local ctx, event = { state = {} }, { button = "left", phase = "up" }

local function opened(): string?
    local last = host.calls[#host.calls]
    return if last and last[1] == "open" then last[2] else nil
end

local ok, err = pcall(audio.openSoundSettings, ctx, event)
check("Sound Settings… as a click handler", ok, true)
if not ok then
    print(err)
end
check("opens Output", opened(), SOUND .. "output")

ok, err = pcall(audio.openInputSettings, ctx, event)
check("Input settings as a click handler", ok, true)
check("opens Input", opened(), SOUND .. "input")

-- Over 0.7 the name reads at 4.5:1 on light and dark glass.
do
    local paused = host.ctx({
        volume = 50,
        audioApps = {
            access = "granted",
            apps = { { id = "com.example.player", name = "Player", playing = false, muted = false, volume = 40 } },
        },
    })
    local name = host.text(audio.content(paused, 300, audio.model(paused)), "Player")
    check("paused app: name reads", name.opacity > 0.7 and name.opacity < 1, true)
end

-- Until OmniWM has System Audio Recording, the panel offers to set it up
-- instead of sliders that cannot work.
for _, access in { "unknown", "denied", "granted" } do
    local asked = host.ctx({
        volume = 50,
        audioApps = {
            access = access,
            apps = { { id = "com.example.player", name = "Player", playing = true, muted = false, volume = 40 } },
        },
    })
    local drawn = audio.content(asked, 300, audio.model(asked))
    local prompt = host.text(drawn, "Set Up App Volume with System Audio Recording…")
    check(access .. ": asks for the permission", prompt ~= nil, access ~= "granted")
    check(access .. ": lists apps", host.text(drawn, "Player") ~= nil, access == "granted")
end

test.done("sound settings")
