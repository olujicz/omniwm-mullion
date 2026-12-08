-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Native macOS 27 Bluetooth and Wi-Fi popovers.

local glass = require("./glass")

local panels = {}
local WIFI_SPREAD = math.rad(45)
local WIFI_BANDS = { { 0, 2.8 }, { 5.2, 7.8 }, { 10, 12.6 }, { 14.8, 17.4 } }

local function wifiSector(inner: number, outer: number): string
    local x, y = math.sin(WIFI_SPREAD), math.cos(WIFI_SPREAD)
    return string.format("M%.2f %.2f A%.2f %.2f 0 0 1 %.2f %.2f L%.2f %.2f A%.2f %.2f 0 0 0 %.2f %.2f Z",
        12 - outer * x, 20.5 - outer * y, outer, outer, 12 + outer * x, 20.5 - outer * y,
        12 + inner * x, 20.5 - inner * y, inner, inner, 12 - inner * x, 20.5 - inner * y)
end

local function wifiFan(level: number, size: number, color: string, dim: string)
    local stack = { w = size, h = size }
    for index, band in WIFI_BANDS do
        stack[#stack + 1] = ui.path{ w = size, h = size, viewBox = { 0, 0, 24, 24 },
            d = wifiSector(band[1], band[2]), fill = if index - 1 <= level then color else dim }
    end
    return ui.stack(stack)
end

local function batteryPill(level: number, low: boolean)
    local fillW = math.max(2, math.round(20 * math.clamp(level, 0, 100) / 100))
    return ui.row{ gap = 1.5,
        ui.stack{ w = 20, h = 10, radius = 3, fill = "foreground/0.14",
            ui.box{ align = "leading", w = fillW, h = 10, radius = 3,
                fill = if low then "error" else "foreground/0.55" } },
        ui.box{ w = 1.5, h = 4, radius = 0.75, fill = "foreground/0.35" } }
end

local function footerRow(L, text: string, command: string, width: number, wrap: boolean?, symbol: string?)
    local row = { w = width, gap = 8, pad = 6, radius = 10, hover = glass.HOVER, onClick = command }
    if symbol then
        row[#row + 1] = L.glyph{ name = symbol, w = 15, h = 15, color = "secondaryForeground" }
    end
    row[#row + 1] = L.text{ text = text, size = 13, color = "foreground",
        maxWidth = width - (if symbol then 35 else 12), lines = if wrap then 2 else 1 }
    return ui.row(glass.pressable(row, 0.98))
end

-- Native macOS 27 Bluetooth popover: single smoky Liquid Glass sheet with
-- hairline dividers, 28×28 blue/neutral circular device badges, clean
-- single-line device names, pill battery indicator, and Settings footer.
function panels.bluetoothPanel(L, ctx, m, width: number)
    local function divider()
        return glass.divider(ctx, width)
    end
    if not m then
        return L.panel(ctx, { w = width + 28,
            L.text{ text = omniwm.l10n("Bluetooth"), size = 13, weight = "semibold" },
            divider(),
            L.text{ text = omniwm.l10n("Unavailable"), size = 13, color = "secondaryForeground" } })
    end
    local header = { w = width,
        L.text{ text = omniwm.l10n("Bluetooth"), size = 13, weight = "semibold", grow = 1 } }
    if m.status then
        header[#header + 1] = L.text{ text = m.status, size = 12, color = "secondaryForeground" }
    end
    local rows = { w = width + 28, gap = 8, ui.row(header) }
    if m.power and #m.devices > 0 then
        rows[#rows + 1] = divider()
        local list = { w = width, gap = 2, center = false }
        for _, entry in m.devices do
            local row = { w = width, gap = 10, pad = 3, radius = 10,
                ui.stack{ w = 26, h = 26, radius = 13,
                    fill = if entry.connected then "accent" else "foreground/0.12",
                    L.glyph{ name = entry.symbol, size = 13, w = 15, h = 15,
                        color = if entry.connected then "accentForeground" else "secondaryForeground" } },
                L.text{ text = entry.name, size = 13, grow = 1,
                    weight = if entry.connected then "medium" else "regular",
                    color = "foreground",
                    maxWidth = width - (if entry.battery then 102 else 42) } }
            if entry.battery then
                row[#row + 1] = L.text{ text = entry.batteryText, size = 12, color = "secondaryForeground" }
                row[#row + 1] = batteryPill(entry.battery, entry.lowBattery == true)
            end
            list[#list + 1] = ui.row(row)
        end
        rows[#rows + 1] = ui.column(list)
    end
    if #m.actions > 0 then
        rows[#rows + 1] = divider()
        local footer = { w = width, gap = 2, center = false }
        for _, action in m.actions do
            footer[#footer + 1] = footerRow(L, action.text, action.command, width, action.wrap,
                if action.prompt then action.symbol else nil)
        end
        rows[#rows + 1] = ui.column(footer)
    end
    return L.panel(ctx, rows)
end

-- Native macOS 27 Wi-Fi popover: single smoky Liquid Glass sheet with hairline
-- dividers, 28×28 solid blue circle + white Wi-Fi signal fan, compact network
-- details, and Settings footer.
function panels.wifiPanel(L, ctx, m, width: number)
    local function divider()
        return glass.divider(ctx, width)
    end
    if not m then
        return L.panel(ctx, { w = width + 28,
            L.text{ text = omniwm.l10n("Wi-Fi"), size = 13, weight = "semibold" },
            divider(),
            L.text{ text = omniwm.l10n("Unavailable"), size = 13, color = "secondaryForeground" } })
    end
    local rows = { w = width + 28, gap = 8 }
    if m.wired then
        rows[#rows + 1] = ui.row{ w = width, gap = 10, pad = 3,
            ui.stack{ w = 26, h = 26, radius = 13, fill = "accent",
                L.glyph{ name = "network", size = 13, w = 15, h = 15, color = "accentForeground" } },
            ui.column{ gap = 1, grow = 1, center = false,
                L.text{ text = omniwm.l10n("Ethernet"), size = 13, weight = "medium", maxWidth = width - 42 },
                L.text{ text = omniwm.l10n("Connected"), size = 11, color = "secondaryForeground" } } }
        if m.available then
            rows[#rows + 1] = divider()
        end
    end
    if m.available then
        rows[#rows + 1] = ui.row{ w = width,
            L.text{ text = omniwm.l10n("Wi-Fi"), size = 13, weight = "semibold", grow = 1 },
            L.text{ text = m.status, size = 12, color = "secondaryForeground" } }
        if m.power then
            rows[#rows + 1] = divider()
            if m.connected then
                local summaryParts = {}
                for _, entry in m.details do
                    summaryParts[#summaryParts + 1] = entry.value
                end
                local textCol = { gap = 2, grow = 1, center = false,
                    L.text{ text = m.name, size = 13, weight = "medium", maxWidth = width - 42 } }
                if #summaryParts > 0 then
                    textCol[#textCol + 1] = L.text{ text = table.concat(summaryParts, " · "),
                        size = 11, color = "secondaryForeground", maxWidth = width - 42, lines = 2 }
                end
                rows[#rows + 1] = ui.row{ w = width, gap = 10, pad = 3,
                    ui.stack{ w = 26, h = 26, radius = 13, fill = "accent",
                        wifiFan(m.level, 15, "accentForeground", "accentForeground/0.32") },
                    ui.column(textCol) }
            else
                rows[#rows + 1] = L.text{ text = omniwm.l10n("Not Connected"), size = 13, color = "secondaryForeground" }
            end
        end
    end
    if #m.actions > 0 then
        rows[#rows + 1] = divider()
        local footer = { w = width, gap = 2, center = false }
        for _, action in m.actions do
            footer[#footer + 1] = footerRow(L, action.text, action.command, width, action.wrap,
                if action.prompt then action.symbol else nil)
        end
        rows[#rows + 1] = ui.column(footer)
    end
    return L.panel(ctx, rows)
end

return table.freeze(panels)
