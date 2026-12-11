--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- watchOS-style circular complications for Mullion's 36 pt vertical bar tiles
-- (HIG › Complications › Visual design, HIG › Gauges):
-- * closed: 360° ring for percentages of a whole (Mac battery, Bluetooth
--   headphone battery);
-- * open: 276° open-bottom ring (84° gap at 6 o'clock for a small SF Symbol,
--   numeric value centered in the bowl) for charging battery, peripheral
--   batteries, Live Activity system alerts and meeting countdowns.

local glass = require("./glass")

local gauges = {}

-- 24×24 viewBox geometry: radius 9.6 leaves 2.4 units (~3 pt on a 30 pt ring)
-- of outer margin so rounded stroke caps never clip while giving a ~21.5 pt
-- inner well for numerals or glyphs.
local CX, CY, R = 12, 12, 9.6
-- Open gauge sweeps 276° clockwise from 222° (bottom-left) to 138° (bottom-
-- right), leaving an 84° opening at 6 o'clock for the bottom symbol.
local OPEN_START_DEG = 222
local OPEN_SPAN_DEG = 276
local CLOSED_TRACK = string.format("M%.2f %.2f A%.2f %.2f 0 1 1 %.2f %.2f A%.2f %.2f 0 1 1 %.2f %.2f",
    CX, CY - R, R, R, CX, CY + R, R, R, CX, CY - R)

-- Point on the ring at `deg` degrees clockwise from 12 o'clock.
local function ringPoint(deg: number): (number, number)
    local rad = math.rad(deg)
    return CX + R * math.sin(rad), CY - R * math.cos(rad)
end

-- Arc path from `startDeg` clockwise by `spanDeg` degrees (0 < spanDeg < 360).
local function arcPath(startDeg: number, spanDeg: number): string
    local sx, sy = ringPoint(startDeg)
    local ex, ey = ringPoint(startDeg + spanDeg)
    local largeArc = if spanDeg > 180 then 1 else 0
    return string.format("M%.2f %.2f A%.2f %.2f 0 %d 1 %.2f %.2f", sx, sy, R, R, largeArc, ex, ey)
end

local OPEN_TRACK = arcPath(OPEN_START_DEG, OPEN_SPAN_DEG)

gauges.CLOSED_TRACK = CLOSED_TRACK
gauges.OPEN_TRACK = OPEN_TRACK

-- Ring diameter inside a tile of inner width `tileSize` (30 pt on the 48 pt
-- bar's 36 pt tiles, matching watchOS circular complications).
function gauges.ringSize(tileSize: number): number
    return math.clamp(math.round(tileSize * 0.84), 22, 34)
end

-- Stroke width in points (HIG › Complications: >= 2 pt; 2.5 pt on a 30 pt ring).
function gauges.strokeWidth(ringSize: number): number
    return math.clamp(math.round(ringSize * 0.084 * 10) / 10, 2.0, 2.8)
end

-- Foreground arc for a closed 360° gauge (0..1); nil when effectively empty.
function gauges.closedArc(fraction: number): string?
    local clamped = math.clamp(fraction, 0, 1)
    if clamped <= 0.005 then
        return nil
    end
    if clamped >= 0.995 then
        return CLOSED_TRACK
    end
    return arcPath(0, clamped * 360)
end

-- Foreground arc for an open 276° gauge (0..1); nil when effectively empty.
function gauges.openArc(fraction: number): string?
    local clamped = math.clamp(fraction, 0, 1)
    if clamped <= 0.005 then
        return nil
    end
    if clamped >= 0.995 then
        return OPEN_TRACK
    end
    return arcPath(OPEN_START_DEG, clamped * OPEN_SPAN_DEG)
end

-- Draining fraction (0..1) for a meeting countdown: drains from 1 at
-- `windowMinutes` before start down to 0 at start; returns 1 once the meeting
-- has started (`remainingSeconds <= 0`) so "now" shows a full alert ring.
function gauges.meetingFraction(remainingSeconds: number, windowMinutes: number): number
    if windowMinutes <= 0 or remainingSeconds <= 0 then
        return 1
    end
    return math.clamp(remainingSeconds / (windowMinutes * 60), 0, 1)
end

-- Normalised fraction (0..1) for a CPU temperature reading in °C across a
-- realistic operating span (default 40°C idle floor to 105°C thermal ceiling).
function gauges.thermalFraction(celsius: number, floor: number?, ceiling: number?): number
    local lo = floor or 40
    local hi = ceiling or 105
    if hi <= lo then
        return 1
    end
    return math.clamp((celsius - lo) / (hi - lo), 0, 1)
end

-- Crisp SF Rounded numeral sized to sit cleanly inside a ring of diameter `ringSize`.
function gauges.valueLabel(text: string, ringSize: number, color: string?): Element
    local chars = utf8.len(text) or #text
    local ratio = if chars <= 2 then 0.34 elseif chars == 3 then 0.28 else 0.24
    local fontSize = math.max(7.5, math.round(ringSize * ratio * 2) / 2)
    local stroke = gauges.strokeWidth(ringSize)
    return ui.text{
        text = text,
        size = fontSize,
        weight = "bold",
        style = "rounded",
        color = color or glass.IDLE_SYMBOL,
        maxWidth = math.max(12, ringSize - stroke * 2 - 3),
        decorative = true,
    }
end

-- Small SF Symbol sized to nest in the 84° bottom opening of an open gauge.
function gauges.badgeSymbol(name: string, ringSize: number, color: string?): Element
    local symbolSize = math.max(6.5, math.round(ringSize * 0.29 * 2) / 2)
    return ui.symbol{
        name = name,
        size = symbolSize,
        weight = "semibold",
        color = color or glass.IDLE_SYMBOL,
        decorative = true,
    }
end

export type GaugeOpts = {
    key: string?,
    size: number,
    fraction: number,
    color: string,
    center: Element?,
    badge: Element?,
}

-- Closed 360° circular gauge with optional centered element (numeral or icon).
function gauges.closed(ctx: Context?, opts: GaugeOpts): Element
    local ringSize = opts.size
    local stroke = gauges.strokeWidth(ringSize)
    local keyPrefix = opts.key
    local stack: { [any]: any } = {
        key = if keyPrefix then keyPrefix .. "-ring" else nil,
        w = ringSize,
        h = ringSize,
        decorative = true,
        ui.path{
            key = if keyPrefix then keyPrefix .. "-track" else nil,
            w = ringSize,
            h = ringSize,
            viewBox = { 0, 0, 24, 24 },
            d = CLOSED_TRACK,
            border = glass.emptyTrack(ctx),
            borderWidth = stroke,
            decorative = true,
        },
    }
    local arc = gauges.closedArc(opts.fraction)
    if arc then
        stack[#stack + 1] = ui.path{
            key = if keyPrefix then keyPrefix .. "-fill" else nil,
            w = ringSize,
            h = ringSize,
            viewBox = { 0, 0, 24, 24 },
            d = arc,
            border = opts.color,
            borderWidth = stroke,
            animate = glass.GENTLE,
            decorative = true,
        }
    end
    if opts.center then
        stack[#stack + 1] = opts.center
    end
    return ui.stack(stack)
end

-- Open 276° watchOS Infograph circular gauge with centered content and an
-- optional small symbol nested in the 84° bottom opening.
function gauges.open(ctx: Context?, opts: GaugeOpts): Element
    local ringSize = opts.size
    local stroke = gauges.strokeWidth(ringSize)
    local keyPrefix = opts.key
    local stack: { [any]: any } = {
        key = if keyPrefix then keyPrefix .. "-ring" else nil,
        w = ringSize,
        h = ringSize,
        decorative = true,
        ui.path{
            key = if keyPrefix then keyPrefix .. "-track" else nil,
            w = ringSize,
            h = ringSize,
            viewBox = { 0, 0, 24, 24 },
            d = OPEN_TRACK,
            border = glass.emptyTrack(ctx),
            borderWidth = stroke,
            decorative = true,
        },
    }
    local arc = gauges.openArc(opts.fraction)
    if arc then
        stack[#stack + 1] = ui.path{
            key = if keyPrefix then keyPrefix .. "-fill" else nil,
            w = ringSize,
            h = ringSize,
            viewBox = { 0, 0, 24, 24 },
            d = arc,
            border = opts.color,
            borderWidth = stroke,
            animate = glass.GENTLE,
            decorative = true,
        }
    end
    if opts.center then
        -- Lift the centered numeral slightly into the upper bowl when a bottom
        -- symbol occupies the gap.
        local lift = if opts.badge then -math.max(1, math.round(ringSize * 0.05)) else 0
        stack[#stack + 1] = ui.stack{
            key = if keyPrefix then keyPrefix .. "-center" else nil,
            w = ringSize,
            h = ringSize,
            dy = lift,
            decorative = true,
            opts.center,
        }
    end
    if opts.badge then
        local badgeH = math.max(9, math.round(ringSize * 0.34))
        stack[#stack + 1] = ui.stack{
            key = if keyPrefix then keyPrefix .. "-badge" else nil,
            align = "bottom",
            w = ringSize,
            h = badgeH,
            dy = math.max(0.5, math.round(ringSize * 0.03 * 2) / 2),
            decorative = true,
            opts.badge,
        }
    end
    return ui.stack(stack)
end

return table.freeze(gauges)
