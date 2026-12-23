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

local function hairline(scale: number, height: number): number
    return glass.hairlineFor(host.ctx({ bar = { scale = scale, style = { height = height } } }))
end

check("1x display, default bar", hairline(1, 48), 1)
check("Retina, default bar", hairline(2, 48), 0.5)
check("Retina, wide bar", hairline(2, 50), 0.5)
check("no context: Retina", glass.hairlineFor(nil), 0.5)

local divider = glass.divider(host.ctx({ bar = { scale = 1, style = { height = 48 } } }), 100)
check("divider: one pixel at 1x", divider.h, 1)

test.done("hairline")
