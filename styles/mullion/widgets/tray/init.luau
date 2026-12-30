--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Hidden menu bar items: a glass tile that opens OmniWM's Hidden Bar panel
-- with the menu bar icons it conceals. Shows only while the Hidden Bar is on
-- (Settings > Menu Bar; it needs macOS 27 and Full Disk Access) and hides
-- something (OmniWM ships it on with nothing chosen), or showEmpty keeps it.
-- Settings (settings.luau): count, showEmpty, stepAside.

-- Timed redraws at most once a minute: see vars.read (lib/mullion/vars.luau).
interval = 60

local look = require("../lib/look")
local glass = require("../lib/mullion/glass")
local menubar = require("../lib/mullion/menubar")
local util = require("../lib/mullion/util")

function render(ctx: Context)
    if not menubar.shows(ctx, "tray") then
        return ui.box { w = 0, h = 0 }
    end
    local hidden = ctx.data.hiddenBar
    if not hidden or not hidden.available or not hidden.enabled then
        return ui.box { w = 0, h = 0 }
    end
    local empty = #hidden.items == 0
    if empty and not util.setting(ctx, "showEmpty", false) then
        return ui.box { w = 0, h = 0 }
    end
    local vertical = look.isVertical(ctx)
    local w = look.pillWidth(ctx)
    local showCount = not empty and util.setting(ctx, "count", true)
    local props = {
        onClick = "hidden-bar panel",
        help = "Hidden menu bar items",
        look.barGlyph(ctx, {
            name = "menubar.arrow.up.rectangle",
            size = look.controlGlyph * look.scale(ctx) * (if showCount then 1 else look.captionlessGlyph),
            color = look.idleSymbol(ctx),
        }),
    }
    if showCount then
        props[#props + 1] = ui.text {
            text = tostring(#hidden.items),
            fontSmoothing = glass.fontSmoothing(ctx),
            size = if vertical then look.CAPTION_SIZE else look.barTextSize(ctx) - 1,
            weight = "semibold",
            color = if vertical then glass.CAPTION_COLOR else "secondaryForeground",
            maxWidth = if vertical then w - 2 else nil,
        }
    end
    return look.bar(ctx, props)
end
