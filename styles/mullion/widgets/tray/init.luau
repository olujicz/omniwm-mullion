-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Hidden menu bar items: a glass tile that opens OmniWM's Hidden Bar panel
-- with the menu bar icons it conceals. Shows only while the Hidden Bar is on
-- (Settings > Menu Bar; it needs macOS 27 and Full Disk Access).
-- Settings (settings.luau): count.

local look = require("../lib/look")
local menubar = require("../lib/mullion/menubar")
local util = require("../lib/mullion/util")

function render(ctx: Context)
    if ctx.select("bar", "style", "vertical") and not menubar.shows(ctx, "tray") then
        return ui.box{ w = 0, h = 0 }
    end
    local hidden = ctx.data.hiddenBar
    if not hidden or not hidden.available or not hidden.enabled then
        return ui.box{ w = 0, h = 0 }
    end
    local w = look.pillWidth(ctx)
    local showCount = util.setting(ctx, "count", true) and #hidden.items > 0
    local props = {
        onClick = "hidden-bar panel",
        help = omniwm.l10n("Hidden menu bar items"),
        look.barGlyph(ctx, { name = "menubar.arrow.up.rectangle",
            size = look.controlGlyph * look.scale(ctx) * (if showCount then 1 else look.captionlessGlyph), color = look.controlTint }),
    }
    if showCount then
        props[#props + 1] = ui.text{ text = tostring(#hidden.items), size = look.captionSize(w), weight = "semibold",
            color = "secondaryForeground", maxWidth = w - 2 }
    end
    return look.bar(ctx, props)
end
