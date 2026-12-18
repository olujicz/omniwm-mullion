-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for styles/mullion/lib/mullion/gauges.luau.
-- Run: luau tests/gauges.test.luau

local gauges = require("../styles/mullion/lib/mullion/gauges")

local function node(kind: string)
    return function(props)
        props._kind = kind
        return props
    end
end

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

local failures = 0
local function check(name: string, got, want)
    if got ~= want then
        failures += 1
        print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want)))
    end
end

local function checkTrue(name: string, cond: boolean)
    if not cond then
        failures += 1
        print(string.format("FAIL %s: expected true", name))
    end
end

-- ---- compactRingSize & strokeWidth ----

check("compactRingSize 36 (48 pt bar)", gauges.compactRingSize(36), 26)
check("compactRingSize 32 (44 pt bar)", gauges.compactRingSize(32), 23)
check("compactRingSize clamped low", gauges.compactRingSize(16), 20)
check("compactRingSize clamped high", gauges.compactRingSize(60), 30)
check("strokeWidth 30", gauges.strokeWidth(30), 2.5)
check("strokeWidth 26", gauges.strokeWidth(26), 2.2)
check("strokeWidth >= 2", gauges.strokeWidth(22) >= 2.0, true)

-- ---- closedArc ----

check("closedArc 0 is nil", gauges.closedArc(0), nil)
check("closedArc negative is nil", gauges.closedArc(-0.5), nil)
check("closedArc tiny is nil", gauges.closedArc(0.004), nil)
check("closedArc 1 is full track", gauges.closedArc(1), gauges.CLOSED_TRACK)
check("closedArc >1 clamped to full", gauges.closedArc(1.4), gauges.CLOSED_TRACK)
check("closedArc 0.996 snaps to full", gauges.closedArc(0.996), gauges.CLOSED_TRACK)

do
    local q = gauges.closedArc(0.25)
    checkTrue("closedArc 0.25 starts at top", q ~= nil and string.find(q, "^M12%.00 2%.40 A9%.60 9%.60 0 0 1 21%.60 12%.00$") ~= nil)
    local h = gauges.closedArc(0.5)
    checkTrue("closedArc 0.5 small arc to bottom", h ~= nil and string.find(h, " 0 0 1 12%.00 21%.60$") ~= nil)
    local tq = gauges.closedArc(0.75)
    checkTrue("closedArc 0.75 large arc to left", tq ~= nil and string.find(tq, " 0 1 1 2%.40 12%.00$") ~= nil)
end

-- ---- meetingFraction ----

check("meeting full window", gauges.meetingFraction(900, 15), 1)
check("meeting halfway", gauges.meetingFraction(450, 15), 0.5)
check("meeting over window clamped", gauges.meetingFraction(1200, 15), 1)
check("meeting at start empty ring", gauges.meetingFraction(0, 15), 0)
check("meeting running late empty ring", gauges.meetingFraction(-120, 15), 0)
check("meeting one second left nearly empty", gauges.meetingFraction(1, 15) < 0.01, true)
check("meeting window 0 safe", gauges.meetingFraction(300, 0), 0)

-- ---- perimeterArc & mediaFraction ----

check("perimeterArc 0 is nil", gauges.perimeterArc(0), nil)
check("perimeterArc 1 is perimeter track", gauges.perimeterArc(1), gauges.PERIMETER_TRACK)
do
    local q = gauges.perimeterArc(0.25)
    checkTrue("perimeterArc 0.25 uses radius 11.2",
        q ~= nil and string.find(q, "^M12%.00 0%.80 A11%.20 11%.20 0 0 1 23%.20 12%.00$") ~= nil)
end

check("mediaFraction nil input", gauges.mediaFraction(nil, 100), nil)
check("mediaFraction live stream (duration 0)", gauges.mediaFraction({ duration = 0, elapsed = 10, playing = true }, 100), nil)
check("mediaFraction missing elapsed", gauges.mediaFraction({ duration = 200, playing = true }, 100), nil)
check("mediaFraction paused holds elapsed", gauges.mediaFraction({ duration = 200, elapsed = 50, sampledAt = 90, playing = false }, 100), 0.25)
check("mediaFraction playing advances by sampledAt",
    gauges.mediaFraction({ duration = 200, elapsed = 50, sampledAt = 90, rate = 1, playing = true }, 140), 0.5)
check("mediaFraction playing respects rate",
    gauges.mediaFraction({ duration = 100, elapsed = 10, sampledAt = 90, rate = 2, playing = true }, 110), 0.5)
check("mediaFraction clamped to 1",
    gauges.mediaFraction({ duration = 100, elapsed = 95, sampledAt = 90, rate = 1, playing = true }, 120), 1)

-- ---- element builders ----

do
    local darkCtx = { data = { appearance = "dark" } }
    local lightCtx = { data = { appearance = "light" } }

    local emptyClosed = gauges.closed(darkCtx, { key = "bat", size = 30, fraction = 0, color = "success" })
    check("empty closed has track only", #emptyClosed, 1)
    check("dark empty track", emptyClosed[1].border, "foreground/0.16")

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
    check("no band on a full ring", gauges.closedBand(1, 2), nil)
    check("no band on an empty ring", gauges.closedBand(0, 2), nil)
    local _, arcs = string.gsub(gauges.closedBand(0.5, 2) or "", "A", "")
    check("band: two sides and two round ends", arcs, 4)

    local perimEmpty = gauges.perimeterRing(darkCtx, { key = "media", size = 36, fraction = 0, color = "foreground/0.86" })
    check("empty perimeterRing has track only", #perimEmpty, 1)
    check("perimeterRing stroke thin", perimEmpty[1].borderWidth, 1.6)

    local perimHalf = gauges.perimeterRing(darkCtx, { key = "media", size = 36, fraction = 0.5, color = "foreground/0.86" })
    check("half perimeterRing has track + fill", #perimHalf, 2)
    -- The arc has round ends, as the closed rings do.
    check("perimeterRing fill color", perimHalf[2].fill, "foreground/0.86")
    check("perimeterRing arc unstroked", perimHalf[2].border, nil)
    checkTrue("perimeterRing band on radius 11.2",
        string.find(perimHalf[2].d, "A11.%d%d 11.%d%d") ~= nil and string.find(perimHalf[2].d, "A10.%d%d 10.%d%d") ~= nil)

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

for _, name in { "valueRing", "valueLabel", "badgeSymbol", "open", "openArc", "ringSize", "thermalFraction" } do
    check("no gauges." .. name, (gauges :: any)[name], nil)
end
check("no open track", (gauges :: any).OPEN_TRACK, nil)

if failures > 0 then
    error(string.format("%d gauges test(s) failed", failures))
end
print("gauges: ok")
