-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Hidden menu bar items: a glass tile that opens OmniWM's Hidden Bar panel
-- with the menu bar icons it conceals. Shows only while the Hidden Bar is on
-- (Settings > Menu Bar; it needs macOS 27 and Full Disk Access).
-- Settings (settings.luau): count.

local look = require("../lib/look")
local menubar = require("../lib/mullion/menubar")

function render(ctx: Context)
    if ctx.data.bar.style.vertical and not menubar.shows(ctx, "tray") then
        return ui.box{ w = 0, h = 0 }
    end
    local hidden = ctx.data.hiddenBar
    if not hidden or not hidden.available or not hidden.enabled then
        return ui.box{ w = 0, h = 0 }
    end
    local props = {
        onClick = "hidden-bar panel",
        help = omniwm.l10n("Hidden menu bar items"),
        look.glyph{ name = "menubar.arrow.up.rectangle", size = look.controlGlyph * look.scale(ctx) * 1.2, color = look.controlTint },
    }
    if (ctx.data.settings or {}).count ~= false and #hidden.items > 0 then
        props[#props + 1] = ui.text{ text = tostring(#hidden.items), size = 9, weight = "bold",
            color = "secondaryForeground" }
    end
    return look.bar(ctx, props)
end
