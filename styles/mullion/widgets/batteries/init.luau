-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Batteries panel: the Mac's own battery (on Macs with one) and every
-- connected Bluetooth device that reports a level, AirPods per bud and case.
-- The bar slot draws nothing; the controls pill opens the panel with
-- "shell toggle batteries" (see widgets/controls).

local look = require("../lib/look")
local battery = require("../lib/battery")
local stats = require("../lib/stats")
local power = require("../lib/mullion/power")

local RING = 30 -- device rows
local HERO = 48 -- the Mac
local PERCENT = 48 -- room for "100%" and a charging bolt
local SEPARATOR = "foreground/0.12"

-- Apple Batteries widget palette: vibrant green at normal charge (and while
-- charging), amber at <= 20%, red at <= 10%.
local function ringTint(level: number, charging: boolean): string
    return power.tint(level, charging) or "success"
end

-- Text colour stays neutral at normal charge, adopting semantic tints only
-- while charging or low so normal percentages stay calm and legible.
local function textTint(level: number, charging: boolean): string?
    return power.tint(level, charging)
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
    local labelColor = textTint(device.level, device.charging)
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

-- The Mac on top, larger, with how long the charge lasts or takes.
local function hero(ctx, mac, width: number)
    local charging = mac.charging == true
    local ringColor = ringTint(mac.level, charging)
    local labelColor = textTint(mac.level, charging)
    local textWidth = width - HERO - 38
    local lines = { gap = 2, grow = 1, center = false,
        look.text{ text = omniwm.l10n("This Mac"), size = 12, weight = "semibold", color = "secondaryForeground" },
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

function render(_ctx)
    return ui.box{ w = 1, h = 1 }
end

function popout(ctx)
    local width = look.panelWidth("system-stats")
    local hairline = look.hairline(ctx.data.bar and ctx.data.bar.style)
    local function divider()
        return ui.box{ w = width, h = hairline, fill = SEPARATOR }
    end
    local props = { w = width + 28, gap = 10, scroll = true,
        look.text{ text = omniwm.l10n("Batteries"), size = 13, weight = "semibold", maxWidth = width },
        divider() }

    local mac = battery.model(ctx)
    if mac then
        props[#props + 1] = hero(ctx, mac, width)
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
