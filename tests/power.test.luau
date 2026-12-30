-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for styles/mullion/lib/mullion/vars.luau, power.luau and
-- menubar.luau. Run: luau tests/power.test.luau
--
-- OmniShell's json global is stood in for (the CLI's globals
-- are read-only, so the functions under test get them as their environment):
-- json.decode looks the text up in DECODED (anything else is malformed and
-- throws, as a bad value would).

local test = require("./check")
local vars = require("../styles/mullion/lib/mullion/vars")
local power = require("../styles/mullion/lib/mullion/power")
local menubar = require("../styles/mullion/lib/mullion/menubar")

local DECODED = {}

local function value(text: string, decoded)
    DECODED[text] = decoded
    return text
end

-- selene: allow(global_usage) -- the stubbed environment falls back to the real globals
local env = setmetatable({
    json = test.json(DECODED),
}, { __index = _G })
setfenv(vars.read, env)
setfenv(power.devices, env)

local check = test.check

-- Readings are aged against the clock (os.time), so they are stamped from it.
local NOW = os.time()

local function context(values, bluetooth)
    local data = { vars = values, seconds = NOW, bluetooth = bluetooth }
    return {
        data = data,
        select = function(key: string, ...)
            local found = data[key]
            for _, part in { ... } do
                if type(found) ~= "table" then
                    return nil
                end
                found = found[part]
            end
            return found
        end,
        format = {
            percent = function(fraction: number)
                return tostring(math.round(fraction * 100)) .. "%"
            end,
        },
    }
end

-- ---- vars.read ----

local fresh = value("fresh", { at = NOW - 10, x = 1 })
local old = value("old", { at = NOW - 1000, x = 1 })
local list = value("list", "not a table")
do
    local got, stale = vars.read(context({ k = fresh }), "k", 60)
    check("read fresh", got and got.x, 1)
    check("read fresh not stale", stale, false)
    got, stale = vars.read(context({ k = old }), "k", 60)
    check("read old", got, nil)
    check("read old is stale", stale, true)
    check("read old without stale", (vars.read(context({ k = old }), "k")), DECODED.old)
    check("read malformed", (vars.read(context({ k = "{oops" }), "k")), nil)
    check("read not a table", (vars.read(context({ k = list }), "k")), nil)
    check("read unset", (vars.read(context({}), "k")), nil)
    check("read no vars", (vars.read(context(nil), "k")), nil)
end

-- ---- power.tint ----

check("tint charging", power.tint(5, true), "success")
check("tint critical", power.tint(10), "error")
check("tint low", power.tint(20, false), "warning")
check("tint fine", power.tint(21), nil)

-- ---- power.devices ----

local bluetooth = {
    devices = {
        { name = "AirPods Pro", kind = "headphones", connected = true, left = 40, right = 30, case = 80 },
        { name = "Magic Trackpad", kind = "mouse", connected = true, battery = 55 },
        { name = "Keyboard", kind = "keyboard", connected = false, battery = 5 },
        { name = "Speaker", kind = "headphones", connected = true },
    },
}
local phones = value("phones", {
    at = NOW - 30,
    devices = {
        { name = "iPhone", kind = "iphone", level = 90, charging = true },
        { name = "Watch", kind = "watch", level = 15 },
        { name = "Magic Trackpad", kind = "iphone", level = 1 }, -- Bluetooth lists it already
        { name = "No level", kind = "ipad" },
    },
})
local mice = value("mice", { at = NOW - 30, devices = { { name = "MX Master", kind = "mouse", level = 60 } } })

do
    local devices = power.devices(context({ ["mullion.idevices"] = phones, ["mullion.logitech"] = mice }, bluetooth))
    local names = {}
    for _, device in devices do
        names[#names + 1] = device.name
    end
    check("devices lowest first", table.concat(names, ","), "Watch,AirPods Pro,Magic Trackpad,MX Master,iPhone")
    check("airpods by lower bud", devices[2].level, 30)
    check("airpods flagged", devices[2].airpods, true)
    check("airpods symbol", devices[2].symbol, "airpodspro")
    check("airpods detail", devices[2].detail, "L 40% · R 30% · Case 80%")
    check("trackpad symbol", devices[3].symbol, "rectangle.and.hand.point.up.left")
    check("trackpad not airpods", devices[3].airpods, false)
    check("watch symbol", devices[1].symbol, "applewatch")
    check("logitech symbol", devices[4].symbol, "computermouse")
    check("iphone charging", devices[5].charging, true)
    check("iphone detail", devices[5].detail, "Charging")
end

-- Renamed AirPods count by their audio output's kind.
do
    local ctx = context({}, {
        devices = {
            { name = "Test Buds", kind = "headphones", connected = true, left = 50, right = 60 },
        },
    })
    ctx.data.outputs = { { name = "Test Buds", transport = "bluetooth", kind = "airpodsmax" } }
    local devices = power.devices(ctx)
    check("renamed airpods flagged", devices[1].airpods, true)
    check("renamed airpods symbol", devices[1].symbol, "airpodsmax")
end

-- Two helper devices with the same name but different ids each get an
-- entry; the same id twice is listed once.
do
    local twins = value("twins", {
        at = NOW - 30,
        devices = {
            { id = "a", name = "iPhone", kind = "iphone", level = 40 },
            { id = "b", name = "iPhone", kind = "iphone", level = 8 },
            { id = "b", name = "iPhone", kind = "iphone", level = 8 },
        },
    })
    local devices = power.devices(context({ ["mullion.idevices"] = twins }))
    check("same name, two ids: two entries", #devices, 2)
    check("low twin first", devices[1].level, 8)
    check("ids differ", devices[1].id ~= devices[2].id, true)
end

do
    local stale =
        value("stale phones", { at = NOW - 3600, devices = { { name = "iPhone", kind = "iphone", level = 5 } } })
    local devices = power.devices(context({ ["mullion.idevices"] = stale, ["mullion.logitech"] = "{oops" }))
    check("stale and malformed readings dropped", #devices, 0)
    check("no vars at all", #power.devices(context(nil)), 0)
end

-- ---- menubar.shows ----

local function shows(reading, key: string, hiddenBar): boolean
    local ctx = context({ ["mullion.menubar"] = reading })
    ctx.data.hiddenBar = hiddenBar
    return menubar.shows(ctx, key)
end

local wifiShown = value("wifi shown", { at = NOW, items = { wifi = true, bluetooth = false }, modes = {} })
local autohide = value("autohide", { at = NOW, autohide = true, items = { wifi = true }, modes = {} })
local modes =
    value("modes", { at = NOW, items = { wifi = true }, modes = { power = "show", clock = "hide", omniwm = "always" } })
local off = value("off", { off = true, modes = { clock = "hide" } })
local stale =
    value("stale menubar", { at = NOW - 1000, items = { wifi = true }, modes = { clock = "hide", wifi = "hide" } })

check("no reading: clock shows", shows(nil, "clock"), true)
local function listed(reading, key: string, hiddenBar): boolean
    local ctx = context({ ["mullion.menubar"] = reading })
    ctx.data.hiddenBar = hiddenBar
    return menubar.inMenuBar(ctx, key)
end

check("no reading: show shows", shows(nil, "notifications"), true)
check("show, menu bar shows it", shows(wifiShown, "notifications"), false)
check("clock: shows beside the menu bar's", shows(wifiShown, "clock"), true)
check("control center: shows beside the menu bar's", shows(wifiShown, "controlCenter"), true)
check("in menu bar", listed(wifiShown, "wifi"), true)
check("off in menu bar", listed(wifiShown, "bluetooth"), false)
check("menu bar autohides", listed(autohide, "wifi"), false)
check("no reading: not in menu bar", listed(nil, "wifi"), false)
check("show, menu bar autohides", shows(autohide, "notifications"), true)
check("mode show, menu bar shows it", shows(modes, "power"), false)
check("mode hide", shows(modes, "clock"), false)
check("old mode always: default show", shows(modes, "omniwm"), false)
-- The hidden items open from OmniWM's icon in the menu bar, so their tile
-- steps aside only while that icon shows.
do
    local icon = value("icon on", { at = NOW, items = { omniwm = true }, modes = {} })
    local noIcon = value("icon off", { at = NOW, items = { omniwm = false }, modes = {} })
    local hide = value("tray hide", { at = NOW, items = { omniwm = false }, modes = { tray = "hide" } })
    check("tray: OmniWM's icon shows", shows(icon, "tray"), false)
    check("tray: OmniWM's icon is off", shows(noIcon, "tray"), true)
    check("tray: set to hide", shows(hide, "tray"), false)
end
check("helper off: all show", shows(off, "clock"), true)
check("stale reading: all show", shows(stale, "wifi"), true)
-- The clock's reading is not aged (aging reads os.time(), which would redraw
-- the clock every second): it keeps the helper's last choice.
check("stale reading: clock keeps its choice", shows(stale, "clock"), false)
do
    local calls = 0
    env.os = setmetatable({
        time = function(...)
            calls += 1
            return os.time(...)
        end,
    }, { __index = os })
    shows(wifiShown, "clock")
    check("clock: no time read", calls, 0)
    shows(wifiShown, "wifi")
    check("other tiles: aged", calls > 0, true)
    env.os = nil
end
check("malformed reading: shows", shows("{oops", "wifi"), true)
check("concealed by Hidden Bar", listed(wifiShown, "wifi", { enabled = true, items = { { name = "Wi-Fi" } } }), false)
check("Hidden Bar off", listed(wifiShown, "wifi", { enabled = false, items = { { name = "Wi-Fi" } } }), true)

-- The helper's choice is the only switch: a widget option can't keep a tile.
do
    local function withSettings(reading, key: string, settings): boolean
        local ctx = context({ ["mullion.menubar"] = reading })
        ctx.data.settings = settings
        return menubar.shows(ctx, key)
    end
    local powerHide = value("power hide", { at = NOW, items = {}, modes = { power = "hide" } })
    check("old power pin ignored", withSettings(powerHide, "power", { alwaysShow = true }), false)
    local ccOff = value("cc off", { at = NOW, items = { controlCenter = false }, modes = { controlCenter = "show" } })
    check("helper's show, item off in the menu bar", withSettings(ccOff, "controlCenter", {}), true)
    check("no pins exported", (menubar :: any).PINNED, nil)
end

-- ---- menubar.helperState ----

do
    local function state(reading): string
        return menubar.helperState(context({ ["mullion.menubar"] = reading }))
    end
    check("helperState: no reading", state(nil), "missing")
    check("helperState: fresh", state(value("hs fresh", { at = NOW, items = {}, modes = {} })), "on")
    check("helperState: old", state(value("hs old", { at = NOW - 1000, items = {}, modes = {} })), "stopped")
    check("helperState: off", state(value("hs off", { off = true })), "off")
    check("helperState: off, however old", state(value("hs off old", { off = true, at = NOW - 99999 })), "off")
end

-- The defaults repeat the helper's options; they must not drift apart.
do
    local manifest = require("../styles/mullion/widgets/helper/component.manifest")
    for key, default in menubar.DEFAULTS do
        local option = manifest.options[key]
        check("default for " .. key, option and option.default, default)
    end
    for key, option in manifest.options do
        if option.type == "choice" and option.choices and table.find(option.choices, "auto") then
            check("menubar knows " .. key, menubar.DEFAULTS[key], option.default)
        end
    end
end

-- A changed value is decoded again; the same text is not.
do
    local first = value("first", { at = NOW, n = 1 })
    local second = value("second", { at = NOW, n = 2 })
    check("decoded", (vars.read(context({ c = first }), "c")).n, 1)
    check("decoded again on change", (vars.read(context({ c = second }), "c")).n, 2)
    DECODED.second = nil -- a second decode would now throw and read nil
    check("cached", (vars.read(context({ c = second }), "c")).n, 2)
end

-- Bluetooth LE devices arrive as kind "other"; their names pick the symbol.
do
    check("mx master", power.deviceSymbol("MX Master 2S", "other"), "computermouse")
    check("watch", power.deviceSymbol("Zoran's Apple Watch", "other"), "applewatch")
    check("iphone", power.deviceSymbol("Zoran's iPhone", "other"), "iphone")
    check("macbook", power.deviceSymbol("MacBook Pro (5)", "other"), "laptopcomputer")
    check("airpods pro", power.deviceSymbol("Zoran's AirPods Pro", "headphones"), "airpodspro")
    check("airpods", power.deviceSymbol("Zoran's AirPods", "headphones"), "airpods")
    check("kind fallback", power.deviceSymbol("GameSir", "gamepad"), "gamecontroller")
    check("speaker kind", power.deviceSymbol("EDIFIER R1280DB", "speaker"), "hifispeaker")
    check("generic", power.deviceSymbol("Thing", "other"), "dot.radiowaves.left.and.right")
    check("no name", power.deviceSymbol(nil, nil), "dot.radiowaves.left.and.right")
end

test.done("power")
