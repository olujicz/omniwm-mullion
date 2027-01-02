-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Hairlines are one pixel of the display they are drawn on (bar.scale),
-- whatever the bar's width.
-- Run: luau tests/hairline.test.luau

local host = require("./host")
local test = require("./check")
local check = test.check
local glass = host.lib("mullion/glass")
local gauges = host.lib("mullion/gauges")

local function hairline(scale: number, height: number): number
    return glass.hairlineFor(host.ctx({ bar = { scale = scale, style = { height = height } } }))
end

check("1x display, default bar", hairline(1, 48), 1)
check("Retina, default bar", hairline(2, 48), 0.5)
check("Retina, wide bar", hairline(2, 50), 0.5)
check("no context: Retina", glass.hairlineFor(nil), 0.5)

local divider = glass.divider(host.ctx({ bar = { scale = 1, style = { height = 48 } } }), 100)
check("divider: one pixel at 1x", divider.h, 1)

-- glass.px rounds a length to whole pixels, so what follows it stays sharp.
local function px(scale: number, length: number): number
    return glass.px(host.ctx({ bar = { scale = scale, style = { height = 48 } } }), length)
end
check("px: half a point is a pixel on Retina", px(2, 2.5), 2.5)
check("px: whole at 1x", px(1, 2.5), 3)
check("px: no context is Retina", glass.px(nil, 1.5), 1.5)

-- A resting capsule's rim: twice as thick at 1x, so fainter there.
for _, case in { { 1, "#FFFFFF2A", 1 }, { 2, "#FFFFFF38", 0.5 } } do
    local rim = glass.props({}, host.ctx({ bar = { scale = case[1], style = { height = 48 } } }))
    check("rim strength at " .. case[1] .. "x", rim.border, case[2])
    check("rim width at " .. case[1] .. "x", rim.borderWidth, case[3])
end

-- The clock's rule starts on a whole pixel at 1x, and its spacers keep their
-- half points on Retina.
local clock = host.widget("clock")
local pills = host.lib("mullion/pills")
local function spacers(scale: number, date: boolean): { number }
    local ctx = host.ctx({
        clock = "20:05",
        date = "Wed 23 Dec",
        settings = { date = date },
        bar = { scale = scale, style = { height = 48, vertical = true } },
    })
    local heights = {}
    local function walk(node: any)
        if type(node) ~= "table" then
            return
        end
        if node.w == 1 and type(node.h) == "number" then
            heights[#heights + 1] = node.h
        end
        for _, child in ipairs(node) do
            walk(child)
        end
    end
    walk(pills.clockBar(ctx, clock.render(ctx)[1]))
    return heights
end
for _, date in { true, false } do
    local whole, half = true, false
    for _, h in spacers(1, date) do
        whole = whole and h % 1 == 0
    end
    for _, h in spacers(2, date) do
        half = half or h % 1 == 0.5
    end
    check("clock spacers whole at 1x, date " .. tostring(date), whole and #spacers(1, date) > 0, true)
    check("clock spacers unchanged on Retina, date " .. tostring(date), half, true)
end

-- glass.centred leaves the same whole margin on both sides at 1x.
local function centred(scale: number, length: number, frame: number): number
    return glass.centred(host.ctx({ bar = { scale = scale, style = { height = 48 } } }), length, frame)
end
check("centred: app icon at 1x", centred(1, 24.75, 36), 24)
check("centred: icon slot at 1x", centred(1, 29.25, 36), 30)
check("centred: the larger of two at 1x", centred(1, 17, 32), 18)
check("centred: odd frame at 1x", centred(1, 17.6, 33), 17)
check("centred: unchanged on Retina", centred(2, 24.75, 36), 24.75)

-- The input source keycap, and the speaker's cone and waves, sit on whole
-- pixels at 1x.
local controls = host.widget("mullion-controls")
local function controlsAt(scale: number): any
    return controls.render(host.ctx({
        volume = 40,
        inputSource = { id = "us", name = "U.S.", short = "US", sources = { { id = "us" }, { id = "de" } } },
        bar = { scale = scale, style = { height = 48, vertical = true } },
    }))
end
local function keycap(node: any): any
    if type(node) ~= "table" then
        return nil
    elseif node.border == "foreground/0.28" then
        return node
    end
    for _, child in ipairs(node) do
        local found = keycap(child)
        if found then
            return found
        end
    end
    return nil
end
local coarse, fine = keycap(controlsAt(1)), keycap(controlsAt(2))
assert(coarse and fine, "no keycap")
check("keycap at 1x", coarse.w .. "x" .. coarse.h, "20x16")
check("keycap on Retina", fine.w .. "x" .. fine.h, "19x15")

for _, volume in { 10, 40, 75, 100 } do
    local icon = gauges.speakerIcon(
        volume,
        false,
        20,
        "foreground",
        nil,
        host.ctx({ bar = { scale = 1, style = { height = 48 } } })
    )
    local whole = true
    for _, part in ipairs(icon) do
        whole = whole and (part.dx or 0) % 1 == 0
    end
    check("speaker on whole pixels at 1x, volume " .. volume, whole, true)
end

test.done("hairline")
