-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- One pill at the bottom of the vertical bar: a bare column, see look.pill
-- (AirPods get their own pill above it, see widgets/airpods). Alerts show
-- only when they matter (a meeting soon, another keyboard layout, heavy CPU,
-- memory pressure, hot CPU, a full disk, no network over Wi-Fi, Keep Awake
-- on, Secure Input on; the
-- camera sits with the microphone, see widgets/mic); below them sit the
-- batteries (see widgets/batteries), volume (headphones with battery when connected)
-- and now playing. Each button
-- opens the panel of the widget it stands for; those widgets stay in the bar
-- lanes but draw nothing (see lib/look.luau).
-- Settings (widgets/controls/settings.luau): mainLayout, batteryPercent,
-- cpuAlert, temperatureAlert, diskAlert, memoryAlert, meetingMinutes, wifiAlert,
-- volumeWithAirPods, keepAwake, secureInput.

local look = require("../lib/look")
local audio = require("../lib/audio")
local media = require("../lib/media")
local devices = require("../lib/mullion/devices")
local battery = require("../lib/battery")
local power = require("../lib/mullion/power")

-- Refresh every 2 s so the alerts follow the load.
interval = 2

-- Each alert shows from `show` and hides again below `show - margin`, so it
-- does not blink when a value hovers around one point; from `hot` (or from
-- `show`, if that is higher) it turns red. `option` names the setting that
-- moves `show`; 0 turns the alert off.
local ALERTS = {
    { key = "cpu", option = "cpuAlert", symbol = "cpu", show = 70, margin = 20, hot = 90, unit = "%", label = "CPU" },
    { key = "thermal", option = "temperatureAlert", symbol = "thermometer.medium", show = 95, margin = 7, hot = 100,
      unit = "°", label = "CPU temperature" },
    { key = "disk", option = "diskAlert", symbol = "internaldrive", show = 90, margin = 3, hot = 97, unit = "%",
      label = "Disk" },
}

-- A setting's value, or `default` when it is unset or of the wrong type.
local function setting(ctx, key: string, default: any): any
    local value = (ctx.data.settings or {})[key]
    return if type(value) == type(default) then value else default
end

-- Which alerts are showing, per display (bar monitor ID), for the
-- hysteresis above. A plain module table: it is bookkeeping, not view
-- state, so keeping it here never asks OmniShell to draw again.
local shownAlerts = {}

-- Next meeting: a chip from SOON minutes before it starts (the
-- meetingMinutes setting; 0 turns it off) until LATE minutes after; orange
-- in the last SOON_HOT minutes.
local SOON = 15
local SOON_HOT = 5
local LATE = 5

-- The keyboard layout you normally type in; any other shows a chip.
-- The mainLayout setting names it by input source ID (such as
-- "com.apple.keylayout.US"). Left empty, the first layout in System
-- Settings > Keyboard > Input Sources is the main one. A configured layout
-- that is not enabled shows no chip, since clicking it could not switch back.
local function mainLayout(ctx, layout)
    local wanted = (ctx.data.settings or {}).mainLayout
    if type(wanted) ~= "string" or wanted == "" then
        return layout.sources[1]
    end
    for _, entry in layout.sources do
        if entry.id == wanted then
            return entry
        end
    end
    return nil
end

local function slot(size: number, child, props)
    props = props or {}
    props.w = size
    props.h = math.round(size * 0.8)
    props.radius = look.tileRadius
    props.hover = look.controlHover
    -- Alerts come and go with a spring; buttons dip when pressed.
    look.presence(props)
    if props.onClick then
        look.pressable(props)
    end
    props[1] = child
    return ui.stack(props)
end

-- Symbol over a small caption, used by the alerts and the headphones.
-- text nil: the symbol alone, larger, centred in a plain slot (the room the
-- caption took goes to the symbol).
local CAPTIONLESS = 1.3

local function captioned(ctx, size: number, glyph: number, symbol: string, text: string?, color: string?, props)
    if not text then
        return slot(size, look.barGlyph(ctx, { name = symbol, size = glyph * CAPTIONLESS,
            color = color or look.controlTint }), props)
    end
    props.w = size
    props.gap = 1
    props.center = true
    props.radius = look.tileRadius
    props.hover = look.controlHover
    look.presence(props)
    if props.onClick then
        look.pressable(props)
    end
    props[1] = ui.box{ w = 1, h = 2 }
    props[2] = look.barGlyph(ctx, { name = symbol, size = glyph, color = color or look.controlTint })
    props[3] = ui.text{ text = text, size = 9, weight = "bold", color = color or "secondaryForeground" }
    props[4] = ui.box{ w = 1, h = 2 }
    return ui.column(props)
end

local function alertValue(ctx, key: string): number?
    if key == "thermal" then
        return ctx.select("thermal", "cpu")
    end
    return ctx.data[key]
end

-- The next timed calendar event within the chip window, if any.
local function nextMeeting(ctx)
    local data = ctx.data.calendar
    local soon = setting(ctx, "meetingMinutes", SOON)
    if not data or data.access ~= "full" or soon <= 0 then
        return nil
    end
    local now = ctx.data.seconds
    for _, event in data.events do
        if not event.allDay and event.start - now <= soon * 60 and now - event.start < LATE * 60
            and event["end"] > now then
            return event
        end
    end
    return nil
end

function render(ctx)
    local style = ctx.data.bar.style
    if not style.vertical then
        return ui.box{ w = 0, h = 0 }
    end
    local size = look.pillWidth(ctx) -- same inner width as the other panels
    local glyph = look.controlGlyph * look.scale(ctx)
    local items = { gap = 4, center = true }

    -- Window mode / prefix / paused: a tile at the top of the pill.
    local chip = look.modeChip(style, size)
    if chip then
        items[#items + 1] = chip
    end

    -- Alerts: only while a value is high; each opens system stats.
    local display = ctx.data.bar.monitorId
    local shown = shownAlerts[display]
    if not shown then
        shown = {}
        shownAlerts[display] = shown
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
            local color = if value >= math.max(alert.hot, show) then "red" else "orange"
            local text = tostring(math.round(value)) .. alert.unit
            items[#items + 1] = captioned(ctx, size, glyph, alert.symbol, text, color,
                { key = alert.key, onClick = "toggle-system-stats", help = omniwm.l10n(alert.label) .. " " .. text })
        end
    end

    -- Memory pressure, as macOS reports it, rather than how full memory is:
    -- macOS keeps memory full on purpose, so only pressure means trouble.
    local pressure = ctx.select("system", "memory", "pressure")
    if setting(ctx, "memoryAlert", true) and (pressure == "warning" or pressure == "critical") then
        local used = ctx.data.memory
        local text = if used then tostring(math.round(used)) .. "%" else "!"
        items[#items + 1] = captioned(ctx, size, glyph, "memorychip", text,
            if pressure == "critical" then "red" else "orange",
            { key = "memory", onClick = "toggle-system-stats",
              help = omniwm.l10n("Memory pressure: %@", omniwm.l10n(if pressure == "critical" then "Critical" else "Warning")) })
    end

    -- Next meeting: from SOON minutes before until LATE minutes after it starts.
    local event = nextMeeting(ctx)
    if event then
        local minutes = math.ceil((event.start - ctx.data.seconds) / 60)
        local text = if minutes <= 0 then omniwm.l10n("now") else omniwm.l10n("%lldm", minutes)
        local hot = minutes <= SOON_HOT
        items[#items + 1] = captioned(ctx, size, glyph, "calendar", text, if hot then "orange" else nil,
            { key = "meeting", onClick = "calendar open " .. event.id,
              help = event.title .. " · " .. event.time .. (if event.location then " · " .. event.location else "") })
    end

    -- Calendar not yet allowed: one button to ask (gone once answered).
    if ctx.data.calendar and ctx.data.calendar.access == "notDetermined" then
        items[#items + 1] = slot(size, look.barGlyph(ctx, { name = "calendar.badge.plus", size = glyph, color = "accent" }),
            { key = "calendar-access", onClick = "calendar authorize", help = omniwm.l10n("Allow calendar access for meeting reminders") })
    end

    -- Keyboard layout, while more than one is enabled: its short name, always
    -- shown; a click switches to the next layout, so the chip stays put.
    local layout = ctx.data.inputSource
    if layout and #layout.sources > 1 then
        local main = mainLayout(ctx, layout)
        local nextSource = layout.sources[1]
        for index, entry in layout.sources do
            if entry.id == layout.id then
                nextSource = layout.sources[index % #layout.sources + 1]
                break
            end
        end
        -- Amber like the other alerts away from the main layout; grey on it.
        local away = main ~= nil and layout.id ~= main.id
        items[#items + 1] = slot(size, ui.text{ text = layout.short, size = 11, weight = "bold",
                color = if away then "orange" else "secondaryForeground" },
            { key = "layout", onClick = "input-source select " .. nextSource.id,
              help = omniwm.l10n("%@ (click for %@)", layout.name, nextSource.name) })
    end

    -- Wi-Fi off or not connected while nothing else (such as Ethernet)
    -- connects the Mac: a grey slashed Wi-Fi; click for Wi-Fi settings.
    local wifi = ctx.data.wifi
    local link = ctx.select("connection", "kind")
    local otherLink = link ~= nil and link ~= "wifi" and link ~= "none"
    if setting(ctx, "wifiAlert", true) and wifi and (not wifi.power or not wifi.connected) and not otherLink then
        items[#items + 1] = slot(size, look.barGlyph(ctx, { name = "wifi.slash", size = glyph, color = "mutedForeground" }),
            { key = "wifi", onClick = "wifi settings",
              help = if wifi.power then omniwm.l10n("Wi-Fi not connected") else omniwm.l10n("Wi-Fi is off") })
    end

    -- Keep Awake (OmniWM menu > Keep Awake): a cup while sleep is blocked.
    if setting(ctx, "keepAwake", true) and ctx.select("awake", "on") == true then
        items[#items + 1] = slot(size, look.barGlyph(ctx, { name = "cup.and.saucer.fill", size = glyph, color = "orange" }),
            { key = "awake", help = omniwm.l10n("Keep Awake is on") })
    end

    -- Secure Input (a password field or an app that holds it): OmniWM's
    -- Option shortcuts are paused until it ends, so say why keys do nothing.
    if setting(ctx, "secureInput", true) and style.secureInput then
        items[#items + 1] = slot(size, look.barGlyph(ctx, { name = "lock.shield.fill", size = glyph, color = "orange" }),
            { key = "secure-input", help = omniwm.l10n("Secure Input is on: Option shortcuts are paused") })
    end

    -- Batteries: the Mac's own, on Macs with one, coloured when charging or
    -- low; on a Mac without one, the lowest connected device instead. Any
    -- other device at power.LOW or below adds an orange alert, except AirPods
    -- (their pill shows their battery while they are connected) and the
    -- headphones the volume button below shows with their battery (the sound
    -- output, not muted). Each opens the batteries panel.
    -- The batteryPercent setting (default on) puts the level under each
    -- battery symbol; off, the symbols stand alone and the tooltips keep it.
    local showPercent = setting(ctx, "batteryPercent", true)
    local function caption(text: string): string?
        return if showPercent then text else nil
    end
    local mac = battery.state(ctx)
    local others = power.devices(ctx)
    local shownDevice = nil
    -- The headphones whose battery the volume button shows, by name.
    local soundOutput
    for _, device in ctx.data.outputs or {} do
        if device.default then
            soundOutput = device
        end
    end
    local headphonesShown = soundOutput and soundOutput.transport == "bluetooth"
        and not devices.isAirPods(soundOutput) and not audio.state(ctx).muted
        and devices.battery(ctx, soundOutput) ~= nil and soundOutput.name or nil
    if mac then
        local color = if mac.charging then "green"
            elseif mac.level <= 10 then "red"
            elseif mac.low then "orange"
            else nil
        items[#items + 1] = captioned(ctx, size, glyph, mac.symbol, caption(mac.text .. "%"), color,
            { key = "battery", onClick = "shell toggle batteries", help = mac.percent })
    elseif others[1] then
        shownDevice = others[1]
        local level = math.round(shownDevice.level)
        items[#items + 1] = captioned(ctx, size, glyph, shownDevice.symbol, caption(tostring(level) .. "%"),
            if level <= power.LOW then "orange" else nil,
            { key = "battery", onClick = "shell toggle batteries", help = shownDevice.name .. " " .. tostring(level) .. "%" })
    end
    for _, device in others do
        if device ~= shownDevice and device.level <= power.LOW and device.name ~= headphonesShown
            and not string.find(device.symbol, "airpods", 1, true) then
            local level = tostring(math.round(device.level)) .. "%"
            -- Keyed by name, so each alert keeps its spring when the order changes.
            items[#items + 1] = captioned(ctx, size, glyph, device.symbol, caption(level), "orange",
                { key = "battery-low-" .. device.name, onClick = "shell toggle batteries",
                  help = device.name .. " " .. level })
        end
    end

    -- Volume: scroll changes it, middle click mutes or unmutes, click opens the
    -- panel. Bluetooth headphones show their own symbol and battery instead;
    -- AirPods keep the speaker here (volumeWithAirPods) and add their pill above.
    local volume = audio.state(ctx)
    local volumeProps = devices.volumeControls({ key = "volume", help = omniwm.l10n("Volume") })
    local output
    for _, device in ctx.data.outputs or {} do
        if device.default then
            output = device
        end
    end
    local battery = devices.battery(ctx, output)
    if devices.isAirPods(output) then
        -- AirPods: their battery and noise control are in the AirPods pill
        -- (widgets/airpods); the volume stays here unless turned off.
        if setting(ctx, "volumeWithAirPods", true) then
            -- A speaker with the level in its waves, not a second AirPods glyph.
            items[#items + 1] = slot(size, look.barGlyph(ctx, { name = audio.symbol(volume.volume, volume.muted), size = glyph,
                color = if volume.muted then "mutedForeground" else look.controlTint }), volumeProps)
        end
    elseif output and output.transport == "bluetooth" and not volume.muted then
        local symbol = devices.HEADPHONES[output.kind] or "headphones"
        volumeProps.help = output.name
        if battery then
            local low = battery <= 20
            volumeProps.help = output.name .. " " .. tostring(math.round(battery)) .. "%"
            items[#items + 1] = captioned(ctx, size, glyph, symbol, caption(tostring(math.round(battery)) .. "%"),
                if low then "orange" else nil, volumeProps)
        else
            items[#items + 1] = slot(size, look.barGlyph(ctx, { name = symbol, size = glyph, color = look.controlTint }),
                volumeProps)
        end
    else
        items[#items + 1] = slot(size, look.barGlyph(ctx, { name = volume.symbol, size = glyph,
            color = if volume.muted then "mutedForeground" else look.controlTint }), volumeProps)
    end

    local playing = media.state(ctx)
    if playing then
        -- Single fields, so playback-position updates do not redraw the pill.
        local artwork = ctx.select("media", "artwork")
        -- Artwork a little smaller than the column, so it weighs about as much
        -- as an app icon; it recedes while paused.
        local cover = size - 4
        local art = if artwork
            then ui.image{ image = artwork, w = cover, h = cover, radius = 6,
                opacity = if playing.playing then 1 else 0.6, animate = 0.2 }
            else ui.stack{ w = cover, h = cover, radius = 6, fill = "foreground/0.06",
                ui.icon{ app = ctx.select("media", "bundle"), w = cover * 0.7, h = cover * 0.7, placeholder = "music.note" } }
        items[#items + 1] = ui.column{ key = "media", w = size, gap = 4, center = true, radius = look.tileRadius,
            hover = look.controlHover, pressScale = 0.92, pressAnimate = look.spring,
            onClick = "shell toggle media", onRightClick = playing.toggle, help = playing.help,
            ui.box{ w = 1, h = 2 },
            -- Play state as a small dark disc on the artwork's corner, so the
            -- pill keeps even space above and below.
            ui.stack{ w = cover, h = cover, art,
                ui.stack{ align = "bottomTrailing", dx = 2, dy = 2, w = 13, h = 13, radius = 6.5,
                    fill = "background/0.85", border = "foreground/0.24", borderWidth = 0.5,
                    ui.symbol{ name = if playing.playing then "pause.fill" else "play.fill",
                        size = 6, color = "foreground" } } },
            ui.box{ w = 1, h = 2 } }
    end

    return look.pill(items, ctx)
end
