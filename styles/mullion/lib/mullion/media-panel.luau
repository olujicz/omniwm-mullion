-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Native macOS 27 Now Playing popover.

local glass = require("./glass")
local controls = require("./controls-ui")
local drag = require("./slider-drag")

local function formatClock(seconds: number): string
    local total = math.max(0, math.floor(seconds))
    local hours, minutes, rest = total // 3600, total % 3600 // 60, total % 60
    if hours > 0 then
        return string.format("%d:%02d:%02d", hours, minutes, rest)
    end
    return string.format("%02d:%02d", minutes, rest)
end

-- Native macOS 27 Now Playing popover: single smoky Liquid Glass card with
-- large square album artwork on the left, title/subtitle + waveform indicator,
-- bare centered transport glyphs, and thumbless accent scrub bar with elapsed
-- and remaining (-MM:SS) timestamps on the right. Synced lyrics sit cleanly
-- below a hairline divider on the same glass surface.
local function mediaPanel(L, ctx, m, width: number)
    if not m then
        return L.panel(ctx, { w = width + 28, gap = 10,
            L.text{ text = omniwm.l10n("Media"), size = 13, weight = "semibold" },
            glass.divider(ctx, width),
            L.text{ text = omniwm.l10n("Nothing is playing"), size = 13, color = "secondaryForeground" } })
    end

    local contentW = math.max(width, 304)
    local artSize = 104
    local gap = 14
    local rightW = contentW - artSize - gap

    local art = if m.artwork
        then ui.image{ image = m.artwork, w = artSize, h = artSize, radius = 12,
            shadow = "#00000040", shadowRadius = 7, shadowOffset = { x = 0, y = 2 } }
        else ui.stack{ w = artSize, h = artSize, radius = 12, fill = "foreground/0.08",
            ui.icon{ app = m.bundle, w = 48, h = 48, placeholder = "music.note" } }
    local coverInner = if m.artwork and m.bundle and m.bundle ~= ""
        then ui.stack{ w = artSize, h = artSize, art,
            ui.stack{ align = "bottomTrailing", dx = 0, dy = 0, w = 20, h = 20, radius = 6,
                fill = "background/0.85", shadow = "#00000040", shadowRadius = 2,
                ui.icon{ app = m.bundle, w = 15, h = 15, placeholder = "music.note" } } }
        else art
    local cover = ui.stack(glass.pressable({ w = artSize, h = artSize, radius = 12,
        onClick = m.open, help = omniwm.l10n("Open"), coverInner }, 0.96))

    local subtitle = if m.artist and m.artist ~= "" and m.album and m.album ~= "" then (m.artist .. " — " .. m.album)
        elseif m.artist and m.artist ~= "" then m.artist
        else (m.album or "")

    local topRow = ui.row{ w = rightW, gap = 6,
        ui.column{ gap = 1, grow = 1, center = false,
            L.text{ text = m.title, size = 14, weight = "semibold", maxWidth = rightW - 28 },
            L.text{ text = subtitle, size = 12, color = "secondaryForeground", maxWidth = rightW - 28 } },
        L.button("waveform", m.open, {
            w = 22, h = 22, radius = 11, size = 13,
            color = if m.playing then "foreground/0.65" else "secondaryForeground/0.55",
            help = omniwm.l10n("Open"),
        }) }

    local transport = { w = rightW, gap = 4, center = true }
    if m.shuffle ~= nil then
        transport[#transport + 1] = L.button("shuffle", m.shuffleCommand, {
            active = m.shuffle, w = 24, h = 24, size = 11,
            color = if m.shuffle then "accent" else "secondaryForeground/0.75",
            help = omniwm.l10n("Shuffle"),
        })
    end
    transport[#transport + 1] = ui.box{ grow = 1 }
    transport[#transport + 1] = L.button("backward.fill", m.previous, {
        w = 30, h = 30, size = 16, color = "foreground/0.88", help = omniwm.l10n("Previous"),
    })
    transport[#transport + 1] = L.button(m.playSymbol, m.toggle, {
        w = 36, h = 34, radius = 17, size = 20, color = "foreground",
        pulse = glass.bounce(if m.playing then "play" else "pause"),
        help = if m.playing then omniwm.l10n("Pause") else omniwm.l10n("Play"),
    })
    transport[#transport + 1] = L.button("forward.fill", m.next, {
        w = 30, h = 30, size = 16, color = "foreground/0.88", help = omniwm.l10n("Next"),
    })
    transport[#transport + 1] = ui.box{ grow = 1 }
    if m.repeatMode ~= nil then
        transport[#transport + 1] = L.button(m.repeatSymbol, m.repeatCommand, {
            active = m.repeating, w = 24, h = 24, size = 11,
            color = if m.repeating then "accent" else "secondaryForeground/0.75",
            help = omniwm.l10n("Repeat"),
        })
    end

    local rightCol = { w = rightW, h = artSize, gap = 0, center = false,
        topRow,
        ui.box{ grow = 1 },
        ui.row(transport),
        ui.box{ grow = 1 } }

    if m.duration and m.duration > 0 then
        local duration = m.duration
        local dragging = drag.active(ctx.state, "mediaDrag")
        local fraction = drag.level(ctx.state, "mediaDrag", m.fraction or 0)
        local position = if dragging then fraction * duration else (m.position or fraction * duration)
        local elapsedText = formatClock(position)
        local remainingText = "-" .. formatClock(math.max(0, duration - position))
        -- Seeks on release only: a seek per step would stutter the audio.
        local onSeek = drag.handler("mediaDrag", function(level: number)
            omniwm.run(string.format("media seek %.1f", level * duration))
        end)
        rightCol[#rightCol + 1] = ui.column{ w = rightW, gap = 2, center = false,
            controls.scrubBar(ctx, { key = "media-scrub", w = rightW, h = 14, trackH = 4.5,
                value = fraction, dragging = dragging, onChange = onSeek }),
            ui.row{ w = rightW,
                L.text{ text = elapsedText, size = 11, color = "secondaryForeground" },
                ui.box{ grow = 1 },
                L.text{ text = remainingText, size = 11, color = "secondaryForeground" } } }
    end

    local panelRows = { w = contentW + 28, gap = 10, radius = 22,
        ui.row{ w = contentW, gap = gap, cover, ui.column(rightCol) } }

    local lyric = m.lyrics
    if lyric then
        panelRows[#panelRows + 1] = glass.divider(ctx, contentW)
        local rows = { w = contentW, gap = 3, center = false,
            L.text{ text = omniwm.l10n("Lyrics"), size = 12, weight = "semibold", color = "secondaryForeground" } }
        if lyric.visible then
            for _, line in lyric.visible do
                rows[#rows + 1] = ui.row(glass.pressable({ w = contentW, pad = 5, radius = 10, hover = glass.HOVER,
                    fill = if line.current then "foreground/0.06" else nil,
                    onClick = line.seek,
                    L.text{ text = line.text, size = 12, maxWidth = contentW - 10, lines = 2,
                        weight = if line.current then "semibold" else "regular",
                        color = if line.current then "foreground" else "secondaryForeground/0.75" } }, 0.98))
            end
        else
            rows[#rows + 1] = L.text{ text = lyric.message, size = 12, color = "secondaryForeground" }
        end
        panelRows[#panelRows + 1] = ui.column(rows)
    end
    return L.panel(ctx, panelRows)
end

return mediaPanel
