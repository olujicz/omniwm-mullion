-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
-- Copyright (C) 2026 olujicz
--
-- Modified by olujicz: 2026-12-08 to 2026-12-10. Based on the sections of
-- OmniWM's Default system stats widget (widgets/system-stats), changed to:
-- Mullion's unified macOS 27 System Stats popover, through OmniWM's
-- look.systemStatsSection hook: single smoky Liquid Glass sheet with hairline
-- dividers (added in look.systemStatsPanel), 28×28 circular host badge, full-
-- width meters, network sparkline with colour key and stable tabular rates,
-- and accurate "Not charging" battery status.

local glass = require("./glass")

local stats = {}

local GRAPH = 42
-- Meters are the macOS 27 UI Kit's Small over-glass progress bar: 6 pt, on
-- the same empty track as the sliders (glass.emptyTrack).
local BAR_H = 6
local DOWN_COLOR, UP_COLOR = "accent", "secondaryForeground"

local function speed(ctx, rate: number?): string
    local bytes: number = rate or 0
    if bytes <= 0 then
        return "0 KB/s"
    elseif bytes < 1000 then
        return "< 1 KB/s"
    end
    return ctx.format.bytes(bytes, "file") .. "/s"
end

local function hostSymbol(host, hasBattery: boolean?): string
    -- A battery means a laptop. Older model identifiers ("Macmini9,1",
    -- "MacBookPro18,3") name the product; Apple Silicon ones ("Mac16,10") do
    -- not, so then match whole words in the host's friendly name, never parts
    -- of words ("Dominik" is not a "mini", "Projector" is not a "Pro").
    if hasBattery then
        return "laptopcomputer"
    end
    local model = string.lower(host.model or "")
    local name = " " .. string.lower(host.name or "") .. " "
    local function says(word: string): boolean
        return string.find(model, word, 1, true) ~= nil
            or string.find(name, "%f[%w]" .. word .. "%f[%W]") ~= nil
    end
    if says("mini") then
        return "macmini"
    elseif says("studio") then
        return "macstudio"
    elseif says("macbook") then
        return "laptopcomputer"
    elseif says("pro") then
        return "macpro.gen3"
    end
    return "desktopcomputer"
end

local function header(look, ctx, m, width: number)
    if not m.host then
        return look.panelTitle("System", width)
    end
    return ui.row{ w = width, gap = 10,
        ui.stack{ w = 28, h = 28, radius = 14, fill = "foreground/0.12",
            look.glyph{ name = hostSymbol(m.host, ctx.data.battery ~= nil), w = 14, h = 14, color = "foreground/0.85" } },
        ui.column{ gap = 1, center = false, grow = 1,
            look.text{ text = m.host.name, size = 13, weight = "semibold", maxWidth = width - 116 },
            look.text{ text = m.host.chip, size = 11, color = "secondaryForeground", maxWidth = width - 116 } },
        look.text{ text = m.host.uptime, size = 11, color = "secondaryForeground", maxWidth = 68 } }
end

local function meter(look, ctx, metric, width: number)
    local title = { w = width, gap = 8,
        look.glyph{ name = metric.symbol, w = 15, h = 15, color = "secondaryForeground" },
        look.text{ text = metric.title, size = 13, grow = 1 } }
    if metric.temperatureText then
        title[#title + 1] = look.text{ text = metric.temperatureText, size = 12, style = "mono",
            color = if metric.hot then "error" else "secondaryForeground" }
    end
    title[#title + 1] = look.text{ text = metric.percent, size = 13, weight = "medium", style = "mono" }
    local barColor = if metric.hot or metric.pressure == "critical" then "error"
        elseif metric.warn or metric.pressure == "warning" then "warning"
        else "accent"
    return ui.column{ w = width, gap = 5, center = false,
        ui.row(title),
        ui.progress{ value = metric.value or 0, w = width, h = BAR_H, radius = BAR_H / 2, fill = glass.emptyTrack(ctx),
            color = barColor },
        look.text{ text = metric.detail, size = 11, color = "secondaryForeground", maxWidth = width, lines = 2 } }
end

local function metrics(look, ctx, m, width: number)
    local rows = { w = width, gap = 10, center = false }
    for _, metric in m.metrics do
        rows[#rows + 1] = meter(look, ctx, metric, width)
    end
    return ui.column(rows)
end

local function line(look, symbol: string, label: string, value: string, width: number, color: string?)
    return ui.row{ w = width, gap = 8,
        look.glyph{ name = symbol, w = 15, h = 15, color = color or "secondaryForeground" },
        look.text{ text = label, size = 13, grow = 1 },
        look.text{ text = value, size = 12, weight = "medium", style = "mono" } }
end

local function network(look, ctx, m, width: number)
    local rates = ctx.data.network
    local graph = { w = width, h = GRAPH }
    if m.network.graph then
        local down, up = m.network.graph(width, GRAPH)
        local hairline = look.hairlineFor(ctx)
        graph[#graph + 1] = ui.box{ align = "top", w = width, h = hairline, fill = "foreground/0.06", decorative = true }
        graph[#graph + 1] = ui.box{ align = "bottom", w = width, h = hairline, fill = look.separator, decorative = true }
        if down then
            graph[#graph + 1] = ui.path{ d = down .. string.format(" L%.2f %.2f L0 %.2f Z", width, GRAPH, GRAPH),
                w = width, h = GRAPH, fill = DOWN_COLOR .. "/0.12" }
        end
        if up then
            graph[#graph + 1] = ui.path{ d = up, w = width, h = GRAPH, border = UP_COLOR, borderWidth = 1.5 }
        end
        if down then
            graph[#graph + 1] = ui.path{ d = down, w = width, h = GRAPH, border = DOWN_COLOR, borderWidth = 1.5 }
        end
        if m.network.peak then
            graph[#graph + 1] = look.text{ align = "topLeading", dy = 2, text = speed(ctx, m.network.peak), size = 10,
                style = "mono", color = "secondaryForeground/0.72", decorative = true }
        end
    else
        graph[#graph + 1] = look.text{ text = "Collecting data…", size = 11, color = "secondaryForeground" }
    end
    return ui.column{ w = width, gap = 7, center = false,
        ui.row{ w = width, gap = 6,
            look.sectionLabel("Network", nil, 1),
            ui.row{ gap = 4, center = true,
                ui.box{ w = 10, h = 2, radius = 1, fill = DOWN_COLOR },
                look.text{ text = "Down", size = 11, color = "secondaryForeground" },
                ui.box{ w = 4, h = 1 },
                ui.box{ w = 10, h = 2, radius = 1, fill = UP_COLOR },
                look.text{ text = "Up", size = 11, color = "secondaryForeground" } } },
        ui.stack(graph),
        line(look, "arrow.down", "Download", speed(ctx, rates and rates.down), width, DOWN_COLOR),
        line(look, "arrow.up", "Upload", speed(ctx, rates and rates.up), width, UP_COLOR),
        line(look, "arrow.up.arrow.down", "Total", m.network.total, width) }
end

local function battery(look, ctx, m, width: number)
    local level = m.battery
    local status = level.status
    if not level.charging then
        local power = ctx.data.power
        if power and power.source == "ac" and not power.charged then
            status = "Not charging"
        end
    end
    return ui.column{ w = width, gap = 5, center = false,
        ui.row{ w = width, gap = 8,
            look.glyph{ name = level.symbol, w = 15, h = 15, color = "secondaryForeground" },
            look.text{ text = "Battery", size = 13, grow = 1 },
            look.text{ text = level.percent, size = 13, weight = "medium", style = "mono" } },
        ui.progress{ value = level.level, w = width, h = BAR_H, radius = BAR_H / 2, fill = glass.emptyTrack(ctx),
            color = if level.charging then "success" elseif level.level <= 0.10 then "error"
                elseif level.low then "warning" else "success" },
        look.text{ text = status, size = 11, color = "secondaryForeground", maxWidth = width } }
end

local function details(look, m, width: number)
    if not m.host then
        return look.text{ text = "Loading…", size = 13, color = "secondaryForeground" }
    end
    local rows = { w = width, gap = 2, center = false,
        look.text{ text = m.host.model .. " · " .. m.host.os, size = 11, color = "secondaryForeground",
            maxWidth = width, lines = 2 } }
    for _, display in m.displays do
        rows[#rows + 1] = look.text{ text = display, size = 11, color = "secondaryForeground", maxWidth = width }
    end
    return ui.column(rows)
end

-- The hook: a unified hairline-panel section for every kind.
function stats.section(look, ctx, kind: string, m, width: number)
    if kind == "header" then
        return header(look, ctx, m, width)
    elseif kind == "metrics" then
        return metrics(look, ctx, m, width)
    elseif kind == "network" and m.network then
        return network(look, ctx, m, width)
    elseif kind == "battery" and m.battery then
        return battery(look, ctx, m, width)
    elseif kind == "details" then
        return details(look, m, width)
    end
    return nil
end

return table.freeze(stats)
