--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Footer action rows that look.panel sets off with a hairline, by element.
-- Weak keys: entries go with the render that made them.
return table.freeze({
    -- Footer action rows (lib/actions.luau), so a panel can draw one line
    -- above a run of them, like the settings rows of macOS panels.
    actions = setmetatable({}, { __mode = "k" }) :: { [any]: number },
})
