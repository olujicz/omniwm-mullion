-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Vertical Live Activity capsule (center lane, iPhone Duo Dynamic Island
-- model): invisible at rest so the bar keeps calm negative space between
-- Workspaces and System/Clock. Morphs in only while a live activity or alert
-- is active: window/keyboard mode, high CPU/temperature/disk, memory pressure,
-- upcoming meeting, Wi-Fi outage (when Wi-Fi isn't shown in the System
-- capsule), Keep Awake, Secure Input, or Now Playing.
-- Settings (widgets/live/settings.luau): cpuAlert, temperatureAlert, diskAlert,
-- memoryAlert, meetingMinutes, wifiAlert, keepAwake, secureInput.

local look = require("../lib/look")
local media = require("../lib/media")
local gauges = require("../lib/mullion/gauges")
local glass = require("../lib/mullion/glass")
local hold = require("../lib/mullion/media-hold")
local meetings = require("../lib/mullion/meetings")
local menubar = require("../lib/mullion/menubar")
local util = require("../lib/mullion/util")

-- No declared interval: reading the sampled stats already refreshes every
-- 2 s, and with the alerts off a declared one would wake every 2 s for a
-- clock that changes once a minute.

local ALERTS = {
    { key = "cpu", option = "cpuAlert", symbol = "cpu", show = 70, margin = 20, hot = 90, unit = "%", label = "CPU" },
    { key = "thermal", option = "temperatureAlert", symbol = "thermometer.medium", show = 95, margin = 7, hot = 100,
      unit = "°", label = "CPU temperature" },
    { key = "disk", option = "diskAlert", symbol = "internaldrive", show = 90, margin = 3, hot = 97, unit = "%",
      label = "Disk" },
}

local SOON = 15
local SOON_HOT = 5
local LATE = 5

local setting, slot, captioned = util.setting, util.slot, util.captioned

local function alertValue(ctx, key: string): number?
    if key == "thermal" then
        return ctx.select("thermal", "cpu")
    end
    return ctx.data[key]
end

local function nextMeeting(ctx)
    local soon = setting(ctx, "meetingMinutes", SOON)
    if soon <= 0 then
        return nil
    end
    local data = ctx.data.calendar
    if not data or data.access ~= "full" then
        return nil
    end
    -- os.time(), not ctx.data.seconds: ctx.data.clock redraws once a minute.
    local _ = ctx.data.clock
    local now = os.time()
    for _, event in data.events do
        if not event.allDay and event.start - now <= soon * 60 and now - event.start < LATE * 60
            and event["end"] > now then
            return event
        end
    end
    return nil
end

local function alertGaugeTile(ctx, size: number, key: string, fraction: number, valueText: string, symbol: string,
    color: string, props)
    local ringSize = gauges.ringSize(size)
    props.key = key
    props.h = size
    local ring = gauges.open(ctx, {
        key = key,
        size = ringSize,
        fraction = fraction,
        color = color,
        center = gauges.valueLabel(valueText, ringSize, color),
        badge = gauges.badgeSymbol(symbol, ringSize, color),
    })
    return slot(size, ring, props, ctx)
end

local function addAlerts(ctx, items, size: number, glyph: number)
    local vertical = look.isVertical(ctx)
    local shown = ctx.state.shownAlerts
    if not shown then
        shown = {}
        ctx.state.shownAlerts = shown
    end
    for _, alert in ALERTS do
        local show = setting(ctx, alert.option, alert.show)
        local value = if show > 0 then alertValue(ctx, alert.key) else nil
        if show <= 0 then
            shown[alert.key] = nil
        elseif value then
            shown[alert.key] = if shown[alert.key] then value >= show - alert.margin else value >= show
        end
        if shown[alert.key] and value then
            local color = if value >= math.max(alert.hot, show) then "error" else "warning"
            local text = if alert.unit == "%" then ctx.format.percent(value / 100)
                else ctx.format.number(math.round(value), 0) .. alert.unit
            if vertical then
                local fraction = if alert.key == "thermal" then gauges.thermalFraction(value) else value / 100
                local valueText = if alert.unit == "%" then tostring(math.round(value)) else text
                items[#items + 1] = alertGaugeTile(ctx, size, alert.key, fraction, valueText, alert.symbol, color, {
                    fill = look.statusFill(color, "alert"),
                    hover = color .. "/0.22",
                    pressFill = color .. "/0.28",
                    onClick = "toggle-system-stats",
                    help = alert.label .. " " .. text,
                })
            else
                items[#items + 1] = captioned(ctx, size, glyph, alert.symbol, text, color,
                    { key = alert.key, fill = look.statusFill(color, "alert"),
                      hover = color .. "/0.22", pressFill = color .. "/0.28",
                      onClick = "toggle-system-stats",
                      help = alert.label .. " " .. text })
            end
        end
    end

    local pressure = setting(ctx, "memoryAlert", true) and ctx.select("system", "memory", "pressure")
    if pressure == "warning" or pressure == "critical" then
        local used = ctx.data.memory
        local text = if used then ctx.format.percent(used / 100) else "!"
        local color = if pressure == "critical" then "error" else "warning"
        local help = string.format("Memory pressure: %s", if pressure == "critical" then "Critical" else "Warning")
        if vertical then
            local fraction = if used then used / 100 elseif pressure == "critical" then 0.95 else 0.78
            local valueText = if used then tostring(math.round(used)) else "!"
            items[#items + 1] = alertGaugeTile(ctx, size, "memory", fraction, valueText, "memorychip", color, {
                fill = look.statusFill(color, "alert"),
                hover = color .. "/0.22",
                pressFill = color .. "/0.28",
                onClick = "toggle-system-stats",
                help = help,
            })
        else
            items[#items + 1] = captioned(ctx, size, glyph, "memorychip", text, color,
                { key = "memory", fill = look.statusFill(color, "alert"),
                  hover = color .. "/0.22", pressFill = color .. "/0.28",
                  onClick = "toggle-system-stats",
                  help = help })
        end
    end

    local event = nextMeeting(ctx)
    if event then
        local soon = setting(ctx, "meetingMinutes", SOON)
        local remaining = event.start - os.time()
        local minutes = math.ceil(remaining / 60)
        local text = if minutes <= 0 then "now" else string.format("%dm", minutes)
        local hot = minutes <= SOON_HOT
        local callUrl = meetings.link(meetings.list(ctx), event)
        local help = event.title .. " · " .. event.time
            .. (if event.location and event.location ~= "" then " · " .. event.location else "")
            .. (if callUrl then " (right-click to join)" else "")
        local onRightClick = if callUrl then function() omniwm.open(callUrl) end else nil
        if vertical then
            local liveCall = minutes <= 0 and callUrl ~= nil
            local ringColor = if liveCall then "success"
                elseif hot then "warning"
                elseif callUrl then "accent"
                else look.controlTint
            local fill = if liveCall then look.statusFill("success", "privacy")
                elseif hot then look.statusFill("warning", "alert")
                else nil
            local hover = if liveCall then "success/0.24" elseif hot then "warning/0.22" else nil
            local pressFill = if liveCall then "success/0.30" elseif hot then "warning/0.28" else nil
            items[#items + 1] = alertGaugeTile(ctx, size, "meeting", gauges.meetingFraction(remaining, soon), text,
                if callUrl then "video.fill" else "calendar", ringColor, {
                    fill = fill,
                    hover = hover,
                    pressFill = pressFill,
                    onClick = "calendar open " .. event.id,
                    onRightClick = onRightClick,
                    help = help,
                })
        else
            items[#items + 1] = captioned(ctx, size, glyph, if callUrl then "video.fill" else "calendar", text,
                if hot then "warning" else nil,
                { key = "meeting", fill = if hot then look.statusFill("warning", "alert") else nil,
                  hover = if hot then "warning/0.22" else nil, pressFill = if hot then "warning/0.28" else nil,
                  onClick = "calendar open " .. event.id, onRightClick = onRightClick,
                  help = help })
        end
    end

    if setting(ctx, "meetingMinutes", SOON) > 0 and ctx.select("calendar", "access") == "notDetermined" then
        items[#items + 1] = slot(size, look.barGlyph(ctx, { name = "calendar.badge.plus", size = glyph, color = "accent" }),
            { key = "calendar-access", h = size, onClick = "calendar authorize", help = "Allow calendar access for meeting reminders" }, ctx)
    end
end

local function addLiveStatus(ctx, items, size: number, glyph: number)
    -- Skip the Wi-Fi outage alert when the System capsule already shows Wi-Fi.
    if setting(ctx, "wifiAlert", true) and not menubar.shows(ctx, "wifi") then
        local power = ctx.select("wifi", "power")
        if power ~= nil and (not power or not ctx.select("wifi", "connected")) then
            local link = ctx.select("connection", "kind")
            if link == nil or link == "wifi" or link == "none" then
                items[#items + 1] = slot(size, look.barGlyph(ctx, { name = "wifi.slash", size = glyph, color = "warning" }),
                    { key = "wifi", h = size, fill = look.statusFill("warning", "alert"),
                      hover = "warning/0.22", pressFill = "warning/0.28",
                      onClick = "wifi settings",
                      help = if power then "Wi-Fi not connected" else "Wi-Fi is off" }, ctx)
            end
        end
    end

    if setting(ctx, "keepAwake", true) and ctx.select("awake", "on") == true then
        items[#items + 1] = slot(size, look.barGlyph(ctx, { name = "cup.and.saucer.fill", size = glyph, color = "warning" }),
            { key = "awake", h = size, fill = look.statusFill("warning", "alert"),
              hover = "warning/0.22", pressFill = "warning/0.28",
              onClick = "shell menu",
              help = "Keep Awake is on (click for menu)" }, ctx)
    end

    if setting(ctx, "secureInput", true) and ctx.select("bar", "style", "secureInput") then
        items[#items + 1] = slot(size, look.barGlyph(ctx, { name = "lock.shield.fill", size = glyph, color = "warning" }),
            { key = "secure-input", h = size, fill = look.statusFill("warning", "alert"),
              hover = "warning/0.22", pressFill = "warning/0.28",
              onClick = "shell menu",
              help = "Secure Input is on: Option shortcuts are paused" }, ctx)
    end
end

local EQ_MASK = "M0 0 H1 V1 H0 Z"
local MINI_EQ_SPEC = table.freeze({
    table.freeze({ lo = 0.72, hi = 0.16, period = 0.74 }),
    table.freeze({ lo = 0.76, hi = 0.04, period = 0.56 }),
    table.freeze({ lo = 0.68, hi = 0.24, period = 0.88 }),
})

-- Mini 3-bar GPU-looped waveform for the Now Playing orb's playing badge
-- (iPhone Duo / Dynamic Island model: unmistakably shows active playback
-- instead of an ambiguous play triangle, with zero extra Lua redraws).
local function miniWaveform(badgeSize: number)
    local barH = math.max(5.5, math.round(badgeSize * 0.50 * 2) / 2)
    local barW = math.max(1.3, math.round(badgeSize * 0.115 * 10) / 10)
    local gap = math.max(0.9, math.round(badgeSize * 0.08 * 10) / 10)
    local eqW = barW * 3 + gap * 2
    local row: { [any]: any } = { key = "media-eq-bars", w = eqW, h = barH, gap = gap, center = false, decorative = true }
    for index, spec in MINI_EQ_SPEC do
        row[#row + 1] = ui.box{
            key = "media-eq-bar-" .. tostring(index),
            w = barW,
            h = barH,
            radius = barW / 2,
            fill = "foreground",
            dy = 0,
            loop = { dy = { barH * spec.lo, barH * spec.hi, spec.period } },
            decorative = true,
        }
    end
    return ui.stack{
        key = "media-eq-clip",
        w = eqW,
        h = barH,
        decorative = true,
        ui.path{ key = "media-eq-mask", d = EQ_MASK, viewBox = { 0, 0, 1, 1 }, w = eqW, h = barH, mask = true },
        ui.row(row),
    }
end

-- The media to draw, steadied across song switches (lib/mullion/media-hold).
-- Read artwork and timing from ctx.data.media directly (like media.model)
-- rather than ctx.select("media", "artwork"), which does not deliver artwork
-- updates to the bar tile.
local function stabilizedMedia(ctx)
    local raw = media.state(ctx)
    if raw then
        local data = ctx.data.media
        raw.album = if data then data.album else ctx.select("media", "album")
        raw.bundle = if data then data.bundle else ctx.select("media", "bundle")
        raw.artwork = if data then data.artwork else nil
        if data then
            raw.duration = data.duration
            raw.elapsed = data.elapsed
            raw.sampledAt = data.sampledAt
            raw.rate = data.rate
        end
    end
    return hold.media(ctx, "mediaHold", raw)
end

local function addMedia(ctx, items, size: number)
    local playing = stabilizedMedia(ctx)
    if not playing then
        return
    end
    local fraction = gauges.mediaFraction(playing)
    -- When track timing is known, inset the artwork slightly so a thin
    -- monochrome perimeter ring tracks progress concentrically around it; live
    -- streams without duration fill the full 36 pt circle.
    local cover = if fraction ~= nil then (size - (if size < 30 then 5 else 6)) else size
    local artRadius = cover / 2
    local opacity = if playing.playing then 1 else 0.72
    -- Keep one stable ui.image slot instead of re-keying per cover: OmniShell
    -- runs a single native CATransition(.fade) directly from old cover to new
    -- cover with no exiting/entering double motion.
    local artStack: { [any]: any } = {
        key = "media-art-frame",
        w = cover,
        h = cover,
        radius = artRadius,
        opacity = opacity,
        animate = look.gentle,
        ui.stack{ key = "media-art-fallback", w = cover, h = cover, radius = artRadius, fill = "foreground/0.06",
            ui.icon{ app = playing.bundle, w = math.round(cover * 0.62), h = math.round(cover * 0.62),
                placeholder = "music.note" } },
    }
    if playing.artwork then
        artStack[#artStack + 1] = ui.image{ key = "media-art", image = playing.artwork,
            w = cover, h = cover, radius = artRadius,
            animate = hold.ART_FADE, appear = hold.ART_PRESENCE, exit = hold.ART_PRESENCE,
            pulse = hold.breath("art-breath:", playing.artwork, 0.04) }
    end
    local artFrame = ui.stack(artStack)
    local badgeSize = if size < 30 then math.max(10, math.round(size * 0.38)) else math.max(12, math.round(size * 0.39))
    local badgeContent = if playing.playing
        then miniWaveform(badgeSize)
        else ui.symbol{ key = "media-badge-pause", name = "pause.fill",
            size = badgeSize * 0.48, color = "foreground/0.88",
            pulse = look.bounce("pause"), decorative = true }
    local orb: { [any]: any } = { w = size, h = size, artFrame }
    if fraction ~= nil then
        local ringColor = if playing.playing then "foreground/0.86" else "secondaryForeground/0.55"
        orb[#orb + 1] = gauges.perimeterRing(ctx, {
            key = "media",
            size = size,
            fraction = fraction,
            color = ringColor,
        })
    end
    local inset = if fraction ~= nil then 0 else -1
    orb[#orb + 1] = ui.stack{ key = "media-badge", align = "bottomTrailing", dx = inset, dy = inset,
        w = badgeSize, h = badgeSize, radius = badgeSize / 2, fill = "background/0.88",
        shadow = glass.BADGE_SHADOW, shadowRadius = glass.BADGE_SHADOW_RADIUS,
        badgeContent }
    local artWithBadge = ui.stack(orb)
    local toggle = hold.toggle(playing, playing.toggle)
    if not look.isVertical(ctx) then
        local titleSize = math.max(11, look.barTextSize(ctx) - 1)
        local row: { [any]: any } = { key = "media", h = size, gap = 6,
            radius = size / 2, hover = look.controlHover,
            onClick = ui.popout, popout = true, onRightClick = toggle, help = playing.help,
            artWithBadge }
        if playing.title ~= nil and playing.title ~= "" then
            row[#row + 1] = look.text{ text = playing.title, size = titleSize, weight = "medium",
                color = if playing.playing then "foreground/0.92" else "secondaryForeground",
                maxWidth = math.round(120 * look.scale(ctx)) }
            row[#row + 1] = ui.box{ w = 3, h = 1 }
        end
        items[#items + 1] = ui.row(look.presence(look.pressable(row)))
        return
    end
    items[#items + 1] = ui.stack(look.presence(look.pressable({ key = "media", w = size, h = size,
        radius = size / 2, hover = look.controlHover,
        onClick = ui.popout, popout = true, onRightClick = toggle, help = playing.help,
        artWithBadge })))
end

function render(ctx)
    local size = look.pillWidth(ctx)
    local glyph = look.controlGlyph * look.scale(ctx)
    local items = { gap = 2, center = true }

    local chip = look.modeChip({ keyboardMode = ctx.select("bar", "style", "keyboardMode") }, size)
    if chip then
        items[#items + 1] = chip
    end

    addAlerts(ctx, items, size, glyph)
    addLiveStatus(ctx, items, size, glyph)
    local statusCount = #items

    addMedia(ctx, items, size)

    util.insertDivider(ctx, items, statusCount, size, "live-divider")

    if #items == 0 then
        return ui.box{ w = 0, h = 0 }
    end
    -- A lone single-symbol Live Activity (window mode, Keep Awake, Secure
    -- Input, Wi-Fi alert) renders as a round orb.
    util.loneOrb(items, size)
    return look.pill(items, ctx)
end

function popout(ctx)
    return look.mediaPanel(ctx, media.model(ctx))
end
