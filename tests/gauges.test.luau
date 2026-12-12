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
setfenv(gauges.open, env)
setfenv(gauges.perimeterRing, env)
setfenv(gauges.valueLabel, env)
setfenv(gauges.badgeSymbol, env)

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

-- ---- ringSize & strokeWidth ----

check("ringSize 36 (48 pt bar)", gauges.ringSize(36), 30)
check("ringSize 32 (44 pt bar)", gauges.ringSize(32), 27)
check("ringSize 28 (40 pt bar)", gauges.ringSize(28), 24)
check("ringSize clamped low", gauges.ringSize(16), 22)
check("ringSize clamped high", gauges.ringSize(60), 34)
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

-- ---- openArc ----

check("openArc 0 is nil", gauges.openArc(0), nil)
check("openArc 1 is open track", gauges.openArc(1), gauges.OPEN_TRACK)
check("openArc >1 clamped", gauges.openArc(2), gauges.OPEN_TRACK)

do
    -- Half of a 276° open arc is 138° (small arc) and ends right at 12 o'clock (12.00, 2.40).
    local mid = gauges.openArc(0.5)
    checkTrue("openArc 0.5 hits 12 o'clock", mid ~= nil and string.find(mid, " 0 0 1 12%.00 2%.40$") ~= nil)
    -- 80% of 276° is 220.8° (> 180°), so large-arc flag must be 1.
    local high = gauges.openArc(0.8)
    checkTrue("openArc 0.8 sets large-arc flag", high ~= nil and string.find(high, " 0 1 1 ") ~= nil)
end

-- ---- meetingFraction & thermalFraction ----

check("meeting full window", gauges.meetingFraction(900, 15), 1)
check("meeting halfway", gauges.meetingFraction(450, 15), 0.5)
check("meeting over window clamped", gauges.meetingFraction(1200, 15), 1)
check("meeting live (<= 0) full ring", gauges.meetingFraction(0, 15), 1)
check("meeting running late full ring", gauges.meetingFraction(-120, 15), 1)
check("meeting window 0 safe", gauges.meetingFraction(300, 0), 1)

check("thermal at floor", gauges.thermalFraction(40), 0)
check("thermal below floor", gauges.thermalFraction(20), 0)
check("thermal at ceiling", gauges.thermalFraction(105), 1)
check("thermal above ceiling", gauges.thermalFraction(120), 1)
check("thermal midpoint", gauges.thermalFraction(72.5), 0.5)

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
    check("dark empty track", emptyClosed[1].border, "foreground/0.11")

    local filledClosed = gauges.closed(lightCtx, {
        key = "bat",
        size = 30,
        fraction = 0.75,
        color = "accent",
        center = gauges.valueLabel("75", 30, "accent"),
    })
    check("filled closed has track + fill + center", #filledClosed, 3)
    check("light empty track", filledClosed[1].border, "foreground/0.24")
    check("filled closed arc color", filledClosed[2].border, "accent")
    check("valueLabel 2-char size", filledClosed[3].size, 10)
    check("valueLabel 3-char smaller", gauges.valueLabel("100", 30).size < 10, true)

    local openNode = gauges.open(darkCtx, {
        key = "cpu",
        size = 30,
        fraction = 0.85,
        color = "warning",
        center = gauges.valueLabel("85", 30, "warning"),
        badge = gauges.badgeSymbol("cpu", 30, "warning"),
    })
    check("open has track + fill + center + badge", #openNode, 4)
    check("open center lifted", openNode[3].dy < 0, true)
    check("open badge bottom aligned", openNode[4].align, "bottom")
    check("open badge symbol", openNode[4][1].name, "cpu")

    local perimEmpty = gauges.perimeterRing(darkCtx, { key = "media", size = 36, fraction = 0, color = "foreground/0.86" })
    check("empty perimeterRing has track only", #perimEmpty, 1)
    check("perimeterRing stroke thin", perimEmpty[1].borderWidth, 1.6)

    local perimHalf = gauges.perimeterRing(darkCtx, { key = "media", size = 36, fraction = 0.5, color = "foreground/0.86" })
    check("half perimeterRing has track + fill", #perimHalf, 2)
    check("perimeterRing fill color", perimHalf[2].border, "foreground/0.86")
end

if failures > 0 then
    error(string.format("%d gauges test(s) failed", failures))
end
print("gauges: ok")
