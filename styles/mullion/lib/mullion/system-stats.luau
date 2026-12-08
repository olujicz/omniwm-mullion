-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
-- Copyright (C) 2026 olujicz
--
-- Mullion's changes to OmniWM's system stats panel, through the Default
-- widget's look.systemStatsSection hook instead of a copy of the widget.
-- The network section is OmniWM's, with local changes:
-- * a key for the graph (blue line = download, grey line = upload), and the
--   Download and Upload arrows in the same colours;
-- * rates never drop to bytes, so Download and Upload always share a unit
--   (KB/s or larger) instead of mixing "0 bytes/s" with "1 KB/s".
-- The battery section says "Not charging" on the adapter without charging
-- (Optimized Charging holding the level, say), where OmniWM shows "…".

local stats = {}

local GRAPH = 40
local DOWN_COLOR, UP_COLOR = "accent", "secondaryForeground"

local function speed(ctx, rate: number?): string
    local bytes: number = rate or 0
    if bytes <= 0 then
        return omniwm.l10n("0 KB/s")
    elseif bytes < 1000 then
        return omniwm.l10n("< 1 KB/s")
    end
    return ctx.format.bytes(bytes, "file") .. "/s"
end

local function line(look, symbol: string, label: string, value: string, inner: number, color: string?)
    return ui.row{ w = inner, gap = 8,
        look.glyph{ name = symbol, w = 16, h = 16, color = color or "secondaryForeground" },
        look.text{ text = label, size = 13, grow = 1 },
        look.text{ text = value, size = 13, weight = "medium" } }
end

local function network(look, ctx, m, width: number)
    local inner = width - 24
    local rates = ctx.data.network
    local graph = { w = inner, h = GRAPH }
    if m.network.graph then
        local down, up = m.network.graph(inner, GRAPH)
        graph[#graph + 1] = ui.path{ d = up, w = inner, h = GRAPH, border = UP_COLOR, borderWidth = 1.5 }
        graph[#graph + 1] = ui.path{ d = down, w = inner, h = GRAPH, border = DOWN_COLOR, borderWidth = 1.5 }
    else
        graph[#graph + 1] = look.text{ text = omniwm.l10n("Collecting data…"), size = 11, color = "secondaryForeground" }
    end
    return look.group{ w = width, gap = 8,
        ui.row{ w = inner, gap = 8,
            look.glyph{ name = "network", w = 16, h = 16, color = "secondaryForeground" },
            look.text{ text = omniwm.l10n("Network"), size = 13, weight = "semibold", grow = 1 },
            ui.row{ gap = 4, center = true,
                ui.box{ w = 10, h = 2, radius = 1, fill = DOWN_COLOR },
                look.text{ text = omniwm.l10n("Down"), size = 11, color = "secondaryForeground" },
                ui.box{ w = 4, h = 1 },
                ui.box{ w = 10, h = 2, radius = 1, fill = UP_COLOR },
                look.text{ text = omniwm.l10n("Up"), size = 11, color = "secondaryForeground" } } },
        ui.stack(graph),
        line(look, "arrow.down", omniwm.l10n("Download"), speed(ctx, rates and rates.down), inner, DOWN_COLOR),
        line(look, "arrow.up", omniwm.l10n("Upload"), speed(ctx, rates and rates.up), inner, UP_COLOR),
        line(look, "arrow.up.arrow.down", omniwm.l10n("Total"), m.network.total, inner) }
end

-- The hook: a section for `kind`, or nil to keep OmniWM's.
function stats.section(look, ctx, kind: string, m, width: number)
    if kind == "network" and m.network then
        return network(look, ctx, m, width)
    end
    if kind == "battery" and m.battery and not m.battery.charging then
        local power = ctx.data.power
        if power and power.source == "ac" and not power.charged then
            m.battery.status = omniwm.l10n("Not charging")
        end
    end
    return nil
end

return table.freeze(stats)
