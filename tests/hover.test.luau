-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Hover and press on filled controls (glass.raise, glass.pressable): OmniWM's
-- hover replaces the fill, so a clickable card resting on the card fill
-- used to hover to glass.HOVER, a step too faint to see in Light Mode. Every
-- filled control now steps up from its own fill by the same amount.
-- Run: zsh tests/sources.zsh && luau tests/hover.test.luau

local host = require("./host")
local glass = host.lib("mullion/glass")

local failures = 0
local function check(name: string, got: any, want: any)
    if got ~= want then
        failures += 1
        print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want)))
    end
end

local hover, press = glass.raise("foreground/0.07")
check("translucent: hover", hover, "foreground/0.13")
check("translucent: press", press, "foreground/0.19")
hover, press = glass.raise("accent")
check("solid: hover", hover, "accent/0.86")
check("solid: press", press, "accent/0.74")
check("unreadable fill", (glass.raise(nil)), nil)

local card = glass.pressable({ fill = "foreground/0.07", hover = glass.HOVER, onClick = "x" })
check("card: hover steps up from its fill", card.hover, "foreground/0.13")
check("card: press", card.pressFill, "foreground/0.19")

local row = glass.pressable({ hover = glass.HOVER, onClick = "x" })
check("clear row: hover", row.hover, glass.HOVER)
check("clear row: press", row.pressFill, glass.PRESS_FILL)

-- Clickable rows all reach glass.ROW_BLEED into the panel's margin.
local wide = glass.bleed({ key = "k", pad = glass.ROW_BLEED, onClick = "x" }, 200)
check("bleed: outer keeps the width", wide.w, 200)
check("bleed: row keeps its key", wide[1].key, "k")
check("bleed: row widens", wide[1].w, 200 + 2 * glass.ROW_BLEED)
check("bleed: row shifts", wide[1].dx, -glass.ROW_BLEED)

-- Held controls shrink by kind: rows least, small icons most.
check("press: rows dip least", glass.PRESS_ROW > glass.PRESS_BUTTON and glass.PRESS_BUTTON > glass.PRESS, true)
check("press: default is the small one", glass.pressable({}).pressScale, glass.PRESS)

if failures > 0 then
    print(string.format("hover: %d failed", failures))
    error("hover tests failed")
end
print("hover: ok")
