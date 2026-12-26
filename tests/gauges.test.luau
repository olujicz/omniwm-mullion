-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for styles/mullion/lib/mullion/gauges.luau.
-- Run: luau tests/gauges.test.luau

local test = require("./check")
local gauges = require("../styles/mullion/lib/mullion/gauges")

local function node(kind: string)
    return function(props)
        props._kind = kind
        return props
    end
end

-- selene: allow(global_usage) -- the stubbed environment falls back to the real globals
local env = setmetatable({
    ui = {
        path = node("path"),
        stack = node("stack"),
        text = node("text"),
        symbol = node("symbol"),
    },
}, { __index = _G })

setfenv(gauges.closed, env)
setfenv(gauges.perimeterRing, env)
setfenv(gauges.ringStack, env)

local check = test.check

-- A bar context with that appearance, on a display of `scale`.
local function context(appearance: string, scale: number?): any
    return {
        data = { appearance = appearance },
        select = function(_, key)
            return if key == "scale" then scale else nil
        end,
    }
end

-- ---- compactRingSize & strokeWidth ----

check("compactRingSize 36 (48 pt bar)", gauges.compactRingSize(36), 26)
check("compactRingSize 32 (44 pt bar)", gauges.compactRingSize(32), 23)
check("compactRingSize clamped low", gauges.compactRingSize(16), 20)
check("compactRingSize clamped high", gauges.compactRingSize(60), 30)
check("strokeWidth 30", gauges.strokeWidth(30), 2.5)
check("strokeWidth 26", gauges.strokeWidth(26), 2.2)
check("strokeWidth >= 2", gauges.strokeWidth(22) >= 2.0, true)

-- ---- meetingFraction ----

check("meeting full window", gauges.meetingFraction(900, 15), 1)
check("meeting halfway", gauges.meetingFraction(450, 15), 0.5)
check("meeting over window clamped", gauges.meetingFraction(1200, 15), 1)
check("meeting at start empty ring", gauges.meetingFraction(0, 15), 0)
check("meeting running late empty ring", gauges.meetingFraction(-120, 15), 0)
check("meeting one second left nearly empty", gauges.meetingFraction(1, 15) < 0.01, true)
check("meeting window 0 safe", gauges.meetingFraction(300, 0), 0)

-- ---- mediaFraction ----

check("mediaFraction nil input", gauges.mediaFraction(nil, 100), nil)
check(
    "mediaFraction live stream (duration 0)",
    gauges.mediaFraction({ duration = 0, elapsed = 10, playing = true }, 100),
    nil
)
check("mediaFraction missing elapsed", gauges.mediaFraction({ duration = 200, playing = true }, 100), nil)
check(
    "mediaFraction paused holds elapsed",
    gauges.mediaFraction({ duration = 200, elapsed = 50, sampledAt = 90, playing = false }, 100),
    0.25
)
check(
    "mediaFraction playing advances by sampledAt",
    gauges.mediaFraction({ duration = 200, elapsed = 50, sampledAt = 90, rate = 1, playing = true }, 140),
    0.5
)
check(
    "mediaFraction playing respects rate",
    gauges.mediaFraction({ duration = 100, elapsed = 10, sampledAt = 90, rate = 2, playing = true }, 110),
    0.5
)
check(
    "mediaFraction clamped to 1",
    gauges.mediaFraction({ duration = 100, elapsed = 95, sampledAt = 90, rate = 1, playing = true }, 120),
    1
)

-- ---- element builders ----

do
    -- At 1x a ring's stroke is whole pixels with its outer edge on one.
    local function edges(ring: any, size: number): (number, number)
        local path = ring[1]
        local radius = tonumber(string.match(path.d, "A%s*([%d%.]+)")) :: number * size / 24
        return path.borderWidth, math.round((radius + path.borderWidth / 2) * 100) / 100
    end
    local orbStroke, orbEdge =
        edges(gauges.perimeterRing(context("dark", 1), { size = 36, fraction = 0, color = "foreground" }), 36)
    check("perimeterRing stroke at 1x", orbStroke, 2)
    check("perimeterRing outer edge at 1x", orbEdge, 18)
    local gaugeStroke, gaugeEdge =
        edges(gauges.closed(context("dark", 1), { size = 26, fraction = 0, color = "success" }), 26)
    check("closed stroke at 1x", gaugeStroke, 2)
    check("closed outer edge at 1x", gaugeEdge % 1, 0)

    local darkCtx = context("dark")
    local lightCtx = context("light")

    local emptyClosed = gauges.closed(darkCtx, { key = "bat", size = 30, fraction = 0, color = "success" })
    check("empty closed has track only", #emptyClosed, 1)
    -- Brighter than a slider's track: at 0.16 a nearly full ring looked chipped.
    check("dark empty track", emptyClosed[1].border, "foreground/0.42")

    local filledClosed = gauges.closed(lightCtx, {
        key = "bat",
        size = 30,
        fraction = 0.75,
        color = "accent",
        center = env.ui.symbol({ name = "bolt.fill" }),
    })
    check("filled closed has track + fill + center", #filledClosed, 3)
    check("light empty track", filledClosed[1].border, "foreground/0.24")
    -- A partial arc is one filled band with round ends, not a stroke.
    check("filled closed arc color", filledClosed[2].fill, "accent")
    check("filled closed arc unstroked", filledClosed[2].border, nil)
    check("filled closed centre glyph", filledClosed[3].name, "bolt.fill")
    -- A full ring is the track, stroked in the colour.
    local fullClosed = gauges.closed(darkCtx, { key = "bat", size = 30, fraction = 0.996, color = "success" })
    check("full closed ring is the track", fullClosed[2].d, fullClosed[1].d)
    check("full closed ring stroked", fullClosed[2].border, "success")
    check("no band on a full ring", gauges.closedBand(1, 2), nil)
    check("no band on an empty ring", gauges.closedBand(0, 2), nil)
    local _, arcs = string.gsub(gauges.closedBand(0.5, 2) or "", "A", "")
    check("band: two sides and two round ends", arcs, 4)

    local perimEmpty =
        gauges.perimeterRing(darkCtx, { key = "media", size = 36, fraction = 0, color = "foreground/0.86" })
    check("empty perimeterRing has track only", #perimEmpty, 1)
    check("perimeterRing stroke thin", perimEmpty[1].borderWidth, 1.6)

    local perimHalf =
        gauges.perimeterRing(darkCtx, { key = "media", size = 36, fraction = 0.5, color = "foreground/0.86" })
    check("half perimeterRing has track + fill", #perimHalf, 2)
    -- The arc has round ends, as the closed rings do.
    check("perimeterRing fill color", perimHalf[2].fill, "foreground/0.86")
    check("perimeterRing arc unstroked", perimHalf[2].border, nil)
    test.ok(
        "perimeterRing band on radius 11.2",
        string.find(perimHalf[2].d, "A11.%d%d 11.%d%d") ~= nil
            and string.find(perimHalf[2].d, "A10.%d%d 10.%d%d") ~= nil
    )

    -- Keys stay as they were before the rings shared one builder, so a
    -- tile's ring animates across renders.
    check("closed ring key", filledClosed.key, "bat-ring")
    check("closed track key", filledClosed[1].key, "bat-track")
    check("closed fill key", filledClosed[2].key, "bat-fill")
    check("perimeter key", perimHalf.key, "media-perim")
    check("perimeter track key", perimHalf[1].key, "media-perim-track")
    check("perimeter fill key", perimHalf[2].key, "media-perim-fill")
    check("unkeyed ring", gauges.closed(darkCtx, { size = 30, fraction = 0.5, color = "accent" }).key, nil)
end

-- ---- no numerals or open rings ----

for _, name in
    {
        "valueRing",
        "valueLabel",
        "badgeSymbol",
        "open",
        "openArc",
        "ringSize",
        "thermalFraction",
        "closedArc",
        "perimeterArc",
    }
do
    check("no gauges." .. name, (gauges :: any)[name], nil)
end
check("no open track", (gauges :: any).OPEN_TRACK, nil)

test.done("gauges")
