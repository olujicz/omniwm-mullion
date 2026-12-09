-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- The Batteries panel: the Mac's own battery (on Macs with one) and every
-- connected Bluetooth device that reports a level, AirPods per bud and case.
-- Shown by widgets/batteries (for "shell toggle batteries") and by the
-- controls pill's battery tiles, which open it next to the tile clicked.

local look = require("../look")
local battery = require("../battery")
local stats = require("../stats")
local power = require("./power")

local batteries = {}

local RING = 30 -- device rows
local HERO = 48 -- the Mac
local PERCENT = 48 -- room for "100%" and a charging bolt

-- Apple Batteries widget palette: vibrant green at normal charge (and while
-- charging), amber at <= 20%, red at <= 10%.
local function ringTint(level: number, charging: boolean): string
    return power.tint(level, charging) or "success"
end

-- A ring filled to the level, with the device's symbol inside.
local function ring(symbol: string, level: number, color: string, size: number)
    -- The ring stacks its centre at the leading edge: equal spacers on both
    -- sides centre the symbol, whatever its own width.
    return stats.gauge(level, size, color,
        ui.row{ w = size, h = size,
            ui.box{ grow = 1 },
            look.glyph{ name = symbol, size = size * 0.42, color = "secondaryForeground" },
            ui.box{ grow = 1 } })
end

local function percent(ctx, level: number, charging: boolean, color: string?, size: number, rounded: boolean?)
    local items = { gap = 2 }
    if charging then
        items[#items + 1] = look.glyph{ name = "bolt.fill", size = size * 0.8, color = "success" }
    end
    items[#items + 1] = look.text{ text = ctx.format.percent(level / 100), size = size, weight = "semibold",
        style = if rounded then "rounded" else nil,
        color = color }
    return ui.row(items)
end

local function row(ctx, device, inner: number)
    local ringColor = ringTint(device.level, device.charging)
    local labelColor = power.tint(device.level, device.charging)
    local text = inner - RING - PERCENT - 20
    local labels = { gap = 1, grow = 1, center = false,
        look.text{ text = device.name, size = 13, weight = "medium", maxWidth = text } }
    if device.detail then
        labels[#labels + 1] = look.text{ text = device.detail, size = 11, color = "secondaryForeground",
            maxWidth = text }
    end
    return ui.row{ w = inner, gap = 10,
        ring(device.symbol, device.level, ringColor, RING),
        ui.column(labels),
        percent(ctx, device.level, device.charging, labelColor, 13) }
end

-- How long the charge lasts (on battery) or takes (charging), from
-- OmniWM's power reading; nil when it does not say, or when fully charged
-- (macOS still reports 0 minutes left then).
local function timeLine(ctx, charging: boolean): string?
    local reading = ctx.data.power or {}
    if reading.charged then
        return nil
    end
    local label, minutes
    if charging and reading.full then
        label, minutes = omniwm.l10n("Time to Full"), reading.full
    elseif not charging and reading.remaining then
        label, minutes = omniwm.l10n("Time Remaining"), reading.remaining
    else
        return nil
    end
    return label .. " " .. omniwm.l10n("%lldh %lldm", minutes // 60, minutes % 60)
end

-- Health, cycles, temperature and power under the Mac, as small cells
-- like the stats in System Information: only what OmniWM reads on this
-- Mac (desktop Macs and some models report none of them). Health turns
-- amber under 80 % and red under 70 %, where macOS recommends service.
local function healthCells(ctx, width: number)
    local reading = ctx.data.power
    if not reading then
        return nil
    end
    local cells = {}
    local function cell(symbol: string, value: string, label: string, color: string?)
        cells[#cells + 1] = { symbol = symbol, value = value, label = label, color = color }
    end
    if reading.health then
        local health = reading.health
        cell("heart.fill", ctx.format.percent(health / 100), omniwm.l10n("Health"),
            if health < 70 then "error" elseif health < 80 then "warning" else nil)
    end
    if reading.cycles then
        cell("arrow.triangle.2.circlepath", ctx.format.number(reading.cycles, 0), omniwm.l10n("Cycles"))
    end
    if reading.temperature then
        cell("thermometer.medium", ctx.format.number(math.round(reading.temperature), 0) .. "°",
            omniwm.l10n("Temperature"), if reading.temperature >= 40 then "warning" else nil)
    end
    -- watts: what the battery takes (positive) or gives (negative); on the
    -- adapter without a reading, the adapter's own rating instead.
    if reading.watts and reading.watts ~= 0 then
        cell(if reading.watts > 0 then "bolt.fill" else "bolt", ctx.format.number(math.abs(reading.watts), 1) .. " W",
            if reading.watts > 0 then omniwm.l10n("Charging") else omniwm.l10n("Draw"))
    elseif reading.adapter and reading.source == "ac" then
        cell("powerplug.fill", ctx.format.number(reading.adapter, 0) .. " W", omniwm.l10n("Adapter"))
    end
    if reading.lowPower then
        cell("leaf.fill", omniwm.l10n("On"), omniwm.l10n("Low Power"), "warning")
    end
    if #cells == 0 then
        return nil
    end
    local gap = 6
    local function buildRow(slice)
        local cellWidth = math.floor((width - gap * (#slice - 1)) / #slice)
        local row = { w = width, gap = gap }
        for _, entry in slice do
            row[#row + 1] = ui.column{ w = cellWidth, gap = 2, pad = 6, radius = 10, fill = "foreground/0.05",
                look.glyph{ name = entry.symbol, size = 12, color = entry.color or "secondaryForeground" },
                look.text{ text = entry.value, size = 13, weight = "semibold", style = "rounded",
                    color = entry.color, maxWidth = cellWidth - 12 },
                look.text{ text = entry.label, size = 10, color = "secondaryForeground", maxWidth = cellWidth - 12 } }
        end
        return ui.row(row)
    end
    if #cells <= 3 then
        return buildRow(cells)
    end
    -- Split 4-5 metrics into two balanced rows so labels like "Temperature"
    -- and "Low Power" never truncate inside narrow cells.
    local split = math.ceil(#cells / 2)
    local first, second = {}, {}
    for index, entry in cells do
        if index <= split then
            first[#first + 1] = entry
        else
            second[#second + 1] = entry
        end
    end
    return ui.column{ w = width, gap = gap, center = false, buildRow(first), buildRow(second) }
end

-- The Mac on top, larger, with how long the charge lasts or takes.
local function hero(ctx, mac, width: number)
    local charging = mac.charging == true
    local ringColor = ringTint(mac.level, charging)
    local labelColor = power.tint(mac.level, charging)
    local textWidth = width - HERO - 38
    local lines = { gap = 2, grow = 1, center = false,
        look.sectionLabel(omniwm.l10n("This Mac"), textWidth),
        percent(ctx, mac.level, charging, labelColor, 22, true),
        look.text{ text = mac.status, size = 11, color = "secondaryForeground", maxWidth = textWidth } }
    local time = timeLine(ctx, charging)
    if time then
        lines[#lines + 1] = look.text{ text = time, size = 11, color = "secondaryForeground",
            maxWidth = textWidth }
    end
    return ui.row(look.pressable({ w = width, gap = 12, pad = 4, radius = 12,
        onClick = mac.settings, hover = look.controlHover,
        help = omniwm.l10n("Battery Settings…"),
        ring("laptopcomputer", mac.level, ringColor, HERO),
        ui.column(lines),
        look.glyph{ name = "chevron.right", size = 11, color = "secondaryForeground" } }, 0.98))
end

function batteries.panel(ctx)
    local width = look.panelWidth("system-stats")
    local function divider()
        return look.divider(ctx, width)
    end
    local props = { w = width + 28, gap = 10, scroll = true,
        look.panelTitle(omniwm.l10n("Batteries"), width),
        divider() }

    local mac = battery.model(ctx)
    if mac then
        props[#props + 1] = hero(ctx, mac, width)
        local health = healthCells(ctx, width)
        if health then
            props[#props + 1] = health
        end
    end

    local devices = power.devices(ctx)
    -- Without Bluetooth access OmniWM lists no devices: offer to ask.
    local bt = ctx.data.bluetooth
    if bt and bt.access == "notDetermined" then
        if mac then
            props[#props + 1] = divider()
        end
        props[#props + 1] = ui.row(look.pressable({ w = width, gap = 8, pad = 6, radius = 10,
            onClick = "bluetooth authorize", hover = look.controlHover,
            look.glyph{ name = "lock.fill", w = 15, h = 15, color = "accent" },
            look.text{ text = omniwm.l10n("Allow Bluetooth access to list devices"), size = 12,
                grow = 1, maxWidth = width - 35, lines = 2 } }, 0.98))
    end

    if #devices > 0 then
        if mac then
            props[#props + 1] = divider()
        end
        local list = { w = width, gap = 8, center = false }
        for _, device in devices do
            list[#list + 1] = row(ctx, device, width)
        end
        props[#props + 1] = ui.column(list)
    elseif not mac then
        props[#props + 1] = look.text{ text = omniwm.l10n("No connected device reports its battery."), size = 13,
            color = "secondaryForeground", maxWidth = width }
    end
    return look.panel(ctx, props)
end

return table.freeze(batteries)
