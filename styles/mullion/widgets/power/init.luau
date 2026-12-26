--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Power menu: Lock Screen, Sleep, Log Out, Restart, Shut Down (OmniWM's
-- "session ..." commands; the destructive ones still ask macOS to confirm).
-- Shows as the helper's Power tile choice says (lib/mullion/menubar.luau).
-- Settings (settings.luau): one switch per action.

-- Timed redraws at most once a minute: see vars.read (lib/mullion/vars.luau).
interval = 60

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
        {
            option = "lock",
            command = "session lock",
            symbol = "lock.fill",
            title = "Lock Screen",
            shortcut = "⌃⌘Q",
        },
        {
            option = "logout",
            command = "session logout",
            symbol = "rectangle.portrait.and.arrow.right",
            title = "Log Out…",
            shortcut = "⇧⌘Q",
        },
    },
}

local WIDTH = 196

function render(ctx: Context)
    if not menubar.shows(ctx, "power") then
        -- No room, so no gap under the clock; "shell toggle power" opens the
        -- menu at the screen's top-right corner, under the menu bar's own.
        return ui.box { w = 0, h = 0 }
    end
    return look.bar(ctx, {
        onClick = ui.popout,
        help = "Open Power menu",
        look.barGlyph(ctx, {
            name = "power",
            size = look.controlGlyph * look.scale(ctx) * look.captionlessGlyph,
            weight = "semibold",
            color = look.idleSymbol(ctx),
        }),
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
                    rows[#rows + 1] = glass.menuSeparator(WIDTH)
                end
                added += 1
                -- Horizontal spacers instead of all-sides pad so the 24 pt
                -- menu row keeps its full vertical height for 13 pt text.
                local menu = glass.MENU
                local inner = {
                    gap = menu.symbolGap,
                    grow = 1,
                    ui.stack { w = menu.symbolW, look.glyph { name = action.symbol, size = 12, color = "foreground" } },
                    look.rowTitle { text = action.title, grow = 1, color = "foreground" },
                }
                if action.shortcut then
                    inner[#inner + 1] = glass.menuShortcut(action.shortcut)
                end
                local row = {
                    key = action.option,
                    w = WIDTH,
                    gap = 0,
                    pad = 0,
                    onClick = action.command,
                    ui.box { w = menu.inset, h = 1 },
                    ui.row(inner),
                    ui.box { w = menu.inset, h = 1 },
                }
                rows[#rows + 1] = ui.row(glass.menuRow(ctx, row, action.option))
            end
        end
        if added > 0 then
            groupsShown += 1
        end
    end
    if #rows == 0 then
        rows[1] = ui.stack {
            w = WIDTH,
            h = glass.MENU.rowH,
            look.text { text = "No actions turned on", size = 12, color = "secondaryForeground" },
        }
    end
    -- A macOS 27 menu (glass.MENU), matching the Hidden Bar menus.
    return glass.menuPanel(ctx, { ui.column(rows) })
end
