--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Power button: a glass tile at the end of the bar whose panel locks the
-- screen, sleeps, logs out, restarts or shuts down. macOS asks to confirm
-- the last three, and once for permission to control the login window.
-- Settings (settings.luau): one switch per action.

local look = require("../lib/look")
local menubar = require("../lib/mullion/menubar")
local powerMenu = require("../lib/mullion/power-menu")

function render(ctx: Context)
    if not menubar.shows(ctx, "power") then
        return ui.box{ w = 0, h = 0 }
    end
    return look.bar(ctx, {
        onClick = ui.popout,
        help = "Power",
        look.barGlyph(ctx, { name = "power", size = look.controlGlyph * look.scale(ctx) * look.captionlessGlyph, weight = "semibold", color = look.controlTint }),
    })
end

function popout(ctx: Context)
    return powerMenu.panel(look, ctx)
end
