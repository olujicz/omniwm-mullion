-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Steadies Now Playing across macOS MediaRemote hiccups during song switches,
-- for the Live Activity tile (widgets/live) and the Now Playing panel
-- (media-panel.luau) alike:
-- * drop: holds the last media across a brief empty-title gap, so the tile
--   does not slide off and back in between tracks;
-- * art: holds the previous cover for the same app while new artwork
--   downloads, so the cover crossfades A -> B without flashing the app icon;
-- * pause: holds playing=true briefly when the player flips to paused (often
--   right before it updates the title on a switch), so the play/pause badge
--   does not flicker or bounce twice. A pause by hand (hold.pauseByHand) shows
--   at once.
--
-- Each hold is a deadline on os.clock(), compared while rendering; nothing
-- here starts a timer, since render may not start services. While a hold is
-- pending the view subscribes to the seconds feed, so the host redraws it at
-- least once a second until the hold ends, even when the media stays quiet.

local hold = {}

local DROP_GRACE = 0.85
local ART_GRACE = 1.2
local PAUSE_GRACE = 0.75
local PAUSE_DEBOUNCE = 0.25
local SWITCH_WINDOW = 0.9

-- The cover's crossfade, and its fade in and out.
hold.ART_FADE = 0.24
hold.ART_PRESENCE = table.freeze({ opacity = 0, animate = hold.ART_FADE })

-- A track's identity: its title and artist, or its album when the player
-- names no artist.
function hold.trackKey(m): string
    local by = if m.artist and m.artist ~= "" then m.artist else (m.album or "")
    return m.title .. "\0" .. by
end

-- A cover's brief inward breath when it changes, `depth` of its size; keyed
-- by `prefix` and the artwork so each new cover plays it once.
function hold.breath(prefix: string, artwork: string, depth: number)
    return { key = prefix .. artwork, duration = 0.26, scale = { 0, -depth, 0 } }
end

-- Marks a pause made by hand (a click on play/pause), shown at once instead
-- of held. Cleared once the player plays again.
function hold.pauseByHand(state)
    state.mediaManualPause = true
end

local function switching(h, now: number): boolean
    return h.dropped == true or (h.switchUntil ~= nil and now < h.switchUntil)
end

-- A new track opens a short switch window, which lengthens the pause hold.
-- Media coming back after a drop with the same track was no switch at all.
local function trackHold(h, key: string, now: number)
    if h.track ~= nil and h.track ~= key then
        h.switchUntil = now + SWITCH_WINDOW
    end
    h.track = key
    h.dropped = nil
end

local function artHold(h, artwork: string?, bundle: string?, now: number): string?
    if artwork then
        h.art, h.artBundle, h.artUntil = artwork, bundle, nil
        return artwork
    end
    if h.art ~= nil and h.artBundle == bundle then
        h.artUntil = h.artUntil or now + ART_GRACE
        if now < h.artUntil then
            return h.art
        end
    end
    h.art, h.artBundle, h.artUntil = nil, nil, nil
    return nil
end

local function pauseHold(state, h, playing: boolean, now: number): boolean
    if playing then
        state.mediaManualPause = nil
        h.pauseUntil, h.pauseExpired = nil, nil
        return true
    end
    if h.playing and not state.mediaManualPause and not h.pauseExpired then
        h.pauseUntil = h.pauseUntil or now + (if switching(h, now) then PAUSE_GRACE else PAUSE_DEBOUNCE)
        if now < h.pauseUntil then
            return true
        end
        h.pauseExpired, h.switchUntil, h.dropped = true, nil, nil
    end
    h.pauseUntil = nil
    return false
end

-- m: the fresh media (title, artist, album, bundle, artwork, playing), or nil
-- while the player reports none. Returns a copy to draw with the held
-- artwork and playing, the last one drawn while a drop is held, or nil.
-- name: where in ctx.state this view keeps its holds.
function hold.media(ctx, name: string, m)
    local state = ctx.state
    local h = state[name]
    if not h then
        h = {}
        state[name] = h
    end
    local now = os.clock()
    local shown
    if m then
        h.dropUntil = nil
        trackHold(h, hold.trackKey(m), now)
        shown = table.clone(m)
        shown.artwork = artHold(h, m.artwork, m.bundle, now)
        shown.playing = pauseHold(state, h, m.playing == true, now)
        h.last = shown
    elseif h.last then
        h.dropUntil = h.dropUntil or now + DROP_GRACE
        h.dropped = true
        if now >= h.dropUntil then
            state[name] = nil
            state.mediaManualPause = nil
            return nil
        end
        shown = h.last
    else
        return nil
    end
    h.playing = shown.playing
    -- The seconds feed redraws its readers every second: read only while a
    -- hold is pending, so the hold ends within a second even when the media
    -- stays quiet, and the view goes back to redrawing on changes alone.
    if h.dropUntil or h.artUntil or h.pauseUntil then
        local _ = ctx.select("seconds")
    end
    return shown
end

return table.freeze(hold)
