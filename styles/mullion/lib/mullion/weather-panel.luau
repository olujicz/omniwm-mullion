--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Weather popover matching native macOS 27 Weather menu bar popover: single
-- smoky Liquid Glass sheet with hairline dividers (no nested card boxes),
-- split city/temperature vs condition/H:L hero, 5-column hourly forecast
-- strip and the next days' ranges.

local glass = require("./glass")
-- The finished look (glass.look): lib/look.luau requires this file, so
-- it cannot be required back.
local L = glass.look

local weather = {}

-- Room the hero's right column (symbol, condition, H:L) takes, and what the
-- place name leaves for it and the gap beside it.
local HERO_RIGHT = 112
local PLACE_ROOM = 136
-- Room the stale warning's and the details' symbols take from their text.
local STALE_ROOM, DETAILS_ROOM = 24, 22
-- Hours in the hourly strip, and days in the daily list.
local HOURS, DAYS = 5, 5
-- The daily list's columns: day label, symbol, rain chance, low and high
-- (30 pt so negative double-digit temperatures fit), the gap between them,
-- and the least the range track between low and high takes.
local DAY_LABEL, DAY_SYMBOL, DAY_RAIN, DAY_TEMP, DAY_GAP = 52, 16, 28, 30, 6
local MIN_TRACK = 36
local RANGE_SLICES = 12
-- The rain chance: Apple Weather's cyan in Dark Mode, a deep blue in Light.
-- The accent was 2.3:1 on light glass, and this is 10 pt text.
local RAIN = table.freeze({ light = "#0038C4", dark = "#5AC8FA" })

-- Apple Weather temperature spectrum stops in °C (cool blue -> mint -> amber ->
-- orange -> coral red), paired for Dark and Light Mode (HIG › Liquid Glass ›
-- Rule 11: every custom color ships as a light/dark pair).
local TEMP_STOPS = table.freeze({
    table.freeze({ c = -5, r = 90, g = 200, b = 250 }),
    table.freeze({ c = 6, r = 56, g = 189, b = 248 }),
    table.freeze({ c = 15, r = 52, g = 211, b = 153 }),
    table.freeze({ c = 23, r = 251, g = 191, b = 36 }),
    table.freeze({ c = 31, r = 251, g = 146, b = 60 }),
    table.freeze({ c = 38, r = 248, g = 113, b = 113 }),
})
local TEMP_STOPS_LIGHT = table.freeze({
    table.freeze({ c = -5, r = 0, g = 122, b = 255 }),
    table.freeze({ c = 6, r = 10, g = 132, b = 214 }),
    table.freeze({ c = 15, r = 16, g = 152, b = 104 }),
    table.freeze({ c = 23, r = 217, g = 130, b = 0 }),
    table.freeze({ c = 31, r = 224, g = 92, b = 16 }),
    table.freeze({ c = 38, r = 215, g = 55, b = 55 }),
})

function weather.toCelsius(value: number, unit: string?): number
    if unit == "°F" then
        return (value - 32) * 5 / 9
    end
    return value
end

function weather.tempColor(celsius: number, light: boolean?): string
    local stops = if light then TEMP_STOPS_LIGHT else TEMP_STOPS
    local first = stops[1]
    if celsius <= first.c then
        return string.format("#%02X%02X%02XFF", first.r, first.g, first.b)
    end
    for index = 2, #stops do
        local lo, hi = stops[index - 1], stops[index]
        if celsius <= hi.c then
            local t = (celsius - lo.c) / (hi.c - lo.c)
            local r = math.round(lo.r + (hi.r - lo.r) * t)
            local g = math.round(lo.g + (hi.g - lo.g) * t)
            local b = math.round(lo.b + (hi.b - lo.b) * t)
            return string.format("#%02X%02X%02XFF", r, g, b)
        end
    end
    local last = stops[#stops]
    return string.format("#%02X%02X%02XFF", last.r, last.g, last.b)
end

-- Normalised 0..1 track position for Today's current-temperature dot along the
-- multi-day range scale; nil when numeric readings are unavailable.
function weather.todayDot(day: any, currentTemp: number?): number?
    if type(currentTemp) ~= "number" or type(day) ~= "table" or type(day.reading) ~= "table" then
        return nil
    end
    local low, high = day.reading.low, day.reading.high
    if type(low) ~= "number" or type(high) ~= "number" then
        return nil
    end
    local t = if high > low then math.clamp((currentTemp - low) / (high - low), 0, 1) else 0.5
    return math.clamp(day.from + t * (day.to - day.from), 0, 1)
end

-- Capsule range bar coloured by temperature span (HIG › Gauges: colour-coded
-- temperature gradient), masked cleanly to a 4 pt pill.
local function rangeBar(day: any, unit: string?, barX: number, barW: number, light: boolean?): Element
    local reading = day.reading
    if type(reading) ~= "table" or type(reading.low) ~= "number" or type(reading.high) ~= "number" then
        return ui.box { align = "leading", dx = barX, w = barW, h = 4, radius = 2, fill = "accent", decorative = true }
    end
    local lowC = weather.toCelsius(reading.low, unit)
    local highC = weather.toCelsius(reading.high, unit)
    if barW < 12 or math.abs(highC - lowC) < 2 then
        return ui.box {
            align = "leading",
            dx = barX,
            w = barW,
            h = 4,
            radius = 2,
            fill = weather.tempColor((lowC + highC) / 2, light),
            decorative = true,
        }
    end
    local slices: { [any]: any } = { w = barW, h = 4, gap = 0, decorative = true }
    local sliceW = barW / RANGE_SLICES
    for index = 1, RANGE_SLICES do
        local frac = (index - 0.5) / RANGE_SLICES
        local c = lowC + (highC - lowC) * frac
        slices[#slices + 1] = ui.box { w = sliceW, h = 4, fill = weather.tempColor(c, light), decorative = true }
    end
    local maskD = string.format("M2 0 H%.2f A2 2 0 0 1 %.2f 4 H2 A2 2 0 0 1 2 0 Z", barW - 2, barW - 2)
    return ui.stack {
        align = "leading",
        dx = barX,
        w = barW,
        h = 4,
        decorative = true,
        ui.path { d = maskD, viewBox = { 0, 0, barW, 4 }, w = barW, h = 4, mask = true },
        ui.row(slices),
    }
end

-- Returns nil when m is unavailable so default/lib/weather.luau falls back to
-- its standard "Unavailable" notice instead of indexing a nil model.
function weather.panel(ctx: Context, m: any, width: number)
    if type(m) ~= "table" then
        return nil
    end
    local titleRow = {
        gap = 4,
        L.text { text = m.place or "Weather", size = 14, weight = "semibold", maxWidth = width - PLACE_ROOM },
    }
    if m.place then
        titleRow[#titleRow + 1] = L.glyph { name = "location.fill", w = 11, h = 11, color = "foreground" }
    end
    local heroLeft = ui.column {
        gap = 0,
        grow = 1,
        center = false,
        ui.row(titleRow),
        L.text { text = m.temp, size = 34, weight = "regular", color = "foreground" },
    }

    local rightW = HERO_RIGHT
    local heroRight = {
        w = rightW,
        gap = 2,
        center = false,
        ui.row {
            w = rightW,
            ui.box { grow = 1 },
            L.glyph { name = m.symbol, w = 24, h = 24, color = "foreground" },
        },
        ui.row {
            w = rightW,
            ui.box { grow = 1 },
            L.rowTitle { text = m.condition, maxWidth = rightW, lines = 2 },
        },
    }
    local reading = m.reading
    local hiLo = if reading
            and type(reading.high) == "number"
            and type(reading.low) == "number"
        then string.format(
            "H:%s L:%s",
            string.format("%d°", math.round(reading.high)),
            string.format("%d°", math.round(reading.low))
        )
        elseif m.high and m.low then (m.high .. " " .. m.low)
        else nil
    if hiLo then
        heroRight[#heroRight + 1] = ui.row {
            w = rightW,
            ui.box { grow = 1 },
            L.text { text = hiLo, size = 12, weight = "semibold", color = "foreground/0.9", maxWidth = rightW },
        }
    end

    local rows =
        { w = glass.panelOuter(width), gap = 10, ui.row { w = width, gap = 8, heroLeft, ui.column(heroRight) } }

    local details = {}
    if m.feels then
        details[#details + 1] = m.feels
    end
    if m.rain then
        -- Tighten "0% chance of rain" -> "0% rain" so the details line fits
        -- cleanly on one line without orphan-wrapping "Wind 8 km/h".
        local rain = if type(m.rain) == "string" then string.gsub(m.rain, " chance of rain", " rain") else m.rain
        details[#details + 1] = rain
    end
    if m.wind then
        details[#details + 1] = m.wind
    end
    if m.stale then
        rows[#rows + 1] = glass.divider(ctx, width)
        rows[#rows + 1] = ui.row {
            w = width,
            gap = 8,
            L.glyph { name = "exclamationmark.triangle.fill", w = 15, h = 15, color = "warning" },
            L.text { text = m.stale, size = 12, weight = "medium", maxWidth = width - STALE_ROOM, lines = 2 },
        }
    elseif #details > 0 then
        rows[#rows + 1] = glass.divider(ctx, width)
        rows[#rows + 1] = ui.row {
            w = width,
            gap = 8,
            L.glyph { name = "thermometer.medium", w = 14, h = 14, color = "foreground/0.8" },
            L.text {
                text = table.concat(details, " · "),
                size = 12,
                color = "foreground/0.85",
                maxWidth = width - DETAILS_ROOM,
                lines = 2,
            },
        }
    end

    if #m.hours > 0 then
        rows[#rows + 1] = glass.divider(ctx, width)
        local colW = width / HOURS
        local strip = { w = width, gap = 0 }
        for index, hour in m.hours do
            if index > HOURS then
                break
            end
            strip[#strip + 1] = ui.column {
                w = colW,
                gap = 6,
                center = true,
                help = hour.condition,
                L.text {
                    text = hour.label,
                    size = 11,
                    weight = "semibold",
                    color = if index == 1 then "foreground" else "secondaryForeground",
                    maxWidth = colW,
                },
                L.glyph { name = hour.symbol, w = 20, h = 20, color = "foreground" },
                L.text { text = hour.temp, size = 13, weight = "semibold", maxWidth = colW },
            }
        end
        rows[#rows + 1] = ui.row(strip)
    end

    if #m.days > 0 then
        rows[#rows + 1] = glass.divider(ctx, width)
        local shown = math.min(#m.days, DAYS)
        local hasRain = false
        for index = 1, shown do
            local rain = m.days[index].rain
            if rain and rain ~= "" then
                hasRain = true
                break
            end
        end
        -- Reserve the rain column only when at least one shown day has rain.
        local fixed = DAY_LABEL + DAY_SYMBOL + (if hasRain then DAY_RAIN + DAY_GAP else 0) + DAY_TEMP * 2 + DAY_GAP * 4
        local track = math.max(MIN_TRACK, width - fixed)
        local unit = if reading and type(reading.unit) == "string" then reading.unit else nil
        local currentTemp = if reading and type(reading.temp) == "number" then reading.temp else nil
        local daily = { w = width, gap = DAY_GAP, center = false }
        local light = glass.isLight(ctx)
        for index = 1, shown do
            local day = m.days[index]
            local row = {
                w = width,
                gap = DAY_GAP,
                L.text { text = day.label, size = 12, weight = "medium", w = DAY_LABEL, maxWidth = DAY_LABEL },
                L.glyph {
                    name = day.symbol,
                    w = DAY_SYMBOL,
                    h = DAY_SYMBOL,
                    help = day.condition,
                    color = "foreground",
                },
            }
            if hasRain then
                row[#row + 1] = L.text {
                    text = day.rain or "",
                    size = 10,
                    weight = "semibold",
                    color = if light then RAIN.light else RAIN.dark,
                    w = DAY_RAIN,
                    maxWidth = DAY_RAIN,
                }
            end
            row[#row + 1] = ui.row {
                w = DAY_TEMP,
                ui.box { grow = 1 },
                L.text { text = day.low, size = 12, color = "secondaryForeground", maxWidth = DAY_TEMP },
            }
            local barW = math.clamp((day.to - day.from) * track, 4, track)
            local barX = math.clamp(day.from * track, 0, track - barW)
            local trackStack: { [any]: any } = {
                w = track,
                h = 6,
                ui.box { w = track, h = 4, radius = 2, fill = glass.emptyTrack(ctx), decorative = true },
                rangeBar(day, unit, barX, barW, light),
            }
            if index == 1 then
                local dotPos = weather.todayDot(day, currentTemp)
                if dotPos then
                    local dotX = math.clamp(dotPos * track - 3, 0, math.max(0, track - 6))
                    trackStack[#trackStack + 1] = ui.box {
                        align = "leading",
                        dx = dotX,
                        w = 6,
                        h = 6,
                        radius = 3,
                        fill = "#FFFFFFFF",
                        border = "background/0.55",
                        borderWidth = 1,
                        shadow = "shadow/0.22",
                        shadowRadius = 2,
                        decorative = true,
                    }
                end
            end
            row[#row + 1] = ui.stack(trackStack)
            row[#row + 1] = ui.row {
                w = DAY_TEMP,
                ui.box { grow = 1 },
                L.text { text = day.high, size = 12, weight = "semibold", maxWidth = DAY_TEMP },
            }
            daily[#daily + 1] = ui.row(row)
        end
        rows[#rows + 1] = ui.column(daily)
    end

    if m.attribution and m.attribution ~= "" then
        rows[#rows + 1] = glass.divider(ctx, width)
        rows[#rows + 1] = L.caption { text = m.attribution, maxWidth = width }
    end
    return L.panel(ctx, rows)
end

return table.freeze(weather)
