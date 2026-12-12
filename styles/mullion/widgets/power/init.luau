--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Power panel (lib/mullion/power-menu.luau) for "shell toggle power", such as
-- from a keyboard shortcut. The bar slot draws nothing; the Utilities capsule
-- (widgets/utilities) opens the same menu directly next to its Power tile.
-- Settings (settings.luau): one switch per action.

local look = require("../lib/look")
local powerMenu = require("../lib/mullion/power-menu")

function render(_ctx: Context)
    return ui.box{ w = 1, h = 1 }
end

function popout(ctx: Context)
    return powerMenu.panel(look, ctx)
end
