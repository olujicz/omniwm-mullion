-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
-- Copyright (C) 2026 olujicz
--
-- Modified by olujicz: 2026-12-11 to 2026-12-17.
-- OmniWM's Default system stats widget, with its model and its panel's
-- sections moved to lib/mullion/stats-model.luau and system-stats.luau, which
-- Control Center's System Stats detail uses too, and its button replaced by
-- an invisible anchor: Control Center opens the stats in place, and the Live
-- Activity's alerts open this panel beside themselves.

spanIslands = true
interval = 1

local look = require("../lib/look")
local statsModel = require("../lib/mullion/stats-model")
local systemStats = require("../lib/mullion/system-stats")

local function secondaryHasContent(bar: Bar): boolean
    if #bar.scratchpads > 0 then
        return true
    end
    for _, workspace in ipairs(bar.workspaces) do
        if not workspace.focused then
            return true
        end
    end
    return false
end

function render(ctx: Context)
    local bar = ctx.data.bar
    local style = bar.style
    if not style.statsButton or (bar.island ~= "all" and (bar.island == "secondary") ~= secondaryHasContent(bar)) then
        return ui.row {}
    end
    -- An invisible 1x1 anchor: no clicks or tooltip.
    return ui.stack { w = 1, h = 1, opacity = 0 }
end

-- The panel's sections (lib/mullion/system-stats.luau), top to bottom.
local SECTIONS = { "header", "metrics", "network", "battery", "details" }

function popout(ctx: Context)
    local m = statsModel.read(ctx)
    local width = look.panelWidth("system-stats")
    local props = { scroll = true }
    for _, kind in SECTIONS do
        props[#props + 1] = systemStats.section(ctx, kind, m, width)
    end
    return look.systemStatsPanel(ctx, props, m)
end
