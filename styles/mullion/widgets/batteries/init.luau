-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Batteries panel: the Mac's own battery (on Macs with one) and every
-- connected Bluetooth device that reports a level, AirPods per bud and case.
-- The bar slot draws nothing; the controls pill opens the panel with
-- "shell toggle batteries" (see widgets/controls).

local look = require("../lib/look")
local battery = require("../lib/battery")
local power = require("../lib/mullion/power")

local TRACK = "foreground/0.1"

local function row(symbol: string, name: string, level: number, inner: number, detail: string?)
    local low = level <= 20
    local column = { w = inner, gap = 4, center = false,
        ui.row{ w = inner, gap = 8,
            look.glyph{ name = symbol, w = 16, h = 16, color = "secondaryForeground" },
            look.text{ text = name, size = 13, grow = 1, maxWidth = inner - 80 },
            look.text{ text = tostring(math.round(level)) .. "%", size = 13, weight = "medium",
                color = if low then "warning" else nil } },
        ui.progress{ value = level, w = inner, h = 4, radius = 2, fill = TRACK,
            color = if low then "warning" else "accent" } }
    if detail then
        column[#column + 1] = look.text{ text = detail, size = 11, color = "secondaryForeground", maxWidth = inner }
    end
    return ui.column(column)
end

function render(_ctx)
    return ui.box{ w = 1, h = 1 }
end

function popout(ctx)
    local width = look.panelWidth("system-stats")
    local inner = width - 24
    local props = { w = width + 32, pad = 16, gap = 12, scroll = true,
        look.heading(omniwm.l10n("Batteries"), width) }

    local mac = battery.model(ctx)
    if mac then
        props[#props + 1] = look.group{ w = width,
            row(mac.symbol, omniwm.l10n("This Mac"), mac.level, inner, mac.status) }
    end

    local list = { w = width, gap = 10 }
    for _, device in power.devices(ctx) do
        list[#list + 1] = row(device.symbol, device.name, device.level, inner, device.detail)
    end
    -- Without Bluetooth access OmniWM lists no devices: offer to ask.
    local bt = ctx.data.bluetooth
    if bt and bt.access == "notDetermined" then
        props[#props + 1] = look.group{ w = width, onClick = "bluetooth authorize", hover = look.controlHover,
            ui.row{ w = inner, gap = 8,
                look.glyph{ name = "lock.fill", w = 16, h = 16, color = "accent" },
                look.text{ text = omniwm.l10n("Allow Bluetooth access to list devices"), size = 13,
                    grow = 1, maxWidth = inner - 24 } } }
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
