--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Batteries of connected devices, shared by the controls pill and the
-- batteries panel: Bluetooth devices from OmniWM; iPhones, iPads and Apple
-- Watches (through their iPhone; libimobiledevice, optional) and Logitech
-- devices (OpenLogi, optional) from the helper component. Only devices that
-- report a level are listed; macOS does not report some (such as Logitech
-- mice outside Apple's protocol).

local service = require("./service")
local vars = require("./vars")

local power = {}

-- At or below LOW a battery shows orange, and a device adds an alert to the
-- controls pill; at or below CRITICAL it shows red.
power.LOW = 20
power.CRITICAL = 10

-- A helper reading older than this counts as gone (the helper reads devices
-- every minute and sends an unchanged reading again every 3 minutes; a slow
-- iPhone over Wi-Fi can take a while longer).
local STALE = 300

-- The colour of a battery, as OmniWM's own battery widget picks it: green
-- while charging, red at CRITICAL and below, orange to LOW; nil otherwise.
function power.tint(level: number, charging: boolean?): string?
    if charging then
        return "success"
    elseif level <= power.CRITICAL then
        return "error"
    elseif level <= power.LOW then
        return "warning"
    end
    return nil
end

local SYMBOLS: { [string]: string } = table.freeze({
    keyboard = "keyboard",
    mouse = "computermouse",
    gamepad = "gamecontroller",
    headphones = "headphones",
    phone = "iphone",
    computer = "laptopcomputer",
    speaker = "hifispeaker",
}) :: any

-- Optional providers that hand on devices as shell values (JSON), with the
-- symbol for each device they list.
local SOURCES: { { key: string, symbol: (any) -> string } } = {
    {
        key = "mullion.idevices",
        symbol = function(device: any): string
            return if device.kind == "ipad" then "ipad" elseif device.kind == "watch" then "applewatch" else "iphone"
        end,
    },
    {
        key = "mullion.logitech",
        symbol = function(device: any): string
            return SYMBOLS[device.kind] or "computermouse"
        end,
    },
}

-- Whether an audio output is a pair of AirPods (any model), by the kind
-- macOS reports, so renamed AirPods count too.
local AIRPODS_KINDS: { [string]: boolean } =
    table.freeze({ airpods = true, airpodspro = true, airpodsmax = true }) :: any

function power.isAirPodsOutput(output: any): boolean
    return output ~= nil and output.transport == "bluetooth" and AIRPODS_KINDS[output.kind] == true
end

-- The AirPods kind ("airpods", "airpodspro", "airpodsmax") of the audio
-- output with this Bluetooth device's name, if it is one.
local function airpodsOutputKind(ctx, name: string): string?
    for _, output in ctx.data.outputs or {} do
        if output.name == name and power.isAirPodsOutput(output) then
            return output.kind
        end
    end
    return nil
end

-- The AirPods symbol for a Bluetooth device's name, or nil for other devices.
-- Only a fallback for AirPods that are not an audio output right now.
local function airpodsSymbol(name: string): string?
    if string.find(name, "airpods max", 1, true) then
        return "airpodsmax"
    elseif string.find(name, "airpods pro", 1, true) then
        return "airpodspro"
    elseif string.find(name, "airpods", 1, true) then
        return "airpods"
    end
    return nil
end

-- A battery's time left or to full, from minutes: "2h 5m", or "45m" under
-- an hour, the same in System Stats and Batteries.
function power.duration(minutes: number): string
    local whole = math.floor(minutes)
    return if whole >= 60 then string.format("%dh %dm", whole // 60, whole % 60) else string.format("%dm", whole)
end

-- The level a Bluetooth device counts by: the lower bud for AirPods (one
-- bud's own while the other is in its case), otherwise its single reading.
-- nil when it reports none.
function power.budLevel(device: { battery: number?, left: number?, right: number? }): number?
    if device.left or device.right then
        return math.min(device.left or 100, device.right or 100)
    end
    return device.battery
end

-- Name fragments and the symbol for each, checked in order. OmniWM reads a
-- Bluetooth device's kind from its Class of Device, which Bluetooth LE devices
-- (Magic and MX mice, iPhone, Apple Watch, Macs) leave empty, so they arrive
-- as "other"; their names still say what they are, as in Apple's own menu.
local NAME_SYMBOLS: { { string } } = {
    { "airpods max", "airpodsmax" },
    { "airpods pro", "airpodspro" },
    { "airpods", "airpods" },
    { "trackpad", "rectangle.and.hand.point.up.left" },
    { "mouse", "computermouse" },
    { "mx master", "computermouse" },
    { "mx anywhere", "computermouse" },
    { "keyboard", "keyboard" },
    { "watch", "applewatch" },
    { "iphone", "iphone" },
    { "ipad", "ipad" },
    { "macbook", "laptopcomputer" },
    { "imac", "desktopcomputer" },
    { "mac mini", "macmini" },
}

-- The SF Symbol for a Bluetooth device: by its name first (see NAME_SYMBOLS),
-- then by the kind OmniWM reports, then the generic radio waves.
function power.deviceSymbol(name: string?, kind: string?): string
    local lowered = string.lower(name or "")
    for _, pair in NAME_SYMBOLS do
        if string.find(lowered, pair[1], 1, true) then
            return pair[2]
        end
    end
    return (kind and SYMBOLS[kind]) or "dot.radiowaves.left.and.right"
end

local function symbol(device, airpods: string?): string
    return airpods or power.deviceSymbol(device.name, device.kind)
end

-- Connected devices with a battery level, lowest first: { name, symbol,
-- level, charging, airpods, detail? }. AirPods count by their lower bud and list
-- both buds and the case as the detail.
export type Battery = {
    -- The helper's id for a device it reads (source and device), so two
    -- devices with the same name stay apart; nil for Bluetooth devices.
    id: string?,
    name: string,
    symbol: string,
    level: number,
    detail: string?,
    charging: boolean,
    airpods: boolean,
}

function power.devices(ctx): { Battery }
    local result: { Battery } = {}
    local bt = ctx.data.bluetooth
    for _, device in (bt and bt.devices) or {} do
        if device.connected then
            local level = power.budLevel(device)
            local detail = nil
            if device.left or device.right then
                local parts = {}
                if device.left then
                    parts[#parts + 1] = string.format("L %s", ctx.format.percent(device.left / 100))
                end
                if device.right then
                    parts[#parts + 1] = string.format("R %s", ctx.format.percent(device.right / 100))
                end
                if device.case then
                    parts[#parts + 1] = string.format("Case %s", ctx.format.percent(device.case / 100))
                end
                detail = table.concat(parts, " · ")
            end
            if level then
                -- AirPods by their audio output's kind, else by name.
                local airpods = airpodsOutputKind(ctx, device.name) or airpodsSymbol(string.lower(device.name))
                result[#result + 1] = {
                    id = nil,
                    name = device.name :: string,
                    symbol = symbol(device, airpods),
                    level = level,
                    detail = detail,
                    charging = false,
                    airpods = airpods ~= nil,
                }
            end
        end
    end
    -- Devices handed on as shell values by widgets/mullion-helper (iPhone, iPad and
    -- Apple Watch through libimobiledevice, Logitech through OpenLogi). A
    -- device Bluetooth already lists under the same name is not listed twice;
    -- the helper's own devices are told apart by id, so two iPhones both
    -- named "iPhone" each get an entry.
    local bluetoothNames = {}
    for _, entry in result do
        bluetoothNames[entry.name] = true
    end
    local seen = {}
    for _, source in SOURCES do
        local reading = vars.read(ctx, source.key, STALE)
        if type(reading) == "table" and type(reading.devices) == "table" then
            for _, device in reading.devices do
                local id = if type(device.id) == "string" and device.id ~= ""
                    then source.key .. ":" .. device.id
                    else nil
                if
                    type(device.level) == "number"
                    and type(device.name) == "string"
                    and not bluetoothNames[device.name]
                    and not (id and seen[id])
                then
                    if id then
                        seen[id] = true
                    end
                    result[#result + 1] = {
                        id = id,
                        name = device.name,
                        level = device.level,
                        symbol = source.symbol(device),
                        detail = if device.charging == true then "Charging" else nil,
                        charging = device.charging == true,
                        airpods = false,
                    }
                end
            end
        end
    end
    table.sort(result, function(a: Battery, b: Battery)
        if a.level ~= b.level then
            return a.level < b.level
        end
        return a.name < b.name
    end)
    return result
end

--
-- ---- Live flashes ----
--
-- Live flashes: a moment of feedback in the Live Activity capsule when a
-- Bluetooth device such as AirPods connects or the charger goes in, after
-- Banff's status glyph. No volume flash: macOS shows its own. One shows at
-- a time: a connection outranks the charger, which is dropped while a
-- connection shows. Each draw compares the readings with the last draw's;
-- a reading that is missing on either side (a feed still loading) is no
-- change.

export type Flash = {
    kind: string,
    symbol: string,
    text: string,
    help: string,
}

local PRIORITY: { [string]: number } = { bluetooth = 2, power = 1 }
local DWELL: { [string]: number } = { bluetooth = 2, power = 1.6 }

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

local function deviceFlash(ctx: Context, device: BluetoothDevice): Flash
    local level = power.budLevel(device)
    local text = if level then ctx.format.percent(level / 100) else nil
    return {
        kind = "bluetooth",
        symbol = power.deviceSymbol(device.name, device.kind),
        text = text or "Connected",
        help = vars.demo.device(ctx, device.name) .. " connected" .. (if text then ", " .. text else ""),
    }
end

-- "Charging" only when the battery says so: a full or paused battery on AC
-- is just "Power connected".
local function chargerFlash(ctx: Context, battery: number?, charging: boolean): Flash
    local text = if battery then ctx.format.percent(battery / 100) else nil
    return {
        kind = "power",
        symbol = "bolt.fill",
        text = text or "Connected",
        help = (if charging then "Charging" else "Power connected") .. (if text then ", " .. text else ""),
    }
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
function power.flash(ctx: Context): Flash?
    local state = ctx.state
    local s = state.flashes
    if not s then
        s = {}
        state.flashes = s
    end
    local source = ctx.select("power", "source")
    local current = {
        ac = if source == nil then nil else source == "ac",
        devices = connected(ctx.select("bluetooth", "devices")),
    }
    local previous = s.previous
    s.previous = current
    if previous == nil then
        return nil
    end
    if previous.ac == false and current.ac == true then
        offer(state, s, chargerFlash(ctx, ctx.select("battery"), ctx.select("charging") == true))
    end
    if previous.devices and current.devices then
        for id, device in current.devices do
            if not previous.devices[id] then
                offer(state, s, deviceFlash(ctx, device))
            end
        end
    end
    return s.shown
end

return table.freeze(power)
