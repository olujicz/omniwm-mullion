-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Elements that look.panel treats specially, by element. Weak keys: entries
-- go with the render that made them.
return table.freeze({
    -- A section's hairline wrapper, mapped to the section without it
    -- (look.group), so a panel can drop the line above its first section.
    sections = setmetatable({}, { __mode = "k" }),
    -- Footer action rows (lib/actions.luau), so a panel can draw one line
    -- above a run of them, like the settings rows of macOS panels.
    actions = setmetatable({}, { __mode = "k" }),
})
