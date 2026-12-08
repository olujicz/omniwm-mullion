-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Power button: a glass tile at the end of the bar whose panel locks the
-- screen, sleeps, logs out, restarts or shuts down. macOS asks to confirm
-- the last three, and once for permission to control the login window.
-- Settings (settings.luau): one switch per action.

local look = require("../lib/look")
local menubar = require("../lib/mullion/menubar")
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

local function enabled(ctx, option: string): boolean
    return (ctx.data.settings or {})[option] ~= false
end

function render(ctx: Context)
    if ctx.select("bar", "style", "vertical") and not menubar.shows(ctx, "power") then
        return ui.box{ w = 0, h = 0 }
    end
    return look.bar(ctx, {
        onClick = ui.popout,
        help = omniwm.l10n("Power"),
        look.barGlyph(ctx, { name = "power", size = look.controlGlyph * look.scale(ctx) * 1.3, weight = "semibold", color = look.controlTint }),
    })
end

function popout(ctx: Context)
    local rows = { w = WIDTH, gap = 0 }
    local groupsShown = 0
    for _, group in GROUPS do
        local added = 0
        for _, action in group do
            if enabled(ctx, action.option) then
                if added == 0 and groupsShown > 0 then
                    rows[#rows + 1] = ui.stack{ w = WIDTH, h = glass.MENU.separatorH,
                        look.divider(ctx, WIDTH - 12) }
                end
                added += 1
                local row = { key = action.option, w = WIDTH, gap = 8, pad = 6, onClick = action.command,
                    ui.stack{ w = 16, look.glyph{ name = action.symbol, size = 13, color = "foreground" } },
                    look.text{ text = omniwm.l10n(action.title), size = 13, weight = "medium", grow = 1,
                        color = "foreground" } }
                if action.shortcut then
                    row[#row + 1] = look.text{ text = action.shortcut, size = 13, weight = "medium",
                        color = "secondaryForeground" }
                end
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
