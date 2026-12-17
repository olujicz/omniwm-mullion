--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
-- Copyright (C) 2026 olujicz
--
-- Modified by olujicz: 2026-12-07 to 2026-12-12.
-- The OmniWM button, after OmniWM's Default widget: the logo opens the
-- OmniWM menu (Keep Awake, toggles, Hidden Bar). On the vertical bar it sits
-- on its own glass tile with the layout mark under the logo (niri or
-- dwindle, while Settings > Menu Bar > Show Layout is on); the logo
-- turns into a lock while Secure Input pauses Option shortcuts. Local change:
-- no window-mode chip here, the live activity pill shows it.
-- Settings (settings.luau): iconColor.

-- Redraws on timed updates (the clock, the sampled stats) at most once a
-- minute. Its stale-reading checks (lib/mullion/vars.luau) read os.time(),
-- which would otherwise redraw it every second. Everything else it shows
-- redraws as soon as it changes.
interval = 60

local layoutMark = require("../lib/layout-mark")
local look = require("../lib/look")
local menubar = require("../lib/mullion/menubar")

local function iconColor(color: any): string
    if type(color) == "string" and (#color == 7 or #color == 9) and string.match(color, "^#%x+$") then
        return color
    end
    -- Monochrome foreground vibrancy by default on Liquid Glass (HIG › Liquid
    -- Glass › Color on glass); a custom hex color in Settings still overrides it.
    return look.controlTint
end

function render(ctx: Context)
    if not menubar.shows(ctx, "omniwm") then
        return ui.box{ w = 0, h = 0 }
    end
    local vertical = look.isVertical(ctx)
    local locked = ctx.select("bar", "style", "secureInput") == true
    local tile = look.pillWidth(ctx)
    local size = math.round(tile * 0.48)
    local props = {
        onClick = "shell menu",
        onRightClick = "shell menu",
        help = if locked then "Secure Input is on: Option shortcuts are paused"
            else "Window manager controls",
        ui.symbol{ name = if locked then "omniwm.lock" else "omniwm", size = size, w = size, h = size,
            color = if locked then "warning" else iconColor(ctx.select("settings", "iconColor")) },
    }
    local symbol, name = layoutMark({ layout = ctx.select("bar", "layout") } :: any)
    if symbol and name then
        if vertical then
            props[#props + 1] = ui.box{ w = 1, h = 2 }
        end
        props[#props + 1] = look.glyph{ name = symbol,
            size = math.max(9, math.round(tile * (if vertical then 0.34 else 0.40))),
            color = "secondaryForeground", help = name }
    end
    return look.bar(ctx, props)
end
