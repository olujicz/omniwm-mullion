--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- The Batteries panel: the Mac's own battery (on Macs with one) and every
-- connected Bluetooth device that reports a level, AirPods per bud and case.
-- Shown by the controls pill's battery tiles, next to the tile clicked.

local look = require("../look")
local battery = require("../battery")
local power = require("./power")
local gauges = require("./gauges")
local glass = require("./glass")
local parts = require("./parts")
local demo = require("./vars").demo

local batteries = {}

local RING = 26 -- device rows, the size of other rows' badges
local HERO = 48 -- the Mac

-- Apple Batteries widget palette: vibrant green at normal charge (and while
-- charging), amber at <= 20%, red at <= 10%.
local function ringTint(level: number, charging: boolean): string
    return power.tint(level, charging) or "success"
end

-- The percentage's colour: the ring's when low, readable as text on light glass.
local function levelText(ctx: Context, level: number, charging: boolean): string?
    local tint = power.tint(level, charging)
    return if tint then glass.statusText(ctx, tint) else nil
end

-- A ring filled to the level, with the device's symbol inside.
local function ring(ctx: Context, symbol: string, level: number, color: string, size: number)
    return gauges.closed(ctx, {
        size = size,
        fraction = level / 100,
        color = color,
        center = look.glyph { name = symbol, size = size * 0.42, color = "secondaryForeground" },
    })
end

local function percent(ctx: Context, level: number, charging: boolean, color: string?, size: number, rounded: boolean?)
    local items = { gap = 2 }
    if charging then
        items[#items + 1] = look.glyph { name = "bolt.fill", size = size * 0.8, color = "success" }
    end
    items[#items + 1] = look.text {
        text = ctx.format.percent(level / 100),
        size = size,
        weight = "semibold",
        style = if rounded then "rounded" else nil,
        color = color,
    }
    return ui.row(items)
end

local function row(ctx: Context, device: any, inner: number)
    local ringColor = ringTint(device.level, device.charging)
    local labelColor = levelText(ctx, device.level, device.charging)
    -- The name gets all the room the percentage (and bolt) leaves.
    local label = ctx.format.percent(device.level / 100)
    local percentW = glass.textWidth(ctx, label, 13, "semibold") + (if device.charging then 13 * 0.8 + 2 else 0)
    return look.listRow(ctx, {
        w = inner,
        badge = ring(ctx, device.symbol, device.level, ringColor, RING),
        title = demo.device(ctx, device.name),
        subtitle = device.detail,
        trailing = { percent(ctx, device.level, device.charging, labelColor, 13, true) },
        reserve = percentW + 10,
    })
end

-- How long the charge lasts (on battery) or takes (charging), from
-- OmniWM's power reading; nil when it does not say, or when fully charged
-- (macOS still reports 0 minutes left then).
local function timeLine(ctx: Context, charging: boolean): string?
    local reading: any = ctx.data.power or {}
    if reading.charged then
        return nil
    end
    local label, minutes
    if charging and reading.full then
        label, minutes = "Time to Full", reading.full
    elseif not charging and reading.remaining then
        label, minutes = "Time Remaining", reading.remaining
    else
        return nil
    end
    return label .. " " .. power.duration(minutes)
end

-- Health, cycles, temperature and power under the Mac, as small cells
-- like the stats in System Information: only what OmniWM reads on this
-- Mac (desktop Macs and some models report none of them). Health turns
-- amber under 80 % and red under 70 %, where macOS recommends service.
local function healthCells(ctx: Context, width: number): Element?
    local reading = ctx.data.power
    if not reading then
        return nil
    end
    local cells = {}
    local function cell(symbol: string, value: string, label: string, color: string?)
        cells[#cells + 1] = {
            symbol = symbol,
            value = value,
            label = label,
            color = if color then glass.statusText(ctx, color) else nil,
        }
    end
    if reading.health then
        local health = reading.health
        cell(
            "heart.fill",
            ctx.format.percent(health / 100),
            "Health",
            if health < 70 then "error" elseif health < 80 then "warning" else nil
        )
    end
    if reading.cycles then
        cell("arrow.triangle.2.circlepath", ctx.format.number(reading.cycles, 0), "Cycles")
    end
    if reading.temperature then
        cell(
            "thermometer.medium",
            ctx.format.number(math.round(reading.temperature), 0) .. "°",
            "Temperature",
            if reading.temperature >= 40 then "warning" else nil
        )
    end
    -- watts: what the battery takes (positive) or gives (negative); on the
    -- adapter without a reading, the adapter's own rating instead.
    if reading.watts and reading.watts ~= 0 then
        cell(
            if reading.watts > 0 then "bolt.fill" else "bolt",
            ctx.format.number(math.abs(reading.watts), 1) .. " W",
            if reading.watts > 0 then "Charging" else "Draw"
        )
    elseif reading.adapter and reading.source == "ac" then
        cell("powerplug.fill", ctx.format.number(reading.adapter, 0) .. " W", "Adapter")
    end
    if reading.lowPower then
        cell("leaf.fill", "On", "Low Power", "warning")
    end
    if #cells == 0 then
        return nil
    end
    local gap = 6
    local function buildRow(slice: { any }): Element
        local cellWidth = (width - gap * (#slice - 1)) / #slice
        local cellRow = { w = width, gap = gap }
        for _, entry in slice do
            cellRow[#cellRow + 1] = ui.column(glass.card(ctx, {
                w = cellWidth,
                gap = 2,
                pad = 6,
                look.glyph { name = entry.symbol, size = 12, color = entry.color or "secondaryForeground" },
                look.text {
                    text = entry.value,
                    size = 13,
                    weight = "semibold",
                    style = "rounded",
                    color = entry.color,
                    maxWidth = cellWidth - 12,
                },
                look.text {
                    text = entry.label,
                    size = 10,
                    weight = "medium",
                    color = "secondaryForeground",
                    maxWidth = cellWidth - 12,
                },
            }))
        end
        return ui.row(cellRow)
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
    return ui.column { w = width, gap = gap, center = false, buildRow(first), buildRow(second) }
end

-- The Mac on top, larger, with how long the charge lasts or takes.
local function hero(ctx: Context, mac: any, width: number)
    local charging = mac.charging == true
    local ringColor = ringTint(mac.level, charging)
    local labelColor = levelText(ctx, mac.level, charging)
    local textWidth = width - HERO - 44
    local lines = {
        gap = 2,
        grow = 1,
        center = false,
        look.sectionLabel("This Mac", textWidth),
        percent(ctx, mac.level, charging, labelColor, 22, true),
        look.caption { text = mac.status, maxWidth = textWidth },
    }
    local time = timeLine(ctx, charging)
    if time then
        lines[#lines + 1] = look.caption { text = time, maxWidth = textWidth }
    end
    return glass.bleed(
        look.pressable({
            gap = 12,
            pad = glass.ROW_BLEED,
            radius = glass.RADIUS.row,
            onClick = mac.settings,
            hover = look.hover,
            help = "Open Battery Settings",
            ring(ctx, "laptopcomputer", mac.level, ringColor, HERO),
            ui.column(lines),
            look.chevron(),
        }, glass.PRESS_ROW),
        width
    )
end

function batteries.panel(ctx: Context)
    local width = look.panelWidth("batteries")
    local props = {
        w = look.panelOuter(width),
        gap = glass.PANEL_GAP,
        scroll = true,
        look.panelTitle("Batteries", width),
        look.divider(ctx, width),
    }

    local mac = battery.model(ctx :: any)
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
    local btPrompt = bt ~= nil and bt.access == "notDetermined"
    if btPrompt then
        if mac then
            props[#props + 1] = look.divider(ctx, width)
        end
        local access = parts.ACTIONS.bluetoothAccess
        props[#props + 1] = look.promptRow(access.text, access.command, width)
    end

    if #devices > 0 then
        if mac or btPrompt then
            props[#props + 1] = look.divider(ctx, width)
        end
        local list = { w = width, gap = glass.ROWS_GAP, center = false }
        for _, device in devices do
            list[#list + 1] = row(ctx, device, width)
        end
        props[#props + 1] = ui.column(list)
    elseif not mac and not btPrompt then
        props[#props + 1] = look.note("No connected device reports its battery.", width, 2)
    end
    return look.panel(ctx, props)
end

return table.freeze(batteries)
