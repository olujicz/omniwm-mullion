--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Live flashes: a moment of feedback in the Live Activity capsule when the
-- volume changes, a Bluetooth device such as AirPods connects, or the
-- charger goes in, after Banff's status glyph. One shows at a time: a
-- connection outranks the charger, which outranks the volume, and a lower
-- one is dropped while a higher one shows (AirPods connecting also move the
-- volume). Each draw compares the readings with the last draw's; a reading
-- that is missing on either side (a feed still loading) is no change.

local power = require("./power")
local service = require("./service")

local flashes = {}

export type Flash = {
    kind: string,
    symbol: string,
    text: string,
    help: string,
}

local PRIORITY: { [string]: number } = { bluetooth = 3, power = 2, volume = 1 }
local DWELL: { [string]: number } = { bluetooth = 2, power = 1.6, volume = 1.5 }

local function changed(before: any, after: any): boolean
    return before ~= nil and after ~= nil and before ~= after
end

local function percent(level: number): string
    return string.format("%d%%", math.round(level))
end

local function connected(devices: { BluetoothDevice }?): { [string]: BluetoothDevice }?
    if devices == nil then
        return nil
    end
    local set = {}
    for _, device in devices do
        if device.connected then
            set[device.id] = device
        end
    end
    return set
end

local function volumeFlash(volume: number, muted: boolean?): Flash
    local off = muted == true or volume <= 0
    local symbol = if off then "speaker.slash.fill"
        elseif volume < 34 then "speaker.wave.1.fill"
        elseif volume < 67 then "speaker.wave.2.fill"
        else "speaker.wave.3.fill"
    local text = if off then "Muted" else percent(volume)
    return { kind = "volume", symbol = symbol, text = text,
        help = "Volume " .. text }
end

local function deviceFlash(device: BluetoothDevice): Flash
    local level = device.battery
    if device.left or device.right then
        level = math.min(device.left or 100, device.right or 100)
    end
    return { kind = "bluetooth", symbol = power.deviceSymbol(device.name, device.kind),
        text = if level then percent(level) else "On",
        help = device.name .. " connected" .. (if level then ", " .. percent(level) else "") }
end

local function chargerFlash(battery: number?): Flash
    return { kind = "power", symbol = "bolt.fill", text = if battery then percent(battery) else "On",
        help = "Charging" .. (if battery then ", " .. percent(battery) else "") }
end

-- Shows `flash` for its kind's dwell, unless a higher one shows. The timer
-- that ends it changes state, which redraws the widget; without a timer
-- (OmniWM refused it) nothing shows, rather than a flash that stays.
local function offer(state: { [string]: any }, s: { [string]: any }, flash: Flash)
    local shown: Flash? = s.shown
    if shown and PRIORITY[shown.kind] > PRIORITY[flash.kind] then
        return
    end
    s.shown = flash
    service.rearm(s, "timer", DWELL[flash.kind], function()
        s.shown = nil
        state.flashEnded = os.clock()
    end)
    if s.timer == nil then
        s.shown = nil
    end
end

-- The flash to draw now, if any, after comparing this draw's readings with
-- the last.
function flashes.observe(ctx: Context): Flash?
    local state = ctx.state
    local s = state.flashes
    if not s then
        s = {}
        state.flashes = s
    end
    local source = ctx.select("power", "source")
    local current = {
        volume = ctx.select("volume"),
        muted = ctx.select("muted"),
        ac = if source == nil then nil else source == "ac",
        devices = connected(ctx.select("bluetooth", "devices")),
    }
    local previous = s.previous
    s.previous = current
    if previous == nil then
        return nil
    end
    if (changed(previous.volume, current.volume) or changed(previous.muted, current.muted))
        and current.volume ~= nil then
        offer(state, s, volumeFlash(current.volume, current.muted))
    end
    if previous.ac == false and current.ac == true then
        offer(state, s, chargerFlash(ctx.select("battery")))
    end
    if previous.devices and current.devices then
        for id, device in current.devices do
            if not previous.devices[id] then
                offer(state, s, deviceFlash(device))
            end
        end
    end
    return s.shown
end

return table.freeze(flashes)
