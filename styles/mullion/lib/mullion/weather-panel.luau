--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Weather popover matching native macOS 27 Weather menu bar popover: single
-- smoky Liquid Glass sheet with hairline dividers (no nested card boxes),
-- split city/temperature vs condition/H:L hero, 5-column hourly forecast
-- strip and the next days' ranges.

local glass = require("./glass")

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

-- L: the look table (lib/look.luau), passed in since look requires this.
function weather.panel(L: any, ctx: Context, m: any, width: number)
    local titleRow = { gap = 4,
        L.text{ text = m.place or "Weather", size = 14, weight = "semibold",
            maxWidth = width - PLACE_ROOM } }
    if m.place then
        titleRow[#titleRow + 1] = L.glyph{ name = "location.fill", w = 11, h = 11, color = "foreground" }
    end
    local heroLeft = ui.column{ gap = 0, grow = 1, center = false,
        ui.row(titleRow),
        L.text{ text = m.temp, size = 34, weight = "regular", color = "foreground" } }

    local rightW = HERO_RIGHT
    local heroRight = { w = rightW, gap = 2, center = false,
        ui.row{ w = rightW, ui.box{ grow = 1 },
            L.glyph{ name = m.symbol, w = 24, h = 24, color = "foreground" } },
        ui.row{ w = rightW, ui.box{ grow = 1 },
            L.text{ text = m.condition, size = 13, weight = "medium", maxWidth = rightW, lines = 2 } } }
    local reading = m.reading
    local hiLo = if reading and type(reading.high) == "number" and type(reading.low) == "number"
        then string.format("H:%s L:%s", string.format("%d°", math.round(reading.high)), string.format("%d°", math.round(reading.low)))
        elseif m.high and m.low then (m.high .. " " .. m.low)
        else nil
    if hiLo then
        heroRight[#heroRight + 1] = ui.row{ w = rightW, ui.box{ grow = 1 },
            L.text{ text = hiLo, size = 12, weight = "semibold", color = "foreground/0.9", maxWidth = rightW } }
    end

    local rows = { w = glass.panelOuter(width), gap = 10,
        ui.row{ w = width, gap = 8, heroLeft, ui.column(heroRight) } }

    local details = {}
    if m.feels then
        details[#details + 1] = m.feels
    end
    if m.rain then
        details[#details + 1] = m.rain
    end
    if m.wind then
        details[#details + 1] = m.wind
    end
    if m.stale then
        rows[#rows + 1] = glass.divider(ctx, width)
        rows[#rows + 1] = ui.row{ w = width, gap = 8,
            L.glyph{ name = "exclamationmark.triangle.fill", w = 15, h = 15, color = "warning" },
            L.text{ text = m.stale, size = 12, weight = "medium", maxWidth = width - STALE_ROOM, lines = 2 } }
    elseif #details > 0 then
        rows[#rows + 1] = glass.divider(ctx, width)
        rows[#rows + 1] = ui.row{ w = width, gap = 8,
            L.glyph{ name = "thermometer.medium", w = 14, h = 14, color = "foreground/0.8" },
            L.text{ text = table.concat(details, " · "), size = 12, color = "foreground/0.85",
                maxWidth = width - DETAILS_ROOM, lines = 2 } }
    end

    if #m.hours > 0 then
        rows[#rows + 1] = glass.divider(ctx, width)
        local colW = width / HOURS
        local strip = { w = width, gap = 0 }
        for index, hour in m.hours do
            if index > HOURS then
                break
            end
            strip[#strip + 1] = ui.column{ w = colW, gap = 6, center = true, help = hour.condition,
                L.text{ text = hour.label, size = 11, weight = "semibold",
                    color = if index == 1 then "foreground" else "secondaryForeground", maxWidth = colW },
                L.glyph{ name = hour.symbol, w = 20, h = 20, color = "foreground" },
                L.text{ text = hour.temp, size = 13, weight = "semibold", maxWidth = colW } }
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
        local fixed = DAY_LABEL + DAY_SYMBOL + (if hasRain then DAY_RAIN + DAY_GAP else 0) + DAY_TEMP * 2
            + DAY_GAP * 4
        local track = math.max(MIN_TRACK, width - fixed)
        local daily = { w = width, gap = DAY_GAP, center = false }
        for index = 1, shown do
            local day = m.days[index]
            local row = { w = width, gap = DAY_GAP,
                L.text{ text = day.label, size = 12, weight = "medium", w = DAY_LABEL, maxWidth = DAY_LABEL },
                L.glyph{ name = day.symbol, w = DAY_SYMBOL, h = DAY_SYMBOL, help = day.condition,
                    color = "foreground" } }
            if hasRain then
                row[#row + 1] = L.text{ text = day.rain or "", size = 10, weight = "semibold", color = "accent",
                    w = DAY_RAIN, maxWidth = DAY_RAIN }
            end
            row[#row + 1] = ui.row{ w = DAY_TEMP, ui.box{ grow = 1 },
                L.text{ text = day.low, size = 12, color = "secondaryForeground", maxWidth = DAY_TEMP } }
            local barW = math.clamp((day.to - day.from) * track, 4, track)
            local barX = math.clamp(day.from * track, 0, track - barW)
            row[#row + 1] = ui.stack{ w = track, h = 4, radius = 2, fill = glass.emptyTrack(ctx),
                ui.box{ align = "leading", dx = barX, w = barW, h = 4, radius = 2, fill = "accent" } }
            row[#row + 1] = ui.row{ w = DAY_TEMP, ui.box{ grow = 1 },
                L.text{ text = day.high, size = 12, weight = "semibold", maxWidth = DAY_TEMP } }
            daily[#daily + 1] = ui.row(row)
        end
        rows[#rows + 1] = ui.column(daily)
    end

    if m.attribution and m.attribution ~= "" then
        rows[#rows + 1] = glass.divider(ctx, width)
        rows[#rows + 1] = L.text{ text = m.attribution, size = 11, color = "secondaryForeground", maxWidth = width }
    end
    return L.panel(ctx, rows)
end

return table.freeze(weather)
