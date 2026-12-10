-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Power button: a glass tile at the end of the bar whose panel locks the
-- screen, sleeps, logs out, restarts or shuts down. macOS asks to confirm
-- the last three, and once for permission to control the login window.
-- Settings (settings.luau): one switch per action.

local look = require("../lib/look")
local menubar = require("../lib/mullion/menubar")
local util = require("../lib/mullion/util")
local glass = require("../lib/mullion/glass")

-- Grouped like the macOS Apple menu: power state first, then session,
-- carrying macOS's standard keyboard shortcut hints.
local GROUPS = {
    {
        { option = "sleep", command = "session sleep", symbol = "moon.fill", title = "Sleep" },
        { option = "restart", command = "session restart", symbol = "arrow.clockwise", title = "Restart…" },
        { option = "shutdown", command = "session shutdown", symbol = "power", title = "Shut Down…" },
    },
    {
        { option = "lock", command = "session lock", symbol = "lock.fill", title = "Lock Screen", shortcut = "⌃⌘Q" },
        { option = "logout", command = "session logout", symbol = "rectangle.portrait.and.arrow.right", title = "Log Out…", shortcut = "⇧⌘Q" },
    },
}

local WIDTH = 196

function render(ctx: Context)
    if ctx.select("bar", "style", "vertical") and not menubar.shows(ctx, "power") then
        return ui.box{ w = 0, h = 0 }
    end
    return look.bar(ctx, {
        onClick = ui.popout,
        help = omniwm.l10n("Power"),
        look.barGlyph(ctx, { name = "power", size = look.controlGlyph * look.scale(ctx) * look.captionlessGlyph, weight = "semibold", color = look.controlTint }),
    })
end

function popout(ctx: Context)
    local rows = { w = WIDTH, gap = 0 }
    local groupsShown = 0
    for _, group in GROUPS do
        local added = 0
        for _, action in group do
            if util.setting(ctx, action.option, true) then
                if added == 0 and groupsShown > 0 then
                    rows[#rows + 1] = ui.stack{ w = WIDTH, h = glass.MENU.separatorH,
                        look.divider(ctx, WIDTH - 12) }
                end
                added += 1
                -- Horizontal spacers instead of all-sides pad so the 24 pt
                -- menu row keeps its full vertical height for 13 pt text.
                local inner = { gap = 8, grow = 1,
                    ui.stack{ w = 16, look.glyph{ name = action.symbol, size = 13, color = "foreground" } },
                    look.text{ text = omniwm.l10n(action.title), size = 13, weight = "medium", grow = 1,
                        color = "foreground" } }
                if action.shortcut then
                    inner[#inner + 1] = look.text{ text = action.shortcut, size = 13, weight = "medium",
                        color = "secondaryForeground" }
                end
                local row = { key = action.option, w = WIDTH, gap = 0, pad = 0, onClick = action.command,
                    ui.box{ w = 6, h = 1 }, ui.row(inner), ui.box{ w = 6, h = 1 } }
                rows[#rows + 1] = ui.row(glass.menuRow(ctx, row, action.option))
            end
        end
        if added > 0 then
            groupsShown += 1
        end
    end
    if #rows == 0 then
        rows[1] = ui.stack{ w = WIDTH, h = glass.MENU.rowH,
            look.text{ text = omniwm.l10n("No actions turned on"), size = 12, color = "secondaryForeground" } }
    end
    -- A macOS 27 menu (glass.MENU), matching the Hidden Bar menus.
    return look.panel(ctx, { pad = glass.MENU.pad, gap = 0, radius = glass.MENU.radius, ui.column(rows) })
end
