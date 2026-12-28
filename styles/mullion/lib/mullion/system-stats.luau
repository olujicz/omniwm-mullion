-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
-- Copyright (C) 2026 olujicz
--
-- Modified by olujicz: 2026-12-08 to 2026-12-26. Based on the sections of
-- OmniWM's Default system stats widget (widgets/system-stats), changed to:
-- Mullion's unified macOS 27 System Stats popover: single smoky Liquid Glass sheet with hairline
-- dividers (stats.rows), the panels' round host badge, full-
-- width meters, network sparkline with colour key and stable tabular rates,
-- accurate "Not charging" battery status, and OmniWM 0.9.5's detail feeds
-- (stats-detail.luau): a bar per CPU core, the CPU time split, the memory
-- breakdown, disk speeds, fans and power.

local glass = require("./glass")
-- The finished look (glass.look): lib/look.luau requires this file, so
-- it cannot be required back.
local look = glass.look
local detail = require("./stats-detail")

local stats = {}

-- The network graph, and the strip above it for the peak's label.
local GRAPH, PEAK_H = 42, 15
-- Meters are the macOS 27 UI Kit's Small over-glass progress bar: 6 pt, on
-- the same empty track as the sliders (glass.emptyTrack).
local BAR_H = 6
local DOWN_COLOR, UP_COLOR = "accent", "secondaryForeground"

-- The per-core strip under the CPU meter, as in Activity Monitor's CPU
-- History: one bar per core, filled from the bottom.
local CORES_H = 16
local CORES_GAP = 2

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
        return string.find(model, word, 1, true) ~= nil or string.find(name, "%f[%w]" .. word .. "%f[%W]") ~= nil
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

local function header(ctx, m, width: number)
    -- Opens Activity Monitor, as the calendar's button opens Calendar.
    local monitor = look.headerButton("waveform.path.ecg", "notifications open com.apple.ActivityMonitor", {
        key = "stats-activity-monitor",
        help = "Open Activity Monitor",
        size = 12,
    })
    if not m.host then
        return ui.row {
            w = width,
            gap = 10,
            look.headline { text = "System", grow = 1, wrap = true, lines = 1 },
            monitor,
        }
    end
    return ui.row {
        w = width,
        gap = 10,
        look.badge(ctx, hostSymbol(m.host, ctx.data.battery ~= nil), false),
        ui.column {
            gap = 1,
            center = false,
            grow = 1,
            look.headline { text = m.host.name, wrap = true, lines = 1 },
            look.caption { text = m.host.chip .. " · Up " .. m.host.uptime, wrap = true, lines = 1 },
        },
        monitor,
    }
end

local function cores(ctx, values: { number }, width: number)
    local count = #values
    local bar = math.max((width - CORES_GAP * (count - 1)) / count, 1)
    local track = glass.emptyTrack(ctx)
    local row = { w = width, h = CORES_H, gap = CORES_GAP, decorative = true }
    for index, value in values do
        local fill = math.max(value * CORES_H, 1)
        row[index] = ui.stack {
            w = bar,
            h = CORES_H,
            radius = math.min(bar / 2, 2),
            fill = track,
            ui.box {
                align = "bottom",
                w = bar,
                h = fill,
                radius = math.min(bar / 2, 2),
                fill = if value >= 0.9 then "warning" else "accent",
            },
        }
    end
    return ui.row(row)
end

-- metric.color sets the bar's colour (the battery's); else it follows the load.
local function meter(ctx, metric, width: number)
    local title = {
        w = width,
        gap = 8,
        look.glyph { name = metric.symbol, w = 15, h = 15, color = "secondaryForeground" },
        look.rowTitle { text = metric.title, grow = 1 },
    }
    if metric.temperatureText then
        title[#title + 1] = look.text {
            text = metric.temperatureText,
            size = 12,
            style = "mono",
            color = if metric.hot then glass.statusText(ctx, "error") else glass.SECONDARY_TEXT,
        }
    end
    title[#title + 1] = look.rowTitle { text = metric.percent, style = "mono" }
    local barColor = if metric.color
        then metric.color
        elseif metric.hot or metric.pressure == "critical" then "error"
        elseif metric.warn or metric.pressure == "warning" then "warning"
        else "accent"
    local rows = {
        w = width,
        gap = 5,
        center = false,
        ui.row(title),
        ui.progress {
            value = metric.value or 0,
            w = width,
            h = BAR_H,
            radius = BAR_H / 2,
            fill = glass.emptyTrack(ctx),
            color = barColor,
        },
    }
    if metric.cores then
        rows[#rows + 1] = cores(ctx, metric.cores, width)
    end
    rows[#rows + 1] = look.caption { text = metric.detail, maxWidth = width, lines = 2 }
    -- One caption per line: a string, or a list (detail.memory's).
    local more = metric.more
    for _, text in (if type(more) == "table" then more elseif more then { more } else {}) :: { string } do
        rows[#rows + 1] = look.caption { text = text, maxWidth = width, lines = 2 }
    end
    return ui.column(rows)
end

local function line(symbol: string, label: string, value: string, width: number, color: string?)
    return ui.row {
        w = width,
        gap = 8,
        look.glyph { name = symbol, w = 15, h = 15, color = color or "secondaryForeground" },
        look.rowTitle { text = label, grow = 1 },
        look.rowTitle { text = value, style = "mono" },
    }
end

-- The widget's metrics with the detail feeds' lines added. Reading the feeds
-- here, in the popout, is what makes OmniWM sample them: only while the
-- panel is open.
local function detailed(ctx, m)
    local data = ctx.data
    local list = table.create(#m.metrics)
    for index, metric in m.metrics do
        local copy = table.clone(metric)
        if metric == m.cpu then
            copy.detail = detail.cpu(data.cpuDetail, ctx.format) or metric.detail
            copy.cores = detail.cores(data.cpuDetail)
        elseif metric == m.memory then
            copy.more = detail.memory(data.memoryDetail, ctx.format)
        elseif metric == m.disk then
            copy.more = detail.disk(data.diskActivity, ctx.format)
        end
        list[index] = copy
    end
    return list
end

local function metrics(ctx, m, width: number)
    local rows = { w = width, gap = glass.PANEL_GAP, center = false }
    for _, metric in detailed(ctx, m) do
        rows[#rows + 1] = meter(ctx, metric, width)
    end
    local sensors = ctx.data.sensors
    local fans = detail.fans(sensors, ctx.format)
    if fans then
        rows[#rows + 1] = line("fan", "Fans", fans, width)
    end
    local power = detail.power(sensors, ctx.format)
    if power then
        rows[#rows + 1] = line("bolt", "Power", power, width)
    end
    return ui.column(rows)
end

local function network(ctx, m, width: number)
    local rates = ctx.data.network
    local graph = { w = width, h = GRAPH + PEAK_H }
    if m.network.graph then
        local down, up = m.network.graph(width, GRAPH)
        local hairline = look.hairlineFor(ctx)
        graph[#graph + 1] =
            ui.box { align = "top", dy = PEAK_H, w = width, h = hairline, fill = "foreground/0.06", decorative = true }
        graph[#graph + 1] =
            ui.box { align = "bottom", w = width, h = hairline, fill = glass.panelSeparator(ctx), decorative = true }
        if down then
            graph[#graph + 1] = ui.path {
                align = "bottom",
                d = down .. string.format(" L%.2f %.2f L0 %.2f Z", width, GRAPH, GRAPH),
                w = width,
                h = GRAPH,
                fill = DOWN_COLOR .. "/0.12",
            }
        end
        if up then
            graph[#graph + 1] =
                ui.path { align = "bottom", d = up, w = width, h = GRAPH, border = UP_COLOR, borderWidth = 1.5 }
        end
        if down then
            graph[#graph + 1] =
                ui.path { align = "bottom", d = down, w = width, h = GRAPH, border = DOWN_COLOR, borderWidth = 1.5 }
        end
        graph[#graph + 1] = look.text {
            align = "topLeading",
            text = detail.rate(ctx.format, m.network.peak),
            size = 10,
            style = "mono",
            color = glass.SECONDARY_TEXT,
            decorative = true,
        }
    else
        graph[#graph + 1] = look.caption { text = "Collecting data…" }
    end
    return ui.column {
        w = width,
        gap = 7,
        center = false,
        ui.row {
            w = width,
            gap = 6,
            look.sectionLabel("Network", nil, 1),
            ui.row {
                gap = 4,
                center = true,
                ui.box { w = 10, h = 2, radius = 1, fill = DOWN_COLOR },
                look.caption { text = "Down" },
                ui.box { w = 4, h = 1 },
                ui.box { w = 10, h = 2, radius = 1, fill = UP_COLOR },
                look.caption { text = "Up" },
            },
        },
        ui.stack(graph),
        line("arrow.down", "Download", detail.rate(ctx.format, rates and rates.down), width, DOWN_COLOR),
        line("arrow.up", "Upload", detail.rate(ctx.format, rates and rates.up), width, UP_COLOR),
        line("arrow.up.arrow.down", "Total", m.network.total, width),
    }
end

local function battery(ctx, m, width: number)
    local level = m.battery
    local status = level.status
    if not level.charging then
        local power = ctx.data.power
        if power and power.source == "ac" and not power.charged then
            status = "Not charging"
        end
    end
    return meter(ctx, {
        symbol = level.symbol,
        title = "Battery",
        percent = level.percent,
        value = level.level,
        color = if level.charging
            then "success"
            elseif level.level <= 0.10 then "error"
            elseif level.low then "warning"
            else "success",
        detail = status,
    }, width)
end

local function details(m, width: number)
    if not m.host then
        return look.note("Loading…", width)
    end
    local rows = {
        w = width,
        gap = 2,
        center = false,
        look.caption { text = m.host.model .. " · " .. m.host.os, maxWidth = width, lines = 2 },
    }
    for _, display in m.displays do
        rows[#rows + 1] = look.caption { text = display, maxWidth = width }
    end
    return ui.column(rows)
end

local function section(ctx, kind: string, m, width: number)
    if kind == "header" then
        return header(ctx, m, width)
    elseif kind == "metrics" then
        return metrics(ctx, m, width)
    elseif kind == "network" and m.network then
        return network(ctx, m, width)
    elseif kind == "battery" and m.battery then
        return battery(ctx, m, width)
    elseif kind == "details" then
        return details(m, width)
    end
    return nil
end

-- The sections, top to bottom.
local SECTIONS = { "header", "metrics", "network", "battery", "details" }

-- Adds the sections, with a hairline between them, to `rows` and returns it:
-- the whole panel's content, and Control Center's System Stats detail.
function stats.addRows(ctx, rows: { [any]: any }, m, width: number): { [any]: any }
    for _, kind in SECTIONS do
        local node = section(ctx, kind, m, width)
        if node then
            if #rows > 0 then
                rows[#rows + 1] = look.divider(ctx, width)
            end
            rows[#rows + 1] = node
        end
    end
    return rows
end

return table.freeze(stats)
