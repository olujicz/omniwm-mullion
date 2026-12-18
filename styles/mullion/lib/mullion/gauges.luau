--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- watchOS-style circular complications for Mullion's vertical bar tiles
-- (HIG › Complications › Visual design, HIG › Gauges). A ring shows how
-- much is left or done, never a numeral (tests/rings.test.zsh):
-- * closed: 360° ring around a glyph (battery charge, meeting countdown);
-- * perimeter: thin 360° ring hugging Now Playing artwork (track progress).

local glass = require("./glass")

local gauges = {}

-- 24×24 viewBox geometry: radius 9.6 leaves 2.4 units (~3 pt on a 30 pt ring)
-- of outer margin so rounded stroke caps never clip while giving a ~21.5 pt
-- inner well for glyphs. Perimeter rings (Now Playing artwork) hug
-- the outer edge at radius 11.2 with a thinner 1.5–1.6 pt stroke.
local CX, CY, R, PERIM_R = 12, 12, 9.6, 11.2

local function fullCircle(radius: number): string
    return string.format("M%.2f %.2f A%.2f %.2f 0 1 1 %.2f %.2f A%.2f %.2f 0 1 1 %.2f %.2f",
        CX, CY - radius, radius, radius, CX, CY + radius, radius, radius, CX, CY - radius)
end

local CLOSED_TRACK = fullCircle(R)
local PERIMETER_TRACK = fullCircle(PERIM_R)

-- Point on a ring of `radius` at `deg` degrees clockwise from 12 o'clock.
local function ringPoint(deg: number, radius: number): (number, number)
    local rad = math.rad(deg)
    return CX + radius * math.sin(rad), CY - radius * math.cos(rad)
end

-- Arc path on a ring of `radius` from `startDeg` clockwise by `spanDeg` degrees.
local function arcPath(startDeg: number, spanDeg: number, radius: number): string
    local sx, sy = ringPoint(startDeg, radius)
    local ex, ey = ringPoint(startDeg + spanDeg, radius)
    local largeArc = if spanDeg > 180 then 1 else 0
    return string.format("M%.2f %.2f A%.2f %.2f 0 %d 1 %.2f %.2f", sx, sy, radius, radius, largeArc, ex, ey)
end

gauges.CLOSED_TRACK = CLOSED_TRACK
gauges.PERIMETER_TRACK = PERIMETER_TRACK

-- Ring diameter for closed rings around a glyph (26 pt on the 48 pt bar's
-- 36 pt tiles), matching the US keycap width and optical weight of
-- neighboring Bluetooth and Volume glyphs.
function gauges.compactRingSize(tileSize: number): number
    return math.clamp(math.round(tileSize * 0.72), 20, 30)
end

-- Stroke width in points (HIG › Complications: >= 2 pt; 2.5 pt on a 30 pt ring).
function gauges.strokeWidth(ringSize: number): number
    return math.clamp(math.round(ringSize * 0.084 * 10) / 10, 2.0, 2.8)
end

-- Foreground arc on a ring of `radius` from `startDeg` clockwise, filled to
-- `fraction` (0..1) of `spanDeg`; the whole `track` when (nearly) full, nil
-- when effectively empty.
local function fillArc(fraction: number, startDeg: number, spanDeg: number, radius: number, track: string): string?
    local clamped = math.clamp(fraction, 0, 1)
    if clamped <= 0.005 then
        return nil
    end
    if clamped >= 0.995 then
        return track
    end
    return arcPath(startDeg, clamped * spanDeg, radius)
end

-- Foreground arc for a closed 360° gauge (0..1); nil when effectively empty.
function gauges.closedArc(fraction: number): string?
    return fillArc(fraction, 0, 360, R, CLOSED_TRACK)
end

-- A closed ring's arc as one filled band `stroke` (viewBox units) wide with
-- round ends, as macOS's rings have (OmniWM's paths draw flat ends, and dots
-- over a stroke doubled a translucent ink where they overlapped). Nil when
-- the arc is empty or a whole circle, which keep the stroked path. A
-- perimeter ring passes its own radius.
function gauges.closedBand(fraction: number, stroke: number, radius: number?): string?
    local clamped = math.clamp(fraction, 0, 1)
    if clamped <= 0.005 or clamped >= 0.995 then
        return nil
    end
    local cap = stroke / 2
    local ring = radius or R
    local outer, inner = ring + cap, ring - cap
    local span = clamped * 360
    local large = if span > 180 then 1 else 0
    local ox1, oy1 = ringPoint(0, outer)
    local ox2, oy2 = ringPoint(span, outer)
    local ix2, iy2 = ringPoint(span, inner)
    local ix1, iy1 = ringPoint(0, inner)
    return string.format("M%.2f %.2f A%.2f %.2f 0 %d 1 %.2f %.2f A%.2f %.2f 0 0 1 %.2f %.2f "
        .. "A%.2f %.2f 0 %d 0 %.2f %.2f A%.2f %.2f 0 0 1 %.2f %.2f Z",
        ox1, oy1, outer, outer, large, ox2, oy2, cap, cap, ix2, iy2,
        inner, inner, large, ix1, iy1, cap, cap, ox1, oy1)
end

-- Foreground arc for a perimeter 360° progress ring (0..1); nil when empty.
function gauges.perimeterArc(fraction: number): string?
    return fillArc(fraction, 0, 360, PERIM_R, PERIMETER_TRACK)
end

-- Playback progress fraction (0..1) from a media snapshot without reading
-- ctx.data.seconds; returns nil for live streams or snapshots without timing.
function gauges.mediaFraction(playing: any, now: number?): number?
    if type(playing) ~= "table" then
        return nil
    end
    local duration = playing.duration
    local elapsed = playing.elapsed
    if type(duration) ~= "number" or duration <= 0 or type(elapsed) ~= "number" then
        return nil
    end
    local position = elapsed
    if playing.playing == true and type(playing.sampledAt) == "number" then
        local rate = if type(playing.rate) == "number" then playing.rate else 1
        position += math.max(0, (now or os.time()) - playing.sampledAt) * rate
    end
    return math.clamp(position / duration, 0, 1)
end

-- Draining fraction (0..1) for a meeting countdown: drains from 1 at
-- `windowMinutes` before start down to 0 at start, and stays empty once the
-- meeting has started (the tile's colour and tooltip say it is live).
function gauges.meetingFraction(remainingSeconds: number, windowMinutes: number): number
    if windowMinutes <= 0 then
        return 0
    end
    return math.clamp(remainingSeconds / (windowMinutes * 60), 0, 1)
end

export type GaugeOpts = {
    key: string?,
    size: number,
    fraction: number,
    color: string,
    trackColor: string?,
    center: Element?,
}

local function keyed(prefix: string?, suffix: string): string?
    return if prefix then prefix .. suffix else nil
end

-- The stack every gauge draws on: the empty `track` and, over it, the `arc`
-- (nil when empty) in opts.color, both `stroke` wide. Its key is opts.key ..
-- `ringKey`, and its paths' opts.key .. `part` .. "-track" and "-fill".
-- Returns the stack's props, for the gauge to add its centre to. (Public so
-- the tests can hand it their stand-in for ui, as they do the gauges.)
function gauges.ringStack(ctx: Context?, opts: GaugeOpts, track: string, arc: string?, stroke: number,
    ringKey: string, part: string, band: string?): { [any]: any }
    local ringSize = opts.size
    local stack: { [any]: any } = {
        key = keyed(opts.key, ringKey),
        w = ringSize,
        h = ringSize,
        decorative = true,
        ui.path{
            key = keyed(opts.key, part .. "-track"),
            w = ringSize,
            h = ringSize,
            viewBox = { 0, 0, 24, 24 },
            d = track,
            border = opts.trackColor or glass.emptyTrack(ctx),
            borderWidth = stroke,
            decorative = true,
        },
    }
    if band then
        stack[#stack + 1] = ui.path{
            key = keyed(opts.key, part .. "-fill"),
            w = ringSize,
            h = ringSize,
            viewBox = { 0, 0, 24, 24 },
            d = band,
            fill = opts.color,
            animate = glass.GENTLE,
            decorative = true,
        }
    elseif arc then
        stack[#stack + 1] = ui.path{
            key = keyed(opts.key, part .. "-fill"),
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
    return stack
end

-- Closed 360° circular gauge with an optional centered glyph.
function gauges.closed(ctx: Context?, opts: GaugeOpts): Element
    local stroke = gauges.strokeWidth(opts.size)
    local stack = gauges.ringStack(ctx, opts, CLOSED_TRACK, gauges.closedArc(opts.fraction),
        stroke, "-ring", "", gauges.closedBand(opts.fraction, stroke * 24 / opts.size))
    if opts.center then
        stack[#stack + 1] = opts.center
    end
    return ui.stack(stack)
end

-- Thin 360° perimeter progress ring (e.g. around Now Playing album artwork),
-- sized to hug the outer edge of a `size × size` circular tile.
function gauges.perimeterRing(ctx: Context?, opts: GaugeOpts): Element
    local stroke = math.clamp(math.round(opts.size * 0.045 * 10) / 10, 1.3, 1.8)
    return ui.stack(gauges.ringStack(ctx, opts, PERIMETER_TRACK, gauges.perimeterArc(opts.fraction), stroke,
        "-perim", "-perim", gauges.closedBand(opts.fraction, stroke * 24 / opts.size, PERIM_R)))
end

return table.freeze(gauges)
