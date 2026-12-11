--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Batteries panel (lib/mullion/batteries-panel.luau) for "shell toggle
-- batteries", such as from a keyboard shortcut. The bar slot draws nothing;
-- the controls pill opens the same panel next to its battery tiles.

local panel = require("../lib/mullion/batteries-panel")

function render(_ctx)
    return ui.box{ w = 1, h = 1 }
end

function popout(ctx)
    return panel.panel(ctx)
end
