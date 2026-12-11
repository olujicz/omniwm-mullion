-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for media.formatClock and media.subtitle in
-- styles/mullion/lib/mullion/media-panel.luau.
-- Run: luau tests/media-panel.test.luau

local media = require("../styles/mullion/lib/mullion/media-panel")

local failures = 0
local function check(name: string, got, want)
    if got ~= want then
        failures += 1
        print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want)))
    end
end

-- MM:SS under an hour, H:MM:SS from an hour; fractions drop, negatives are 0.
check("zero", media.formatClock(0), "00:00")
check("fraction", media.formatClock(59.9), "00:59")
check("minutes", media.formatClock(605), "10:05")
check("just under an hour", media.formatClock(3599), "59:59")
check("an hour", media.formatClock(3600), "1:00:00")
check("hours", media.formatClock(2 * 3600 + 3 * 60 + 4), "2:03:04")
check("negative", media.formatClock(-5), "00:00")

-- "Artist — Album", or whichever of the two is known.
check("both", media.subtitle({ artist = "A", album = "B" }), "A — B")
check("artist only", media.subtitle({ artist = "A", album = "" }), "A")
check("album only", media.subtitle({ album = "B" }), "B")
check("neither", media.subtitle({ artist = "", album = "" }), "")

if failures > 0 then
    error(string.format("%d media-panel test(s) failed", failures))
end
print("media-panel: ok")
