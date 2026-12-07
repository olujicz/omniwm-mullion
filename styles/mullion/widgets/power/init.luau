-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Power button: a glass tile at the end of the bar whose panel locks the
-- screen, sleeps, logs out, restarts or shuts down. macOS asks to confirm
-- the last three, and once for permission to control the login window.
-- Settings (settings.luau): one switch per action.

local look = require("../lib/look")
local menubar = require("../lib/mullion/menubar")

local ACTIONS = {
    { option = "lock", command = "session lock", symbol = "lock.fill", title = "Lock Screen" },
    { option = "sleep", command = "session sleep", symbol = "moon.fill", title = "Sleep" },
    { option = "logout", command = "session logout", symbol = "rectangle.portrait.and.arrow.right", title = "Log Out…" },
    { option = "restart", command = "session restart", symbol = "arrow.clockwise", title = "Restart…" },
    { option = "shutdown", command = "session shutdown", symbol = "power", title = "Shut Down…" },
}

local WIDTH = 200

local function enabled(ctx, option: string): boolean
    return (ctx.data.settings or {})[option] ~= false
end

function render(ctx: Context)
    if ctx.data.bar.style.vertical and not menubar.shows(ctx, "power") then
        return ui.box{ w = 0, h = 0 }
    end
    return look.bar(ctx, {
        onClick = ui.popout,
        help = omniwm.l10n("Power"),
        look.glyph{ name = "power", size = look.controlGlyph * look.scale(ctx) * 1.3, weight = "semibold", color = look.controlTint },
    })
end

function popout(ctx: Context)
    local rows = { w = WIDTH, gap = 2 }
    for _, action in ACTIONS do
        if enabled(ctx, action.option) then
            rows[#rows + 1] = ui.row{ key = action.option, w = WIDTH, h = 30, gap = 10, pad = 8,
                radius = look.tileRadius, hover = look.controlHover, onClick = action.command,
                ui.stack{ w = 18, look.glyph{ name = action.symbol, size = 13, color = "secondaryForeground" } },
                look.text{ text = omniwm.l10n(action.title), size = 13 } }
        end
    end
    if #rows == 0 then
        rows[1] = look.text{ text = omniwm.l10n("No actions turned on"), size = 12, color = "secondaryForeground" }
    end
    return look.panel(ctx, { pad = 6, gap = 0, ui.column(rows) })
end
