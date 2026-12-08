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

local RING = 34 -- device rows
local HERO = 56 -- the Mac
local PERCENT = 48 -- room for "100%" and a charging bolt

-- One colour per battery, as in the bar (see power.tint); the accent colour
-- while neither charging nor low.
local function tint(level: number, charging: boolean): string
    return power.tint(level, charging) or "accent"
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

local function percent(ctx, level: number, charging: boolean, color: string, size: number)
    local items = { gap = 2 }
    if charging then
        items[#items + 1] = look.glyph{ name = "bolt.fill", size = size * 0.8, color = "success" }
    end
    items[#items + 1] = look.text{ text = ctx.format.percent(level / 100), size = size, weight = "semibold",
        color = if color == "accent" then nil else color }
    return ui.row(items)
end

local function row(ctx, device, inner: number)
    local color = tint(device.level, device.charging)
    local text = inner - RING - PERCENT - 20
    local labels = { gap = 1, grow = 1, center = false,
        look.text{ text = device.name, size = 13, weight = "medium", maxWidth = text } }
    if device.detail then
        labels[#labels + 1] = look.text{ text = device.detail, size = 11, color = "secondaryForeground",
            maxWidth = text }
    end
    return ui.row{ w = inner, gap = 10,
        ring(device.symbol, device.level, color, RING),
        ui.column(labels),
        percent(ctx, device.level, device.charging, color, 13) }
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
local function hero(ctx, mac, width: number, inner: number)
    local charging = mac.charging == true
    local color = tint(mac.level, charging)
    local textWidth = inner - HERO - 32
    local lines = { gap = 2, grow = 1, center = false,
        look.text{ text = omniwm.l10n("This Mac"), size = 12, color = "secondaryForeground" },
        percent(ctx, mac.level, charging, color, 22),
        look.text{ text = mac.status, size = 11, color = "secondaryForeground", maxWidth = textWidth } }
    local time = timeLine(ctx, charging)
    if time then
        lines[#lines + 1] = look.text{ text = time, size = 11, color = "secondaryForeground",
            maxWidth = textWidth }
    end
    return look.group(look.pressable({ w = width, onClick = mac.settings, hover = look.controlHover,
        help = omniwm.l10n("Battery Settings…"),
        ui.row{ w = inner, gap = 12,
            ring("laptopcomputer", mac.level, color, HERO),
            ui.column(lines),
            look.glyph{ name = "chevron.right", size = 11, color = "secondaryForeground" } } }, 0.98))
end

function render(_ctx)
    return ui.box{ w = 1, h = 1 }
end

function popout(ctx)
    local width = look.panelWidth("system-stats")
    local inner = width - 24
    local props = { w = width + 28, scroll = true,
        look.heading(omniwm.l10n("Batteries"), width) }

    local mac = battery.model(ctx)
    if mac then
        props[#props + 1] = hero(ctx, mac, width, inner)
    end

    local list = { w = width, gap = 10 }
    for _, device in power.devices(ctx) do
        list[#list + 1] = row(ctx, device, inner)
    end
    -- Without Bluetooth access OmniWM lists no devices: offer to ask.
    local bt = ctx.data.bluetooth
    if bt and bt.access == "notDetermined" then
        props[#props + 1] = look.group(look.pressable({ w = width, onClick = "bluetooth authorize", hover = look.controlHover,
            ui.row{ w = inner, gap = 8,
                look.glyph{ name = "lock.fill", w = 16, h = 16, color = "accent" },
                look.text{ text = omniwm.l10n("Allow Bluetooth access to list devices"), size = 13,
                    grow = 1, maxWidth = inner - 24, lines = 2 } } }, 0.98))
    end

    if #list > 0 then
        props[#props + 1] = look.group(list)
    elseif not mac then
        props[#props + 1] = look.group{ w = width,
            look.text{ text = omniwm.l10n("No connected device reports its battery."), size = 13,
                color = "secondaryForeground", maxWidth = inner } }
    end
    return look.panel(ctx, props)
end
