-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Native macOS 27 Now Playing popover.

local glass = require("./glass")
local controls = require("./controls-ui")
local drag = require("./slider-drag")

local media = {}
local ART = 104
local PANEL_DROP_GRACE = 0.85
local PANEL_ART_GRACE = 1.2
local ART_FADE = 0.24
local TEXT_FADE = 0.20
local ART_PRESENCE = table.freeze({ opacity = 0, animate = ART_FADE })
local EQ_MOTION = table.freeze({ response = 0.16, bounce = 0 })
local EQ_MASK = "M0 0 H1 V1 H0 Z"
local EQ_BARS = table.freeze({
    table.freeze({ rest = 9.0, loop = table.freeze({ dy = table.freeze({ 8.5, 2.0, 0.78 }) }) }),
    table.freeze({ rest = 7.5, loop = table.freeze({ dy = table.freeze({ 9.0, 0.5, 0.58 }) }) }),
    table.freeze({ rest = 9.0, loop = table.freeze({ dy = table.freeze({ 8.0, 3.0, 0.92 }) }) }),
})
local LYRIC_APPEAR = table.freeze({ opacity = 0, animate = glass.GENTLE })
local LYRIC_EXIT = table.freeze({ opacity = 0, animate = TEXT_FADE })

local function cancelTimer(state, key: string)
    local handle = state[key]
    if handle then
        handle:cancel()
        state[key] = nil
    end
end

local function formatClock(seconds: number): string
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

-- Holds the previous cover briefly for the same player while new artwork
-- downloads, so track switches crossfade Cover A -> Cover B without flashing
-- the app icon in between.
local function stableArtwork(ctx, m): string?
    local state = ctx.state
    if m.artwork then
        cancelTimer(state, "panelArtTimer")
        state.panelArt = m.artwork
        state.panelArtBundle = m.bundle
        return m.artwork
    end
    if state.panelArt ~= nil and state.panelArtBundle == m.bundle then
        if not state.panelArtTimer then
            state.panelArtTimer = omniwm.after(PANEL_ART_GRACE, function()
                state.panelArtTimer = nil
                state.panelArt = nil
                state.panelArtBundle = nil
            end)
        end
        return state.panelArt
    end
    cancelTimer(state, "panelArtTimer")
    state.panelArt = nil
    state.panelArtBundle = nil
    return nil
end

-- Opens the playing app. "media open" only activates the player process, which
-- shows nothing when the app has no open window (Spotifast, Spotify with its
-- window closed). Relaunching by bundle id sends a reopen event, so the app
-- brings its main window back. Runs on press-up (fired just before the click,
-- and only when released inside), so onClick stays ui.popout: the click then
-- closes the popout this panel sits in.
local function openPlayer(m)
    local command = if m.bundle and m.bundle ~= "" then "notifications open " .. m.bundle else m.open
    return function(_ctx, event)
        if event.phase == "up" then
            omniwm.run(command)
        end
    end
end

-- Album artwork, with the playing app's icon in its corner; opens the app.
-- Uses one stable ui.image slot so track switches perform a single native
-- contents crossfade directly from Cover A to Cover B.
local function cover(ctx, m)
    local artwork = stableArtwork(ctx, m)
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
            animate = ART_FADE, appear = ART_PRESENCE, exit = ART_PRESENCE,
            pulse = { key = "panel-art-breath:" .. artwork, duration = 0.26, scale = { 0, -0.03, 0 } } }
    end
    local inner: { [any]: any } = { w = ART, h = ART, ui.stack(artStack) }
    if artwork and m.bundle and m.bundle ~= "" then
        inner[#inner + 1] = ui.stack(glass.presence({ key = "panel-app-badge",
            align = "bottomTrailing", dx = 0, dy = 0, w = 20, h = 20, radius = 6,
            fill = "background/0.85", shadow = "#00000040", shadowRadius = 2,
            ui.icon{ app = m.bundle, w = 15, h = 15, placeholder = "music.note" } }))
    end
    return ui.stack(glass.pressable({ w = ART, h = ART, radius = 12,
        onClick = ui.popout, onPress = openPlayer(m), help = omniwm.l10n("Open"), ui.stack(inner) }, 0.96))
end

-- Mini 3-bar equalizer button in the title row: reacts to live system audio
-- spectrum when audio capture permission is already granted, otherwise runs a
-- lightweight GPU loop while playing and settles flat when paused.
local function equalizerButton(ctx, m)
    local liveBars: { number }? = nil
    if m.playing and ctx.select("audioApps", "access") == "granted" then
        local spec = ctx.data.spectrum
        if spec and spec.access == "granted" and type(spec.bars) == "table" and #spec.bars >= 3 then
            local bars = spec.bars
            local count = #bars
            liveBars = {
                bars[1] or 0,
                bars[math.max(2, math.floor(count * 0.45))] or 0,
                bars[math.max(3, math.floor(count * 0.80))] or 0,
            }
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
        onClick = ui.popout, onPress = openPlayer(m),
        help = omniwm.l10n("Open"),
        eq,
    }))
end

-- Title and artist, crossfading in place on track switches, with a live
-- equalizer button that opens the app.
local function titleRow(L, ctx, m, rightW: number)
    local textW = rightW - 28
    return ui.row{ w = rightW, gap = 6,
        ui.column{ key = "panel-meta", gap = 1, grow = 1, center = false,
            L.text{ key = "panel-title", text = m.title, size = 14, weight = "semibold",
                maxWidth = textW, animate = TEXT_FADE },
            L.text{ key = "panel-subtitle", text = media.subtitle(m), size = 12,
                color = "secondaryForeground", maxWidth = textW, animate = TEXT_FADE } },
        equalizerButton(ctx, m) }
end

-- Previous, play or pause, and next, between shuffle and repeat when the
-- player has them.
local function transportRow(L, ctx, m, rightW: number)
    local transport = { w = rightW, gap = 4, center = true }
    if m.shuffle ~= nil then
        transport[#transport + 1] = L.button("shuffle", m.shuffleCommand, {
            active = m.shuffle, w = 24, h = 24, size = 11,
            color = if m.shuffle then "accent" else "secondaryForeground/0.75",
            help = omniwm.l10n("Shuffle"),
        })
    end
    local skipDir = ctx.state.skipDir
    local skipSeq = ctx.state.skipSeq
    transport[#transport + 1] = ui.box{ grow = 1 }
    transport[#transport + 1] = L.button("backward.fill", function(next)
        next.state.skipDir = -1
        next.state.skipSeq = (next.state.skipSeq or 0) + 1
        omniwm.run(m.previous)
    end, {
        key = "media-prev", w = 30, h = 30, size = 16, color = "foreground/0.88", help = omniwm.l10n("Previous"),
        pulse = if skipDir == -1 and skipSeq
            then { key = "prev:" .. tostring(skipSeq), duration = 0.22, dx = { 0, -3.5, 0.5, 0 } } else nil,
    })
    transport[#transport + 1] = L.button(m.playSymbol, function(next)
        if m.playing then
            next.state.mediaManualPause = true
        end
        omniwm.run(m.toggle)
    end, {
        key = "media-play", w = 36, h = 34, radius = 17, size = 20, color = "foreground",
        pulse = glass.bounce(if m.playing then "play" else "pause"),
        help = if m.playing then omniwm.l10n("Pause") else omniwm.l10n("Play"),
    })
    transport[#transport + 1] = L.button("forward.fill", function(next)
        next.state.skipDir = 1
        next.state.skipSeq = (next.state.skipSeq or 0) + 1
        omniwm.run(m.next)
    end, {
        key = "media-next", w = 30, h = 30, size = 16, color = "foreground/0.88", help = omniwm.l10n("Next"),
        pulse = if skipDir == 1 and skipSeq
            then { key = "next:" .. tostring(skipSeq), duration = 0.22, dx = { 0, 3.5, -0.5, 0 } } else nil,
    })
    transport[#transport + 1] = ui.box{ grow = 1 }
    if m.repeatMode ~= nil then
        transport[#transport + 1] = L.button(m.repeatSymbol, m.repeatCommand, {
            active = m.repeating, w = 24, h = 24, size = 11,
            color = if m.repeating then "accent" else "secondaryForeground/0.75",
            help = omniwm.l10n("Repeat"),
        })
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
    return ui.column{ key = "panel-scrub", w = rightW, gap = 2, center = false,
        controls.scrubBar(ctx, { key = "media-scrub", w = rightW, h = 14, trackH = 4.5,
            value = fraction, dragging = dragging, onChange = onSeek }),
        ui.row{ w = rightW,
            L.text{ text = formatClock(position), size = 11, color = "secondaryForeground" },
            ui.box{ grow = 1 },
            L.text{ text = "-" .. formatClock(math.max(0, duration - position)), size = 11,
                color = "secondaryForeground" } } }
end

-- Synced lyrics, the current line highlighted; a line seeks to it.
local function lyricsSection(L, lyric, contentW: number, trackKey: string)
    local rows = { key = "panel-lyrics", w = contentW, gap = 3, center = false,
        L.text{ text = omniwm.l10n("Lyrics"), size = 12, weight = "semibold", color = "secondaryForeground" } }
    if lyric.visible then
        for _, line in lyric.visible do
            rows[#rows + 1] = ui.row(glass.pressable({ key = trackKey .. ":" .. line.seek,
                w = contentW, pad = 5, radius = 10, hover = glass.HOVER,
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
    else
        rows[#rows + 1] = L.text{ key = "lyrics-msg", text = lyric.message, size = 12, color = "secondaryForeground" }
    end
    return ui.column(rows)
end

-- Native macOS 27 Now Playing popover: single smoky Liquid Glass card with
-- large square album artwork on the left, title/subtitle + waveform indicator,
-- bare centered transport glyphs, and thumbless accent scrub bar with elapsed
-- and remaining (-MM:SS) timestamps on the right. Synced lyrics sit cleanly
-- below a hairline divider on the same glass surface.
function media.panel(L, ctx, m, width: number)
    local state = ctx.state
    if not m then
        if state.panelLast then
            if not state.panelDropTimer then
                state.panelDropTimer = omniwm.after(PANEL_DROP_GRACE, function()
                    state.panelDropTimer = nil
                    cancelTimer(state, "panelArtTimer")
                    state.panelLast = nil
                    state.panelArt = nil
                    state.panelArtBundle = nil
                    state.panelTrack = nil
                end)
            end
            m = state.panelLast
        else
            return L.panel(ctx, { w = width + 28, gap = 10,
                L.text{ text = omniwm.l10n("Media"), size = 13, weight = "semibold" },
                glass.divider(ctx, width),
                L.text{ text = omniwm.l10n("Nothing is playing"), size = 13, color = "secondaryForeground" } })
        end
    else
        cancelTimer(state, "panelDropTimer")
        state.panelLast = m
    end

    local trackKey = m.title .. "\0" .. media.subtitle(m)
    if state.panelTrack ~= nil and state.panelTrack ~= trackKey then
        state.mediaDrag = nil
        state["mediaDrag:settled"] = nil
    end
    state.panelTrack = trackKey

    local contentW = math.max(width, 304)
    local gap = 14
    local rightW = contentW - ART - gap
    local rightCol = { w = rightW, h = ART, gap = 0, center = false,
        titleRow(L, ctx, m, rightW),
        ui.box{ grow = 1 },
        transportRow(L, ctx, m, rightW),
        ui.box{ grow = 1 } }
    if m.duration and m.duration > 0 then
        rightCol[#rightCol + 1] = scrubRow(L, ctx, m, rightW)
    end

    local panelRows = { w = contentW + 28, gap = 10, radius = 22,
        ui.row{ w = contentW, gap = gap, cover(ctx, m), ui.column(rightCol) } }
    if m.lyrics then
        panelRows[#panelRows + 1] = glass.divider(ctx, contentW)
        panelRows[#panelRows + 1] = lyricsSection(L, m.lyrics, contentW, trackKey)
    end
    return L.panel(ctx, panelRows)
end

return table.freeze(media)
