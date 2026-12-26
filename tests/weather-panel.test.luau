-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for weather.toCelsius, weather.tempColor and weather.todayDot in
-- styles/mullion/lib/mullion/weather-panel.luau, and the panel drawn from
-- OmniWM's model through the fake host.
-- Run: zsh tests/sources.zsh && luau tests/weather-panel.test.luau

local test = require("./check")
local weather = require("../styles/mullion/lib/mullion/weather-panel")

local check = test.check

local checkNear = test.near

-- ---- toCelsius ----

check("celsius passthrough", weather.toCelsius(20, "°C"), 20)
check("nil unit passthrough", weather.toCelsius(20, nil), 20)
check("fahrenheit freezing", weather.toCelsius(32, "°F"), 0)
check("fahrenheit boiling", weather.toCelsius(212, "°F"), 100)

-- ---- tempColor ----

check("below floor clamps to cyan", weather.tempColor(-20), "#5AC8FAFF")
check("at freezing stop", weather.tempColor(-5), "#5AC8FAFF")
check("at mild stop", weather.tempColor(15), "#34D399FF")
check("at warm stop", weather.tempColor(23), "#FBBF24FF")
check("above ceiling clamps to red", weather.tempColor(50), "#F87171FF")
check("interpolated stop valid hex", string.match(weather.tempColor(19), "^#%x%x%x%x%x%xFF$") ~= nil, true)
check("light mode uses darker stops", weather.tempColor(23, true) ~= weather.tempColor(23, false), true)
check("light mode valid hex", string.match(weather.tempColor(19, true), "^#%x%x%x%x%x%xFF$") ~= nil, true)

-- ---- todayDot ----

do
    local day = { from = 0.2, to = 0.8, reading = { low = 10, high = 22 } }
    checkNear("midpoint of day", weather.todayDot(day, 16), 0.5)
    checkNear("at daily low", weather.todayDot(day, 10), 0.2)
    checkNear("at daily high", weather.todayDot(day, 22), 0.8)
    checkNear("below low clamped to from", weather.todayDot(day, 4), 0.2)
    checkNear("above high clamped to to", weather.todayDot(day, 30), 0.8)
    checkNear(
        "flat day centered",
        weather.todayDot({ from = 0.4, to = 0.6, reading = { low = 10, high = 10 } }, 10),
        0.5
    )
    check("missing temp is nil", weather.todayDot(day, nil), nil)
    check("missing reading is nil", weather.todayDot({ from = 0.2, to = 0.8 }, 15), nil)
end

-- ---- panel nil guard ----

check("panel nil model returns nil", weather.panel({} :: any, nil, 280), nil)

-- ---- panel with a forecast ----

do
    local host = require("./host")
    local panel = host.lib("mullion/weather-panel").panel
    -- Every text in the tree, each between spaces.
    local function texts(node: any): string
        if type(node) ~= "table" then
            return ""
        end
        local all = if type(node.text) == "string" then " " .. node.text .. " " else ""
        for _, child in ipairs(node) do
            all ..= texts(child)
        end
        return all
    end
    local function has(tree: string, text: string): boolean
        return string.find(tree, " " .. text .. " ", 1, true) ~= nil
    end
    local hours, days = {}, {}
    for index = 1, 7 do
        hours[index] = { label = "h" .. index, symbol = "sun.max", temp = index .. "°", condition = "Clear" }
        days[index] = {
            label = "d" .. index,
            symbol = "sun.max",
            condition = "Clear",
            rain = if index == 2 then "40%" else nil,
            low = "-3°",
            high = "9°",
            from = 0,
            to = 1,
            reading = { low = -3, high = 9 },
        }
    end
    local m: { [string]: any } = {
        place = "Belgrade",
        temp = "2°",
        symbol = "cloud",
        condition = "Cloudy",
        rain = "40% chance of rain",
        reading = { temp = 2, low = -3, high = 9, unit = "°C" },
        hours = hours,
        days = days,
        attribution = "Weather by Open-Meteo.com",
    }
    local drawn = texts(panel(host.ctx(), m, 280))
    for _, text in { "Belgrade", "2°", "H:9° L:-3°", "40% rain", "40%", "h5", "d5", "Weather by Open-Meteo.com" } do
        check("panel shows " .. text, has(drawn, text), true)
    end
    check("panel: five hours", has(drawn, "h6"), false)
    check("panel: five days", has(drawn, "d6"), false)
    -- The rain chance is 10 pt text: 4.5:1 on the panel in both appearances
    -- (its glass as measured on screen, over a bright and a dark wallpaper).
    local function luminance(r: number, g: number, b: number): number
        local function linear(v: number): number
            local c = v / 255
            return if c <= 0.03928 then c / 12.92 else ((c + 0.055) / 1.055) ^ 2.4
        end
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    end
    local function colorOf(node: any, text: string): string?
        if node.text == text then
            return node.color
        end
        for _, child in ipairs(node) do
            local found = if type(child) == "table" then colorOf(child, text) else nil
            if found then
                return found
            end
        end
        return nil
    end
    for appearance, back in { light = luminance(206, 194, 186), dark = luminance(35, 34, 48) } do
        local color = colorOf(panel(host.ctx({ appearance = appearance }), m, 280), "40%") or ""
        local rgb = tonumber(string.match(color, "^#(%x%x%x%x%x%x)") or "", 16)
        check("rain chance has its own color, " .. appearance, rgb ~= nil, true)
        local ink = if rgb then luminance(rgb // 65536, rgb // 256 % 256, rgb % 256) else back
        local contrast = (math.max(ink, back) + 0.05) / (math.min(ink, back) + 0.05)
        check("rain chance readable, " .. appearance, contrast >= 4.5, true)
    end
    m.stale = "Last update failed"
    drawn = texts(panel(host.ctx(), m, 280))
    check("panel: stale", has(drawn, "Last update failed"), true)
end

test.done("weather-panel")
