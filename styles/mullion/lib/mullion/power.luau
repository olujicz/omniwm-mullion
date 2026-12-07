-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Batteries of connected devices, shared by the controls pill and the
-- batteries panel: Bluetooth devices from OmniWM; iPhones and iPads from the
-- idevices component (libimobiledevice, optional; Apple Watches through
-- their iPhone); Logitech devices from the
-- logitech component (OpenLogi, optional). Only devices that
-- report a level are listed; macOS does not report some (such as Logitech
-- mice outside Apple's protocol).

local power = {}

-- Below this level a device shows an alert in the controls pill.
power.LOW = 20

local SYMBOLS = table.freeze({ keyboard = "keyboard", mouse = "computermouse", gamepad = "gamecontroller",
    headphones = "headphones", phone = "iphone", computer = "laptopcomputer" })

-- Optional providers that hand on devices as shell values (JSON), with the
-- symbol for each device they list.
local SOURCES = {
    { key = "mullion.idevices", symbol = function(device): string
        return if device.kind == "ipad" then "ipad" elseif device.kind == "watch" then "applewatch" else "iphone"
    end },
    { key = "mullion.logitech", symbol = function(device): string
        return SYMBOLS[device.kind] or "computermouse"
    end },
}

local function symbol(device): string
    local name = string.lower(device.name)
    if string.find(name, "trackpad", 1, true) then
        return "rectangle.and.hand.point.up.left"
    elseif string.find(name, "airpods max", 1, true) then
        return "airpodsmax"
    elseif string.find(name, "airpods pro", 1, true) then
        return "airpodspro"
    elseif string.find(name, "airpods", 1, true) then
        return "airpods"
    end
    return SYMBOLS[device.kind] or "dot.radiowaves.left.and.right"
end

-- Connected devices with a battery level, lowest first: { name, symbol,
-- level, charging, detail? }. AirPods count by their lower bud and list
-- both buds and the case as the detail.
function power.devices(ctx)
    local result = {}
    local bt = ctx.data.bluetooth
    for _, device in (bt and bt.devices) or {} do
        if device.connected then
            local level = device.battery
            local detail = nil
            if device.left or device.right then
                level = math.min(device.left or 100, device.right or 100)
                local parts = {}
                if device.left then
                    parts[#parts + 1] = omniwm.l10n("L %@", tostring(math.round(device.left)) .. "%")
                end
                if device.right then
                    parts[#parts + 1] = omniwm.l10n("R %@", tostring(math.round(device.right)) .. "%")
                end
                if device.case then
                    parts[#parts + 1] = omniwm.l10n("Case %@", tostring(math.round(device.case)) .. "%")
                end
                detail = table.concat(parts, " · ")
            end
            if level then
                result[#result + 1] = { name = device.name, symbol = symbol(device), level = level, detail = detail,
                    charging = false }
            end
        end
    end
    -- Devices handed on as shell values by the optional providers:
    -- widgets/idevices (iPhone, iPad) and widgets/logitech (OpenLogi). A
    -- device Bluetooth already lists under the same name is not listed twice.
    local listed = {}
    for _, entry in result do
        listed[entry.name] = true
    end
    for _, source in SOURCES do
        local text = ctx.data.vars[source.key]
        local reading = if text then json.decode(text) else nil
        if type(reading) == "table" and type(reading.devices) == "table" then
            for _, device in reading.devices do
                if type(device.level) == "number" and type(device.name) == "string" and not listed[device.name] then
                    listed[device.name] = true
                    result[#result + 1] = { name = device.name, level = device.level,
                        symbol = source.symbol(device),
                        detail = if device.charging == true then omniwm.l10n("Charging") else nil,
                        charging = device.charging == true }
                end
            end
        end
    end
    table.sort(result, function(a, b)
        return a.level < b.level
    end)
    return result
end

return table.freeze(power)
