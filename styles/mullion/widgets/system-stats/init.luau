-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
-- Copyright (C) 2026 olujicz
--
-- Modified by olujicz: 2026-12-11 to 2026-12-17.
-- OmniWM's Default system stats widget, with its model and its panel's
-- sections moved to lib/mullion/stats-model.luau and system-stats.luau, which
-- Control Center's System Stats detail uses too, and its button always
-- hidden (lib/look.luau, systemStatsButton): Control Center opens the stats
-- in place, and the Live Activity's alerts open this panel.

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
        return ui.row{}
    end
    local behaviour = { onClick = ui.popout, help = "Show system stats" }
    local glyph = { name = "gauge.with.needle", size = look.px(ctx, "symbol") }
    local frame = look.systemStatsButton and look.systemStatsButton(ctx, glyph)
    -- Mullion's frame is an invisible 1x1 anchor: no clicks or tooltip.
    if frame then
        return ui.stack(frame)
    end
    local button
    if frame then
        frame[1] = look.glyph(glyph)
        button = ui.stack(frame)
    else
        local props = table.clone(behaviour)
        props[1] = look.barGlyph(ctx, glyph)
        button = look.bar(ctx, props)
    end
    for key, value in behaviour do
        button[key] = value
    end
    return button
end

-- The panel's sections (lib/mullion/system-stats.luau), top to bottom.
local SECTIONS = { "header", "metrics", "network", "battery", "details" }

function popout(ctx: Context)
    local m = statsModel.read(look, ctx)
    local width = look.panelWidth("system-stats")
    local props = { w = width + 32, pad = 16, gap = 12, scroll = true }
    for _, kind in SECTIONS do
        props[#props + 1] = systemStats.section(look, ctx, kind, m, width)
    end
    return look.systemStatsPanel(ctx, props, m)
end
