-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for styles/mullion/lib/mullion/media-hold.luau: what Now Playing
-- shows across a track switch. A brief empty-title gap keeps the last
-- media, the previous cover stays while the same app's new one loads, a
-- pause is held briefly (longer during a switch), and a pause by hand shows
-- at once. Only what hold.media returns is checked, not how it schedules
-- its wake timer.
-- Run: luau tests/media-hold.test.luau
--
-- The module's os.clock and omniwm globals are stood in for in its own
-- environment (the CLI's globals are read-only); the clock is moved by
-- hand, and the wake timer never fires.

local test = require("./check")
local hold = require("../styles/mullion/lib/mullion/media-hold")
local service = require("../styles/mullion/lib/mullion/service")

local now = 1000
local moduleEnv = getfenv(hold.media) :: any
moduleEnv.os = setmetatable({
    clock = function()
        return now
    end,
}, { __index = os })
local serviceEnv = getfenv(service.after) :: any
serviceEnv.omniwm = {
    after = function(_delay: number, _fn: () -> ())
        return { cancel = function() end }
    end,
}

local check = test.check

local function media(extra: { [string]: any }?)
    local data: { [string]: any } = {
        title = "The Pot",
        artist = "Tool",
        album = "10,000 Days",
        bundle = "com.apple.Music",
        artwork = "art-a",
        playing = true,
    }
    if extra then
        for key, value in extra do
            data[key] = value
        end
    end
    return data
end

local function noArt(extra: { [string]: any }?)
    local data = media(extra)
    data.artwork = nil
    return data
end

local function context()
    return { state = {} :: { [string]: any } }
end

-- Fresh media is drawn as a copy, the report left alone.
do
    now = 1000
    local ctx = context()
    local m = media()
    local shown = hold.media(ctx, "live", m)
    check("copy", shown ~= m, true)
    check("title", shown.title, "The Pot")
    check("artwork", shown.artwork, "art-a")
    check("playing", shown.playing, true)
    check("nothing before media", hold.media(context(), "live", nil), nil)
end

-- Empty-title gap: the last media stays until the gap outlasts its grace
-- (0.85 s from the first empty report).
do
    now = 1000
    local ctx = context()
    hold.media(ctx, "live", media())
    now = 1000.5
    local held = hold.media(ctx, "live", nil)
    check("gap held", held and held.title, "The Pot")
    now = 1001.34
    check("gap still held", (hold.media(ctx, "live", nil) or {}).title, "The Pot")
    now = 1001.36
    check("gap over", hold.media(ctx, "live", nil), nil)
    check("gap state cleared", ctx.state.live, nil)
    check("after the gap, nothing", hold.media(ctx, "live", nil), nil)
end

-- A gap that ends in time: the media comes back, the grace starts over.
do
    now = 1000
    local ctx = context()
    hold.media(ctx, "live", media())
    now = 1000.6
    hold.media(ctx, "live", nil)
    now = 1000.7
    check("back after gap", hold.media(ctx, "live", media()).title, "The Pot")
    now = 1001.2
    check("new gap held", (hold.media(ctx, "live", nil) or {}).title, "The Pot")
end

-- Artwork: the same app's previous cover stays while the new one loads.
do
    now = 1000
    local ctx = context()
    hold.media(ctx, "live", media())
    now = 1001
    local next = noArt({ title = "Sober" })
    check("cover held", hold.media(ctx, "live", next).artwork, "art-a")
    check("report left alone", next.artwork, nil)
    now = 1002.19
    check("cover still held", hold.media(ctx, "live", next).artwork, "art-a")
    now = 1002.21
    check("cover hold over", hold.media(ctx, "live", next).artwork, nil)
    now = 1002.3
    check("new cover", hold.media(ctx, "live", media({ title = "Sober", artwork = "art-b" })).artwork, "art-b")
end

-- Another app's cover is not held.
do
    now = 1000
    local ctx = context()
    hold.media(ctx, "live", media())
    now = 1000.1
    check("other app no cover", hold.media(ctx, "live", noArt({ bundle = "com.spotify.client" })).artwork, nil)
end

-- A pause without a switch is held only briefly.
do
    now = 1000
    local ctx = context()
    hold.media(ctx, "live", media())
    now = 1001
    check("pause held", hold.media(ctx, "live", media({ playing = false })).playing, true)
    now = 1001.2
    check("pause still held", hold.media(ctx, "live", media({ playing = false })).playing, true)
    now = 1001.3
    check("pause shown", hold.media(ctx, "live", media({ playing = false })).playing, false)
    now = 1005
    check("pause stays shown", hold.media(ctx, "live", media({ playing = false })).playing, false)
    now = 1006
    check("plays again", hold.media(ctx, "live", media()).playing, true)
    now = 1006.1
    check("next pause held again", hold.media(ctx, "live", media({ playing = false })).playing, true)
end

-- During a track switch the pause is held longer.
do
    now = 1000
    local ctx = context()
    hold.media(ctx, "live", media())
    now = 1001
    hold.media(ctx, "live", media({ title = "Sober", artwork = "art-b" }))
    now = 1001.1
    local paused = media({ title = "Sober", artwork = "art-b", playing = false })
    check("switch pause held", hold.media(ctx, "live", paused).playing, true)
    now = 1001.5
    check("switch pause still held", hold.media(ctx, "live", paused).playing, true)
    now = 1001.9
    check("switch pause shown", hold.media(ctx, "live", paused).playing, false)
end

-- The same track back after a gap is no switch: the short hold applies.
do
    now = 1000
    local ctx = context()
    hold.media(ctx, "live", media())
    now = 1000.2
    hold.media(ctx, "live", nil)
    now = 1000.3
    hold.media(ctx, "live", media())
    now = 1000.4
    hold.media(ctx, "live", media({ playing = false }))
    now = 1000.7
    check("same track short hold", hold.media(ctx, "live", media({ playing = false })).playing, false)
end

-- A pause by hand shows at once, and is forgotten once it plays again.
do
    now = 1000
    local ctx = context()
    hold.media(ctx, "live", media())
    hold.pauseByHand(ctx.state)
    now = 1000.1
    check("hand pause at once", hold.media(ctx, "live", media({ playing = false })).playing, false)
    now = 1001
    hold.media(ctx, "live", media())
    check("hand pause forgotten", ctx.state.mediaManualPause, nil)
    now = 1001.1
    check("later pause held", hold.media(ctx, "live", media({ playing = false })).playing, true)
end

-- The widget redraws between the click and the player's report: the pause by
-- hand still counts, but not for ever.
do
    now = 1000
    local ctx = context()
    hold.media(ctx, "live", media())
    hold.pauseByHand(ctx.state)
    now = 1000.1
    hold.media(ctx, "live", media())
    now = 1000.3
    check("hand pause: at once after a redraw", hold.media(ctx, "live", media({ playing = false })).playing, false)
    now = 1010
    ctx = context()
    hold.media(ctx, "live", media())
    hold.pauseByHand(ctx.state)
    now = 1013
    hold.media(ctx, "live", media())
    check("hand pause: given up", ctx.state.mediaManualPause, nil)
end

-- Views keep their holds apart.
do
    now = 1000
    local ctx = context()
    hold.media(ctx, "live", media())
    check("other view has nothing", hold.media(ctx, "panel", nil), nil)
    now = 1000.1
    check("own view held", (hold.media(ctx, "live", nil) or {}).title, "The Pot")
end

-- A track's identity: title and artist, or album without an artist.
check("track key artist", hold.trackKey(media()), "The Pot\0Tool")
check("track key album", hold.trackKey(media({ artist = "" })), "The Pot\00010,000 Days")

test.done("media-hold")
