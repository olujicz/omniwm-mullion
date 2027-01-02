--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Steadies Now Playing across macOS MediaRemote hiccups during song switches,
-- for the Live Activity tile (widgets/mullion-live) and the Now Playing panel
-- (media-panel.luau) alike:
-- * drop: holds the last media across a brief empty-title gap, so the tile
--   does not slide off and back in between tracks;
-- * art: holds the previous cover for the same app while new artwork
--   downloads, so the cover crossfades A -> B without flashing the app icon;
-- * pause: holds playing=true briefly when the player flips to paused (often
--   right before it updates the title on a switch), so the artwork's
--   dimming and the progress ring do not flicker. A pause by hand (hold.pauseByHand) shows
--   at once.
--
-- Each hold is a deadline on os.clock(), compared while rendering. A paused
-- player sends nothing more, and the seconds feed does not redraw an island
-- root, so one timer per view wakes it when the earliest deadline passes;
-- the deadlines, not the timer, decide what shows, so a timer the host
-- refuses or delivers late only delays the change.

local service = require("./service")
local vars = require("./vars")

local hold = {}

local DROP_GRACE = 0.85
local ART_GRACE = 1.2
local PAUSE_GRACE = 0.75
local PAUSE_DEBOUNCE = 0.25
local SWITCH_WINDOW = 0.9
-- How long a pause by hand waits for the player to report it.
local MANUAL_WINDOW = 2

-- The cover's crossfade, and its fade in and out.
hold.ART_FADE = 0.24
hold.ART_PRESENCE = table.freeze({ opacity = 0, animate = hold.ART_FADE })

-- A track's identity: its title and artist, or its album when the player
-- names no artist.
function hold.trackKey(m: any): string
    local by = if m.artist and m.artist ~= "" then m.artist else (m.album or "")
    return m.title .. "\0" .. by
end

-- A cover's brief inward breath when it changes, `depth` of its size; keyed
-- by `prefix` and the artwork so each new cover plays it once.
function hold.breath(prefix: string, artwork: string, depth: number): Pulse
    return { key = prefix .. artwork, duration = 0.26, scale = { 0, -depth, 0 } }
end

-- Marks a pause made by hand (a click on play/pause), shown at once instead
-- of held. The player still reports playing for a moment after the click;
-- cleared once it plays again, or keeps playing for MANUAL_WINDOW seconds.
function hold.pauseByHand(state: { [string]: any })
    state.mediaManualPause = os.clock()
end

-- A click handler that plays or pauses: runs `command` (the player's
-- toggle), marking a pause by hand when m, the media drawn, is playing.
function hold.toggle(m: any, command: string): (any) -> ()
    return function(next: any)
        if m.playing then
            hold.pauseByHand(next.state)
        end
        omniwm.run(command)
    end
end

local function switching(h: any, now: number): boolean
    return h.switchUntil ~= nil and now < h.switchUntil
end

-- A new track opens a short switch window, which lengthens the pause hold.
-- Media coming back after a drop with the same track was no switch at all.
local function trackHold(h: any, key: string, now: number)
    if h.track ~= nil and h.track ~= key then
        h.switchUntil = now + SWITCH_WINDOW
    end
    h.track = key
end

local function artHold(h: any, artwork: string?, bundle: string?, now: number): string?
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

local function pauseHold(state: { [string]: any }, h: any, playing: boolean, now: number): boolean
    if playing then
        local clicked = state.mediaManualPause
        if clicked and (h.playing == false or now - clicked > MANUAL_WINDOW) then
            state.mediaManualPause = nil
        end
        h.pauseUntil, h.pauseExpired = nil, nil
        return true
    end
    if h.playing and not state.mediaManualPause and not h.pauseExpired then
        h.pauseUntil = h.pauseUntil or now + (if switching(h, now) then PAUSE_GRACE else PAUSE_DEBOUNCE)
        if now < h.pauseUntil then
            return true
        end
        h.pauseExpired, h.switchUntil = true, nil
    end
    h.pauseUntil = nil
    return false
end

-- Redraws the view once the earliest pending deadline has passed. The
-- callback changes widget state, which rerenders the widget.
local function wake(state: { [string]: any }, name: string, h: any, now: number)
    local due = math.min(h.dropUntil or math.huge, h.artUntil or math.huge, h.pauseUntil or math.huge)
    if due == math.huge or (h.wakeAt ~= nil and h.wakeAt <= due) then
        return
    end
    if h.wakeTimer then
        h.wakeTimer:cancel()
    end
    h.wakeAt = due
    h.wakeTimer = service.after(math.max(0.01, due - now + 0.02), function()
        h.wakeTimer, h.wakeAt = nil, nil
        state[name .. "Woke"] = os.clock()
    end)
    if not h.wakeTimer then
        h.wakeAt = nil
    end
end

-- m: the fresh media (title, artist, album, bundle, artwork, playing), or nil
-- while the player reports none. Returns a copy to draw with the held
-- artwork and playing, the last one drawn while a drop is held, or nil.
-- name: where in ctx.state this view keeps its holds.
function hold.media(ctx: any, name: string, m: any): any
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
        if now >= h.dropUntil then
            if h.wakeTimer then
                h.wakeTimer:cancel()
            end
            state[name] = nil
            state.mediaManualPause = nil
            return nil
        end
        shown = h.last
    else
        return nil
    end
    h.playing = shown.playing
    wake(state, name, h, now)
    return shown
end

-- Music players behind Now Playing. macOS lists one app as Now Playing and
-- sends every media command to it, so once a video or call app (Viber, a
-- browser) takes that place, music in another app cannot be paused or
-- played through it. The Flex recipe flex/mullion-players reaches these by
-- name: it reads each running one (published as mullion.players) and runs
-- the commands mullion-player-<id>-play|pause. By bundle; only these keep a
-- Lyrics section in Now Playing when a song has none (media-panel.luau).
local PLAYERS: { [string]: string } = {
    ["rocks.spotifast.Spotifast"] = "spotifast",
    ["com.spotify.client"] = "spotify",
    ["com.apple.Music"] = "music",
}
hold.PLAYERS = table.freeze(PLAYERS)
local BUNDLES: { [string]: { bundle: string, app: string } } = {
    spotifast = { bundle = "rocks.spotifast.Spotifast", app = "Spotifast" },
    spotify = { bundle = "com.spotify.client", app = "Spotify" },
    music = { bundle = "com.apple.Music", app = "Music" },
}
-- How old mullion.players may be before the recipe counts as off: it
-- publishes a change at once, and the same reading every minute
-- (flex/mullion-players).
hold.PLAYERS_STALE = 150
-- How long a click shows as done before a reading confirms it, in seconds.
local PLAYER_PENDING = 4

local function songKey(entry: any): string
    return tostring(entry.title) .. "\0" .. tostring(entry.artist)
end

-- The players to offer besides Now Playing, from reading (the
-- mullion.players value, or nil): each { id, bundle, app, title, artist,
-- playing }. Not the player in Now Playing (bundle: its bundle, or nil); a
-- paused one only while no music player is in Now Playing, so a paused
-- Spotify does not crowd out the one playing. A click shows at once
-- (hold.setPlayer) until a later reading or PLAYER_PENDING.
-- state.playerStands: by song, the id of the player that stood for it last.
function hold.behind(state: { [string]: any }, reading: any, bundle: string?): { any }
    local list = {}
    if type(reading) ~= "table" or type(reading.players) ~= "table" then
        return list
    end
    local musicFront = bundle ~= nil and PLAYERS[bundle] ~= nil
    local pending = state.playerPending
    -- Spotify follows the Spotify Connect session another client plays, so
    -- both report the same song: the one in Now Playing stands for both,
    -- else the one that plays, else the one that stood for it last (so a
    -- player just paused stays the one Play starts), else the first listed.
    local last = state.playerStands or {}
    local function rank(entry: any): number
        return if BUNDLES[entry.id].bundle == bundle
            then 3
            elseif entry.playing == true then 2
            elseif last[songKey(entry)] == entry.id then 1
            else 0
    end
    local stands: { [string]: any } = {}
    for _, entry in reading.players do
        local song = songKey(entry)
        if BUNDLES[entry.id] and (not stands[song] or rank(entry) > rank(stands[song])) then
            stands[song] = entry
        end
    end
    local ids: { [string]: string } = {}
    for song, entry in stands do
        ids[song] = entry.id
    end
    state.playerStands = ids
    for _, entry in reading.players do
        local info = BUNDLES[entry.id]
        if info and info.bundle ~= bundle and stands[songKey(entry)] == entry then
            local playing = entry.playing == true
            local wish = pending and pending[entry.id]
            if wish then
                if os.clock() < wish.due and (tonumber(reading.at) or 0) <= wish.at then
                    playing = wish.playing
                else
                    pending[entry.id] = nil
                end
            end
            if playing or not musicFront then
                list[#list + 1] = {
                    id = entry.id,
                    bundle = info.bundle,
                    app = info.app,
                    title = entry.title,
                    artist = entry.artist,
                    playing = playing,
                }
            end
        end
    end
    return list
end

-- hold.behind from the current reading, for the Live Activity and Join.
function hold.playersBehind(ctx: any): { any }
    return hold.behind(ctx.state, vars.read(ctx, "mullion.players", hold.PLAYERS_STALE), ctx.select("media", "bundle"))
end

-- Pauses or plays player p (an entry of hold.behind) through the recipe.
-- OmniWM lets a widget run one recipe command per mouse click and raises
-- otherwise, so nothing is noted before it has run.
function hold.setPlayer(state: { [string]: any }, p: any, playing: boolean)
    omniwm.invokeFlexCommand("mullion-player-" .. p.id .. "-" .. (if playing then "play" else "pause"))
    state.playerPending = state.playerPending or {}
    state.playerPending[p.id] = { playing = playing, at = os.time(), due = os.clock() + PLAYER_PENDING }
    p.playing = playing
end

-- A click handler that pauses player p, or plays it again.
function hold.playerToggle(p: any): (any) -> ()
    return function(next: any)
        hold.setPlayer(next.state, p, not p.playing)
    end
end

-- Pauses the players in list that play (a meeting's Join), as far as OmniWM
-- allows (see hold.setPlayer): the first one on a click, none without.
function hold.pausePlayers(state: { [string]: any }, list: { any }?)
    for _, p in list or {} do
        if p.playing then
            if not pcall(hold.setPlayer, state, p, false) then
                return
            end
        end
    end
end

--
-- ---- Seeks ----
--
-- Remembers a seek made from Mullion until the player reports again.
--
-- Players such as Spotify and Spotifast move to the new position on
-- "media seek" but never report it to Now Playing: elapsed and sampledAt
-- stay as they were at the last play, pause or track change, so the scrub
-- bar, the times, the lyrics and the Live Activity ring would jump back.
-- A remembered seek stands in for the reported position while the player's
-- report is the one it was made over (same track, same elapsed and
-- sampledAt); any new report wins.
--
-- Each widget has its own state, so the panel that seeks tells the Live
-- Activity tile (widgets/mullion-live) with "shell trigger mullion-live seek <seconds>".

local seek = {}

-- Remembers a seek to `target` seconds over `data`, the media reported now
-- (ctx.data.media), in a widget's state.
function seek.remember(state: { [string]: any }, data: any, target: number)
    if type(data) ~= "table" or type(target) ~= "number" or target ~= target then
        return
    end
    state.mediaSeek = {
        track = songKey(data),
        target = math.max(0, target),
        at = os.clock(),
        elapsed = data.elapsed,
        sampledAt = data.sampledAt,
    }
end

-- The seek remembered over `data`, or nil (forgetting one the player has
-- since reported over).
local function current(state: { [string]: any }, data: any): any
    local s = state.mediaSeek
    if s == nil then
        return nil
    end
    if
        type(data) ~= "table"
        or s.track ~= songKey(data)
        or data.elapsed ~= s.elapsed
        or data.sampledAt ~= s.sampledAt
    then
        state.mediaSeek = nil
        return nil
    end
    return s
end

-- `data` with a remembered seek in place of its timing: elapsed is the seek
-- target plus the time played since, sampled at `now` (the clock its reader
-- extrapolates with, os.time()). Else `data` itself.
function seek.apply(state: { [string]: any }, data: any, now: number): any
    local s = current(state, data)
    if s == nil then
        return data
    end
    local elapsed = s.target
    if data.playing == true then
        local rate = if type(data.rate) == "number" and data.rate > 0 then data.rate else 1
        elapsed += math.max(0, os.clock() - s.at) * rate
    end
    if type(data.duration) == "number" and data.duration > 0 then
        elapsed = math.min(elapsed, data.duration)
    end
    local patched = table.clone(data)
    patched.elapsed = elapsed
    patched.sampledAt = now
    return patched
end

-- Seeks to `target` seconds: runs the seek, remembers it in this widget's
-- state, and tells the Live Activity tile.
function seek.run(state: { [string]: any }, data: any, target: number)
    omniwm.run(string.format("media seek %.1f", target))
    seek.remember(state, data, target)
    omniwm.run(string.format("shell trigger mullion-live seek %.1f", target))
end

hold.seek = table.freeze(seek)

return table.freeze(hold)
