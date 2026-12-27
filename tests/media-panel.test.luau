-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for media.formatClock and media.subtitle in
-- styles/mullion/lib/mullion/media-panel.luau.
-- Run: luau tests/media-panel.test.luau

local test = require("./check")
local media = require("../styles/mullion/lib/mullion/media-panel")

local check = test.check

-- M:SS under an hour, H:MM:SS from an hour; fractions drop, negatives are 0.
check("zero", media.formatClock(0), "0:00")
check("fraction", media.formatClock(59.9), "0:59")
check("minutes", media.formatClock(605), "10:05")
check("just under an hour", media.formatClock(3599), "59:59")
check("an hour", media.formatClock(3600), "1:00:00")
check("hours", media.formatClock(2 * 3600 + 3 * 60 + 4), "2:03:04")
check("negative", media.formatClock(-5), "0:00")

-- "Artist — Album", or whichever of the two is known.
check("both", media.subtitle({ artist = "A", album = "B" }), "A — B")
check("artist only", media.subtitle({ artist = "A", album = "" }), "A")
check("album only", media.subtitle({ album = "B" }), "B")
check("neither", media.subtitle({ artist = "", album = "" }), "")

-- Tooltips of the transport's Shuffle and Repeat and of a lyric line: the
-- state, then what a click does, in at most 75 characters. The real rows,
-- rendered through the fake host.
do
    local host = require("./host")
    local panel = host.lib("mullion/media-panel")
    local function model(extra)
        local m = {
            title = "Song",
            artist = "Artist",
            album = "Album",
            bundle = "com.apple.Music",
            playing = true,
            artwork = "",
            shuffle = false,
            repeatMode = "off",
            repeating = false,
            repeatSymbol = "repeat",
            toggle = "media toggle",
            previous = "media previous",
            next = "media next",
            shuffleCommand = "media shuffle",
            repeatCommand = "media repeat",
        }
        for k, v in extra do
            m[k] = v
        end
        return m
    end
    local function rows(m)
        return panel.rows(host.ctx(), m, 300, { lyrics = true })
    end
    local function tip(m, key: string): string
        local node = host.find(rows(m), key)
        assert(node, "no " .. key)
        check(key .. " help short", #node.help <= 75, true)
        return node.help
    end
    check("shuffle on", tip(model({ shuffle = true }), "shuffle"), "Shuffle: On. Click to turn off")
    check("shuffle off", tip(model({ shuffle = false }), "shuffle"), "Shuffle: Off. Click to turn on")
    for mode, want in { all = "Repeat: All", one = "Repeat: One", off = "Repeat: Off" } do
        local help = tip(model({ repeatMode = mode, repeating = mode ~= "off" }), "repeat")
        check("repeat " .. mode, string.sub(help, 1, #want + 1), want .. ".")
        check("repeat " .. mode .. " action", string.find(help, "Click to", 1, true) ~= nil, true)
    end

    local lyrics = {
        access = "on",
        seek = function(t)
            return "media seek " .. t
        end,
        visible = { { text = "la la", current = true, seek = "media seek 12" } },
    }
    local body = host.find(rows(model({ lyrics = lyrics })), "panel-lyrics-body")
    check("lyric line help", body[1].help, "Click to play from this line")
    -- A sung line and a paused player's equalizer still read on dark glass.
    lyrics.visible = {
        { text = "sung", current = false, seek = "media seek 1" },
        { text = "now", current = true, seek = "media seek 12" },
    }
    local paused = rows(model({ lyrics = lyrics, playing = false }))
    check("lyrics: sung ink", host.text(paused, "sung").color, "foreground/0.76")
    check("equalizer: paused ink", host.find(paused, "eq-bar-1").fill, "secondaryForeground")
    -- Shuffle and Repeat, off: the system grey at full strength, 3:1 on light glass.
    for _, key in { "shuffle", "repeat" } do
        check(key .. ": off ink", host.find(paused, key).color, "secondaryForeground")
    end
    -- No lyrics found: a music player keeps the section, another app (a
    -- video in Viber) has none; found lyrics show for either.
    local none = { access = "ok", status = "none", message = "No lyrics found" }
    check("music app: no lyrics, section", host.find(rows(model({ lyrics = none })), "panel-lyrics") ~= nil, true)
    check(
        "video app: no lyrics, no section",
        host.find(rows(model({ bundle = "com.viber.osx", lyrics = none })), "panel-lyrics"),
        nil
    )
    check(
        "video app: loading, no section",
        host.find(
            rows(model({
                bundle = "com.viber.osx",
                lyrics = { access = "ok", status = "loading", message = "Loading lyrics…" },
            })),
            "panel-lyrics"
        ),
        nil
    )
    check(
        "browser: lyrics found, section",
        host.find(rows(model({ bundle = "com.apple.Safari", lyrics = lyrics })), "panel-lyrics") ~= nil,
        true
    )

    -- No system Now Playing: "Nothing is playing" shows only when no background
    -- player rows are listed.
    local function hasText(tree, want: string): boolean
        if type(tree) ~= "table" then
            return false
        end
        if tree.text == want then
            return true
        end
        for _, child in pairs(tree) do
            if hasText(child, want) then
                return true
            end
        end
        return false
    end
    local emptyRows = panel.rows(host.ctx(), nil, 300)
    check("idle without players: shows Nothing is playing", hasText(emptyRows, "Nothing is playing"), true)
    local behindCtx = host.ctx()
    behindCtx.state.playersBehind = {
        {
            id = "spotify",
            app = "Spotify",
            bundle = "com.spotify.client",
            title = "Numb",
            artist = "Linkin Park",
            playing = true,
        },
    }
    local behindRows = panel.rows(behindCtx, nil, 300)
    check("idle with playing app: omits Nothing is playing", hasText(behindRows, "Nothing is playing"), false)
    check("idle with playing app: shows player row", host.find(behindRows, "panel-player:spotify") ~= nil, true)
    -- A list row as in the other panels: the song, then its app under it.
    local player = host.find(behindRows, "panel-player:spotify")
    check("player row: the song first", player[2][1][1].text, "Numb — Linkin Park")
    check("player row: the app under it", player[2][2][1].text, "Spotify · Playing")
    -- The title has the size and weight of every panel's title.
    local title = host.find(rows(model({})), "panel-title")
    local panelTitle = host.lib("look").panelTitle("Sound", 100)[1]
    check("title size", title.size, panelTitle.size)
    check("title weight", title.weight, panelTitle.weight)
end

-- An instrumental break as the current line stays quiet: no card, no bold.
do
    local host = require("./host")
    local panel = host.lib("mullion/media-panel")
    local function model(extra)
        local m = {
            title = "Song",
            artist = "Artist",
            album = "Album",
            bundle = "com.apple.Music",
            playing = true,
            artwork = "",
            shuffle = false,
            repeatMode = "off",
            repeating = false,
            repeatSymbol = "repeat",
            toggle = "media toggle",
            previous = "media previous",
            next = "media next",
            shuffleCommand = "media shuffle",
            repeatCommand = "media repeat",
        }
        for key, value in extra do
            m[key] = value
        end
        return m
    end
    local function rows(m)
        return panel.rows(host.ctx(), m, 300, { lyrics = true })
    end
    local function lyricsWith(line)
        return {
            access = "on",
            seek = function(t)
                return "media seek " .. t
            end,
            visible = { line },
        }
    end
    local function row(line)
        local body = host.find(rows(model({ lyrics = lyricsWith(line) })), "panel-lyrics-body")
        return body and body[1]
    end
    -- The artwork hides a hover fill, so the cover lifts instead.
    local cover = host.find(rows(model({})), "panel-cover")
    check("cover: opens the player", cover and cover.onClick ~= nil, true)
    check("cover: lifts on hover", cover and (cover.hoverScale or 1) > 1, true)
    local words = row({ text = "la la", current = true, seek = "media seek 12" })
    local pause = row({ text = "…", pause = true, current = true, seek = "media seek 20" })
    check("current words: card", words and words.fill ~= nil, true)
    check("current break: no card", pause and pause.fill, nil)
    check("current break: not bold", pause and pause[1] and pause[1][1] and pause[1][1].weight, "regular")
    -- OmniWM's lyric lines (normal playback) mark a break only by its text.
    local bare = row({ text = "…", current = true, seek = "media seek 20" })
    check("current break, no flag: no card", bare and bare.fill, nil)
end

test.done("media-panel")
