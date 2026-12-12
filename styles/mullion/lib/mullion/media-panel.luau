-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
-- Copyright (C) 2026 olujicz
--
-- Modified by olujicz: 2026-12-08 to 2026-12-11. The track clock and the
-- lyrics list follow OmniWM's Default lib/media.luau; the rest is new.
--
-- Native macOS 27 Now Playing popover.

local glass = require("./glass")
local controls = require("./controls-ui")
local drag = require("./slider-drag")
local hold = require("./media-hold")

local media = {}
local ART = 104
local RIGHT_SLOT_H = 34
local LYRICS_BODY_H = 164
local TEXT_FADE = 0.20
local EQ_MOTION = table.freeze({ response = 0.16, bounce = 0 })
local EQ_MASK = "M0 0 H1 V1 H0 Z"
local EQ_BARS = table.freeze({
    table.freeze({ rest = 9.0, loop = table.freeze({ dy = table.freeze({ 8.5, 2.0, 0.78 }) }) }),
    table.freeze({ rest = 7.5, loop = table.freeze({ dy = table.freeze({ 9.0, 0.5, 0.58 }) }) }),
    table.freeze({ rest = 9.0, loop = table.freeze({ dy = table.freeze({ 8.0, 3.0, 0.92 }) }) }),
})
-- The spectrum's bands (of its 60, 50 Hz to 10 kHz) the three bars follow.
local EQ_BANDS = table.freeze({ 1, 27, 48 })
local LYRIC_APPEAR = table.freeze({ opacity = 0, animate = glass.GENTLE })
local LYRIC_EXIT = table.freeze({ opacity = 0, animate = TEXT_FADE })

-- A track time: MM:SS under an hour, else H:MM:SS.
function media.formatClock(seconds: number): string
    local total = math.max(0, math.floor(seconds))
    local hours, minutes, rest = total // 3600, total % 3600 // 60, total % 60
    if hours > 0 then
        return string.format("%d:%02d:%02d", hours, minutes, rest)
    end
    return string.format("%02d:%02d", minutes, rest)
end

-- "Artist — Album", or whichever of the two is known.
function media.subtitle(m): string
    local artist = if m.artist and m.artist ~= "" then m.artist else nil
    local album = if m.album and m.album ~= "" then m.album else nil
    if artist and album then
        return artist .. " — " .. album
    end
    return artist or album or ""
end

-- Opens the playing app. "media open" only activates the player process, which
-- shows nothing when the app has no open window (Spotifast, Spotify with its
-- window closed). Relaunching by bundle id sends a reopen event, so the app
-- brings its main window back. Returned as an onClick command string: the host
-- runs it at once. An omniwm.run from onPress is queued for the script and is
-- dropped (source_surface_unavailable) once the click has closed the popout it
-- came from. fallback runs without a bundle id ("media open"); Control
-- Center's Now Playing module opens the app the same way.
function media.openPlayer(bundle: string?, fallback: string): string
    return if bundle and bundle ~= "" then "notifications open " .. bundle else fallback
end

-- Album artwork, with the playing app's icon in its corner; opens the app.
-- Uses one stable ui.image slot so track switches perform a single native
-- contents crossfade directly from Cover A to Cover B (m.artwork is held
-- across the switch by media-hold).
local function cover(m)
    local artwork = m.artwork
    local artStack: { [any]: any } = {
        key = "panel-art-shadow",
        w = ART,
        h = ART,
        radius = 12,
        shadow = "#00000040",
        shadowRadius = 7,
        shadowOffset = { x = 0, y = 2 },
        ui.stack{ key = "panel-art-fallback", w = ART, h = ART, radius = 12, fill = "foreground/0.08",
            ui.icon{ app = m.bundle, w = 48, h = 48, placeholder = "music.note" } },
    }
    if artwork then
        artStack[#artStack + 1] = ui.image{ key = "panel-art", image = artwork, w = ART, h = ART, radius = 12,
            animate = hold.ART_FADE, appear = hold.ART_PRESENCE, exit = hold.ART_PRESENCE,
            pulse = hold.breath("panel-art-breath:", artwork, 0.03) }
    end
    local inner: { [any]: any } = { w = ART, h = ART, ui.stack(artStack) }
    if artwork and m.bundle and m.bundle ~= "" then
        -- Concentric with the 12 pt cover radius: inset 4 pt -> radius 8 pt.
        inner[#inner + 1] = ui.stack{ key = "panel-app-badge",
            align = "bottomTrailing", dx = -4, dy = -4, w = 20, h = 20, radius = 8,
            fill = "background/0.88", shadow = glass.BADGE_SHADOW, shadowRadius = glass.BADGE_SHADOW_RADIUS,
            ui.icon{ app = m.bundle, w = 14, h = 14, placeholder = "music.note" } }
    end
    return ui.stack(glass.pressable({ w = ART, h = ART, radius = 12,
        onClick = media.openPlayer(m.bundle, m.open), help = "Open", ui.stack(inner) }, 0.96))
end

-- Mini 3-bar equalizer button in the title row: reacts to live system audio
-- spectrum when audio capture permission is already granted, otherwise runs a
-- lightweight GPU loop while playing and settles flat when paused.
local function equalizerButton(ctx, m)
    local liveBars: { number }? = nil
    if m.playing and ctx.select("audioApps", "access") == "granted" then
        -- Three scalar bands, not ctx.data.spectrum: the whole table would
        -- also redraw the popout on every tempo change.
        if ctx.select("spectrum", "access") == "granted" then
            local low = ctx.select("spectrum", "bars", EQ_BANDS[1])
            local mid = ctx.select("spectrum", "bars", EQ_BANDS[2])
            local high = ctx.select("spectrum", "bars", EQ_BANDS[3])
            if type(low) == "number" and type(mid) == "number" and type(high) == "number" then
                liveBars = { low, mid, high }
            end
        end
    end

    local color = if m.playing then "foreground/0.72" else "secondaryForeground/0.48"
    local barW, barH, gap = 2.5, 12, 1.5
    local eqW = barW * 3 + gap * 2
    local row: { [any]: any } = { key = "eq-bars", w = eqW, h = barH, gap = gap, center = false }
    for index, spec in EQ_BARS do
        local dy: number
        local loopSpec = nil
        if liveBars then
            local energy = math.clamp(liveBars[index], 0, 1)
            local litH = 3 + energy * (barH - 3)
            dy = barH - litH
        elseif m.playing then
            dy = 0
            loopSpec = spec.loop
        else
            dy = spec.rest
        end
        row[#row + 1] = ui.box{
            key = "eq-bar-" .. tostring(index),
            w = barW,
            h = barH,
            radius = barW / 2,
            fill = color,
            dy = dy,
            loop = loopSpec,
            animate = if liveBars then EQ_MOTION else glass.GENTLE,
            decorative = true,
        }
    end
    local eq = ui.stack{
        key = "eq-clip",
        w = eqW,
        h = barH,
        decorative = true,
        ui.path{ key = "eq-mask", d = EQ_MASK, viewBox = { 0, 0, 1, 1 }, w = eqW, h = barH, mask = true },
        ui.row(row),
    }
    return ui.stack(glass.pressable({
        key = "panel-eq-btn",
        w = 22,
        h = 22,
        radius = 11,
        hover = glass.HOVER,
        onClick = media.openPlayer(m.bundle, m.open),
        help = "Open",
        eq,
    }))
end

-- Title and artist, crossfading in place on track switches, with a live
-- equalizer button that opens the app. Fixed height keeps transport controls
-- pinned at the same vertical position even when a track has no subtitle.
local function titleRow(L, ctx, m, rightW: number)
    local textW = rightW - 28
    return ui.row{ w = rightW, h = RIGHT_SLOT_H, gap = 6,
        ui.column{ key = "panel-meta", gap = 1, grow = 1, center = false,
            L.text{ key = "panel-title", text = m.title, size = 14, weight = "semibold",
                maxWidth = textW, animate = TEXT_FADE },
            L.text{ key = "panel-subtitle", text = media.subtitle(m), size = 12,
                color = "secondaryForeground", maxWidth = textW, animate = TEXT_FADE } },
        equalizerButton(ctx, m) }
end

-- Previous, play or pause, and next, between shuffle and repeat when the
-- player has them. Fixed height and symmetric side slots keep buttons pinned
-- in place across track switches.
local function transportRow(L, ctx, m, rightW: number)
    local transport = { w = rightW, h = RIGHT_SLOT_H, gap = 4, center = true }
    if m.shuffle ~= nil then
        transport[#transport + 1] = L.button("shuffle", m.shuffleCommand, {
            active = m.shuffle, w = 24, h = 24, size = 11,
            color = if m.shuffle then "accent" else "secondaryForeground/0.75",
            help = "Shuffle",
        })
    elseif m.repeatMode ~= nil then
        transport[#transport + 1] = ui.box{ w = 24, h = 1 }
    end
    local skipDir = ctx.state.skipDir
    local skipSeq = ctx.state.skipSeq
    transport[#transport + 1] = ui.box{ grow = 1 }
    transport[#transport + 1] = L.button("backward.fill", function(next)
        next.state.skipDir = -1
        next.state.skipSeq = (next.state.skipSeq or 0) + 1
        omniwm.run(m.previous)
    end, {
        key = "media-prev", w = 30, h = 30, size = 16, color = "foreground/0.88", help = "Previous",
        pulse = if skipDir == -1 and skipSeq
            then { key = "prev:" .. tostring(skipSeq), duration = 0.22, dx = { 0, -3.5, 0.5, 0 } } else nil,
    })
    transport[#transport + 1] = L.button(m.playSymbol, hold.toggle(m, m.toggle), {
        key = "media-play", w = 34, h = 34, radius = 17, size = 20, color = "foreground",
        glyphDx = if m.playSymbol == "play.fill" then 1 else nil,
        pulse = glass.bounce(if m.playing then "play" else "pause"),
        help = if m.playing then "Pause" else "Play",
    })
    transport[#transport + 1] = L.button("forward.fill", function(next)
        next.state.skipDir = 1
        next.state.skipSeq = (next.state.skipSeq or 0) + 1
        omniwm.run(m.next)
    end, {
        key = "media-next", w = 30, h = 30, size = 16, color = "foreground/0.88", help = "Next",
        pulse = if skipDir == 1 and skipSeq
            then { key = "next:" .. tostring(skipSeq), duration = 0.22, dx = { 0, 3.5, -0.5, 0 } } else nil,
    })
    transport[#transport + 1] = ui.box{ grow = 1 }
    if m.repeatMode ~= nil then
        transport[#transport + 1] = L.button(m.repeatSymbol, m.repeatCommand, {
            active = m.repeating, w = 24, h = 24, size = 11,
            color = if m.repeating then "accent" else "secondaryForeground/0.75",
            help = "Repeat",
        })
    elseif m.shuffle ~= nil then
        transport[#transport + 1] = ui.box{ w = 24, h = 1 }
    end
    return ui.row(transport)
end

-- The scrub bar, with the time played and the time left under it.
local function scrubRow(L, ctx, m, rightW: number)
    local duration = m.duration
    local dragging = drag.active(ctx.state, "mediaDrag")
    local fraction = drag.level(ctx.state, "mediaDrag", m.fraction or 0)
    local position = if dragging then fraction * duration else (m.position or fraction * duration)
    -- Seeks on release only: a seek per step would stutter the audio.
    local onSeek = drag.handler("mediaDrag", function(level: number)
        omniwm.run(string.format("media seek %.1f", level * duration))
    end)
    local timeColor = if dragging then "foreground" else "secondaryForeground"
    local timeWeight = if dragging then "semibold" else "regular"
    return ui.column{ key = "panel-scrub", w = rightW, h = RIGHT_SLOT_H, gap = 1, center = false,
        controls.scrubBar(ctx, { key = "media-scrub", w = rightW, h = 18, trackH = 4.5,
            value = fraction, dragging = dragging, onChange = onSeek }),
        ui.row{ w = rightW,
            L.text{ text = media.formatClock(position), size = 11, weight = timeWeight, style = "mono",
                color = timeColor, animate = glass.GENTLE },
            ui.box{ grow = 1 },
            L.text{ text = "-" .. media.formatClock(math.max(0, duration - position)), size = 11, weight = timeWeight,
                style = "mono", color = timeColor, animate = glass.GENTLE } } }
end

-- Synced lyrics, the current line highlighted; a line seeks to it.
-- The lyrics body keeps a fixed scrollable height whenever lyrics are enabled
-- so advancing lines, wrapping lines, loading states, and skipping between
-- songs with or without lyrics never resize the popover or shift the controls
-- above it.
local function lyricsSection(L, lyric, contentW: number, trackKey: string)
    local disabled = lyric.access == "off" or lyric.access == "blocked"
    if disabled then
        return ui.column{ key = "panel-lyrics", w = contentW, gap = 3, center = false,
            L.sectionLabel("Lyrics", contentW),
            L.text{ key = "lyrics-msg", text = lyric.message, size = 12, color = "secondaryForeground",
                maxWidth = contentW, lines = 2 } }
    end
    local body
    if lyric.visible then
        local list: { [any]: any } = { key = "panel-lyrics-body", w = contentW, h = LYRICS_BODY_H, gap = 3,
            center = false, scroll = true }
        for _, line in lyric.visible do
            list[#list + 1] = ui.row(glass.pressable({ key = trackKey .. ":" .. line.seek,
                w = contentW, pad = 5, radius = 10,
                hover = if line.current then "foreground/0.12" else glass.HOVER,
                pressFill = if line.current then "foreground/0.18" else glass.PRESS_FILL,
                fill = if line.current then "foreground/0.06" else nil,
                animate = glass.GENTLE,
                appear = LYRIC_APPEAR,
                exit = LYRIC_EXIT,
                onClick = line.seek,
                L.text{ text = line.text, size = 12, maxWidth = contentW - 10, lines = 2,
                    weight = if line.current then "semibold" else "regular",
                    color = if line.current then "foreground" else "secondaryForeground/0.75",
                    animate = glass.GENTLE } }, 0.98))
        end
        body = ui.column(list)
    else
        body = ui.stack{ key = "panel-lyrics-body", w = contentW, h = LYRICS_BODY_H,
            L.text{ key = "lyrics-msg", text = lyric.message or "Loading lyrics…",
                size = 12, color = "secondaryForeground" } }
    end
    return ui.column{ key = "panel-lyrics", w = contentW, gap = 3, center = false,
        L.sectionLabel("Lyrics", contentW),
        body }
end

-- Native macOS 27 Now Playing popover: single smoky Liquid Glass card with
-- large square album artwork on the left, title/subtitle + waveform indicator,
-- bare centered transport glyphs, and thumbless accent scrub bar with elapsed
-- and remaining (-MM:SS) timestamps on the right. Synced lyrics sit cleanly
-- below a hairline divider on the same glass surface.
function media.panel(L, ctx, fresh, width: number)
    local state = ctx.state
    local contentW = math.max(width, L.panelWidth("media"))
    -- Held the same way as the bar's Live Activity tile.
    local m = hold.media(ctx, "panelHold", fresh)
    if not m then
        state.panelHasLyrics = nil
        state.panelTrack = nil
        state.panelTrackAt = nil
        return L.panel(ctx, { w = glass.panelOuter(contentW), gap = 10,
            L.panelTitle("Media", contentW),
            glass.divider(ctx, contentW),
            L.text{ text = "Nothing is playing", size = 13, color = "secondaryForeground" } })
    end
    m.playSymbol = if m.playing then "pause.fill" else "play.fill"

    local trackKey = hold.trackKey(m)
    if state.panelTrack ~= nil and state.panelTrack ~= trackKey then
        drag.reset(state, "mediaDrag")
        state.panelTrackAt = os.clock()
    elseif state.panelTrack == nil then
        state.panelTrackAt = os.clock()
    end
    state.panelTrack = trackKey

    local gap = 14
    local rightW = contentW - ART - gap
    local rightCol = { w = rightW, h = ART, gap = 0, center = false,
        titleRow(L, ctx, m, rightW),
        ui.box{ w = 1, h = 2 },
        transportRow(L, ctx, m, rightW),
        if m.duration and m.duration > 0 then scrubRow(L, ctx, m, rightW)
            else ui.box{ w = rightW, h = RIGHT_SLOT_H } }

    local panelRows = { w = glass.panelOuter(contentW), gap = 10,
        ui.row{ w = contentW, gap = gap, cover(m), ui.column(rightCol) } }
    local lyric = m.lyrics
    if lyric and lyric.access ~= "off" and lyric.access ~= "blocked" then
        state.panelHasLyrics = true
    elseif lyric then
        state.panelHasLyrics = nil
    elseif state.panelHasLyrics and type(state.panelTrackAt) == "number" and os.clock() - state.panelTrackAt <= 2.5 then
        lyric = { status = "loading" }
    else
        state.panelHasLyrics = nil
    end
    if lyric then
        panelRows[#panelRows + 1] = glass.divider(ctx, contentW)
        panelRows[#panelRows + 1] = lyricsSection(L, lyric, contentW, trackKey)
    end
    return L.panel(ctx, panelRows)
end

return table.freeze(media)
