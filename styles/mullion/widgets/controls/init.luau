-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- One pill at the bottom of the vertical bar: a bare column, see look.pill
-- (AirPods get their own pill above it, see widgets/helper). Alerts show
-- only when they matter (a meeting soon, another keyboard layout, heavy CPU,
-- memory pressure, hot CPU, a full disk, no network over Wi-Fi, Keep Awake
-- on, Secure Input on; the
-- camera sits with the microphone, see widgets/mic); below them sit the
-- batteries (see widgets/batteries), volume (headphones with battery when connected)
-- and now playing. Each button opens its panel as this widget's own popout,
-- so the panel appears next to the tile clicked; the batteries, volume and
-- media widgets stay in the bar lanes, drawing nothing, for "shell toggle".
-- Settings (widgets/controls/settings.luau): mainLayout, batteryPercent,
-- cpuAlert, temperatureAlert, diskAlert, memoryAlert, meetingMinutes, wifiAlert,
-- volumeWithAirPods, keepAwake, secureInput.

local look = require("../lib/look")
local audio = require("../lib/audio")
local media = require("../lib/media")
local devices = require("../lib/mullion/devices")
local battery = require("../lib/battery")
local power = require("../lib/mullion/power")
local util = require("../lib/mullion/util")
local batteriesPanel = require("../lib/mullion/batteries-panel")
local meetings = require("../lib/mullion/meetings")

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

local setting = util.setting

-- A tile that opens `panel` (see popout below) next to itself: the click
-- names the panel first, then OmniWM opens this widget's popout anchored at
-- the tile. "shell toggle <widget>" would open it at that widget's own,
-- hidden place in the bar instead.
local function opens(props, panel: string)
    props.onClick = function(next) next.state.panel = panel end
    props.popout = true
    return props
end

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
    local wanted = setting(ctx, "mainLayout", "")
    if wanted == "" then
        return layout.sources[1]
    end
    for _, entry in layout.sources do
        if entry.id == wanted then
            return entry
        end
    end
    return nil
end

-- Tiles in this pill come and go with a spring (alerts, batteries).
local function slot(size: number, child, props)
    return look.tile(size, child, look.presence(props or {}))
end

local function captioned(ctx, size: number, glyph: number, symbol: string, text: string?, color: string?, props)
    return look.captionedTile(ctx, size, glyph, symbol, text, color, look.presence(props))
end

local function alertValue(ctx, key: string): number?
    if key == "thermal" then
        return ctx.select("thermal", "cpu")
    end
    return ctx.data[key]
end

-- The next timed calendar event within the chip window, if any.
local function nextMeeting(ctx)
    local soon = setting(ctx, "meetingMinutes", SOON)
    if soon <= 0 then
        return nil
    end
    local data = ctx.data.calendar
    if not data or data.access ~= "full" then
        return nil
    end
    -- os.time(), not ctx.data.seconds: reading that feed would redraw the
    -- whole pill on every timed update. The clock text changes once a
    -- minute, so reading it redraws the pill as often as the chip's
    -- minutes change, even with every timed alert turned off.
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

-- Alerts: CPU, temperature and disk while high (with hysteresis), memory
-- pressure, the next meeting and calendar access.
local function addAlerts(ctx, items, size: number, glyph: number)
    -- Which alerts are showing, for the hysteresis above. ctx.state is
    -- already per display and placement, and goes with them, so nothing
    -- piles up when a display's ID changes after it reconnects. Changed
    -- during render, not in a callback, so it asks for no extra redraw.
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
            items[#items + 1] = captioned(ctx, size, glyph, alert.symbol, text, color,
                { key = alert.key, fill = color .. "/0.14", onClick = "toggle-system-stats",
                  help = omniwm.l10n(alert.label) .. " " .. text })
        end
    end

    -- Memory pressure, as macOS reports it, rather than how full memory is:
    -- macOS keeps memory full on purpose, so only pressure means trouble.
    local pressure = setting(ctx, "memoryAlert", true) and ctx.select("system", "memory", "pressure")
    if pressure == "warning" or pressure == "critical" then
        local used = ctx.data.memory
        local text = if used then ctx.format.percent(used / 100) else "!"
        local color = if pressure == "critical" then "error" else "warning"
        items[#items + 1] = captioned(ctx, size, glyph, "memorychip", text, color,
            { key = "memory", fill = color .. "/0.14", onClick = "toggle-system-stats",
              help = omniwm.l10n("Memory pressure: %@", omniwm.l10n(if pressure == "critical" then "Critical" else "Warning")) })
    end

    -- Next meeting: from SOON minutes before until LATE minutes after it starts.
    local event = nextMeeting(ctx)
    if event then
        local minutes = math.ceil((event.start - os.time()) / 60)
        local text = if minutes <= 0 then omniwm.l10n("now") else omniwm.l10n("%lldm", minutes)
        local hot = minutes <= SOON_HOT
        items[#items + 1] = captioned(ctx, size, glyph, "calendar", text, if hot then "warning" else nil,
            { key = "meeting", fill = if hot then "warning/0.14" else nil, onClick = "calendar open " .. event.id,
              help = event.title .. " · " .. event.time .. (if event.location then " · " .. event.location else "") })
    end

    -- Calendar not yet allowed: one button to ask (gone once answered).
    if ctx.select("calendar", "access") == "notDetermined" then
        items[#items + 1] = slot(size, look.barGlyph(ctx, { name = "calendar.badge.plus", size = glyph, color = "accent" }),
            { key = "calendar-access", onClick = "calendar authorize", help = omniwm.l10n("Allow calendar access for meeting reminders") })
    end
end

-- Status chips: keyboard layout, Wi-Fi, Keep Awake and Secure Input.
local function addStatus(ctx, items, size: number, glyph: number)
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
        -- Concentric macOS 27 over-glass pill for the keyboard layout (soft
        -- neutral pill on main layout, warm amber pill when away) so its
        -- curves harmonize with the semicircular top of the Controls capsule.
        -- Left-click cycles to the next layout; right-click opens the menu.
        local away = main ~= nil and layout.id ~= main.id
        local hairline = look.hairlineFor(ctx)
        items[#items + 1] = slot(size,
            ui.stack{ w = size - 6, h = 17, radius = 8.5,
                fill = if away then "warning/0.20" else "foreground/0.12",
                border = if away then "warning/0.50" else nil,
                borderWidth = if away then hairline else nil,
                ui.text{ text = layout.short, size = 9.5, weight = "semibold", style = "rounded",
                    color = if away then "warning" else "foreground/0.92", maxWidth = size - 10 } },
            { key = "layout", onClick = "input-source select " .. nextSource.id, onRightClick = ui.popout,
              -- The right button names the panel as it goes down, before
              -- onRightClick opens the popout.
              onPress = function(next, event)
                  if event.button == "right" and event.phase == "down" then
                      next.state.panel = "layout"
                  end
              end,
              help = omniwm.l10n("%@ (click for %@)", layout.name, nextSource.name) })
    end

    -- Wi-Fi off or not connected while nothing else (such as Ethernet)
    -- connects the Mac: a grey slashed Wi-Fi; click for Wi-Fi settings.
    -- Single fields, so signal and channel changes do not redraw the pill.
    if setting(ctx, "wifiAlert", true) then
        local power = ctx.select("wifi", "power")
        if power ~= nil and (not power or not ctx.select("wifi", "connected")) then
            local link = ctx.select("connection", "kind")
            if link == nil or link == "wifi" or link == "none" then
                items[#items + 1] = slot(size, look.barGlyph(ctx, { name = "wifi.slash", size = glyph, color = look.controlTint }),
                    { key = "wifi", onClick = "wifi settings",
                      help = if power then omniwm.l10n("Wi-Fi not connected") else omniwm.l10n("Wi-Fi is off") })
            end
        end
    end

    -- Keep Awake (OmniWM menu > Keep Awake): a cup while sleep is blocked.
    if setting(ctx, "keepAwake", true) and ctx.select("awake", "on") == true then
        items[#items + 1] = slot(size, look.barGlyph(ctx, { name = "cup.and.saucer.fill", size = glyph, color = "warning" }),
            { key = "awake", help = omniwm.l10n("Keep Awake is on") })
    end

    -- Secure Input (a password field or an app that holds it): OmniWM's
    -- Option shortcuts are paused until it ends, so say why keys do nothing.
    -- A click opens the OmniWM menu, whose Secure Input item explains it and
    -- names the app macOS reports as holding it.
    if setting(ctx, "secureInput", true) and ctx.select("bar", "style", "secureInput") then
        items[#items + 1] = slot(size, look.barGlyph(ctx, { name = "lock.shield.fill", size = glyph, color = "warning" }),
            { key = "secure-input", onClick = "shell menu",
              help = omniwm.l10n("Secure Input is on: Option shortcuts are paused") })
    end
end

-- Batteries: the Mac's own, on Macs with one, coloured when charging or
-- low; on a Mac without one, the lowest connected device instead. Any
-- other device at power.LOW or below adds an alert, except AirPods
-- (their pill shows their battery while they are connected) and the
-- headphones the volume button shows with their battery (the sound
-- output, not muted). Each opens the batteries panel. Every tile here shows
-- a battery symbol filled to the level, whatever the device: the panel and
-- the tooltip name it.
-- The batteryPercent setting (default on) puts the level under each
-- battery symbol; off, the symbols stand alone and the tooltips keep it.
local function addBatteries(ctx, items, size: number, glyph: number, caption, output, muted: boolean)
    local mac = battery.state(ctx)
    local others = power.devices(ctx)
    local shownDevice = nil
    -- The headphones whose battery the volume button shows, by name.
    local headphonesShown = output and output.transport == "bluetooth"
        and not devices.isAirPods(output) and not muted
        and devices.battery(ctx, output) ~= nil and output.name or nil
    if mac then
        items[#items + 1] = captioned(ctx, size, glyph, mac.symbol, caption(mac.percent),
            power.tint(mac.level, mac.charging),
            opens({ key = "battery", help = mac.percent }, "batteries"))
    elseif others[1] then
        shownDevice = others[1]
        local level = ctx.format.percent(shownDevice.level / 100)
        items[#items + 1] = captioned(ctx, size, glyph, look.batterySymbol(shownDevice.level, shownDevice.charging), caption(level),
            power.tint(shownDevice.level, shownDevice.charging),
            opens({ key = "battery", help = shownDevice.name .. " " .. level }, "batteries"))
    end
    for _, device in others do
        if device ~= shownDevice and device.level <= power.LOW and device.name ~= headphonesShown
            and not device.airpods then
            local level = ctx.format.percent(device.level / 100)
            -- Keyed by name, so each alert keeps its spring when the order changes.
            items[#items + 1] = captioned(ctx, size, glyph, look.batterySymbol(device.level, device.charging), caption(level),
                power.tint(device.level, device.charging),
                opens({ key = "battery-low-" .. device.name, help = device.name .. " " .. level }, "batteries"))
        end
    end
end

-- Volume: scroll changes it, middle click mutes or unmutes, click opens the
-- panel. Bluetooth headphones show their own symbol and battery instead;
-- AirPods keep the speaker here (volumeWithAirPods) and add their pill above.
local function addVolume(ctx, items, size: number, glyph: number, caption, output, volume)
    local volumeProps = devices.volumeControls({ key = "volume", help = omniwm.l10n("Volume") }, true)
    if devices.isAirPods(output) then
        -- AirPods: their battery and noise control are in the AirPods pill
        -- (lib/mullion/airpods.luau); the volume stays here unless turned off.
        if setting(ctx, "volumeWithAirPods", true) then
            -- A speaker with the level in its waves, not a second AirPods glyph.
            items[#items + 1] = slot(size, look.barGlyph(ctx, { name = audio.symbol(volume.volume, volume.muted), size = glyph,
                color = if volume.muted then "secondaryForeground" else look.controlTint,
                pulse = look.bounce(if volume.muted then "muted" else "on") }), volumeProps)
        end
    elseif output and output.transport == "bluetooth" and not volume.muted then
        local symbol = devices.HEADPHONES[output.kind] or "headphones"
        local level = devices.battery(ctx, output)
        volumeProps.help = output.name
        if level then
            local percent = ctx.format.percent(level / 100)
            volumeProps.help = output.name .. " " .. percent
            items[#items + 1] = captioned(ctx, size, glyph, symbol, caption(percent), power.tint(level), volumeProps)
        else
            items[#items + 1] = slot(size, look.barGlyph(ctx, { name = symbol, size = glyph, color = look.controlTint }),
                volumeProps)
        end
    else
        items[#items + 1] = slot(size, look.barGlyph(ctx, { name = volume.symbol, size = glyph,
            color = if volume.muted then "secondaryForeground" else look.controlTint,
            pulse = look.bounce(if volume.muted then "muted" else "on") }), volumeProps)
    end
end

-- Now playing: the artwork, with the play state on its corner.
local function addMedia(ctx, items, size: number)
    local playing = media.state(ctx)
    if not playing then
        return
    end
    -- Single fields, so playback-position updates do not redraw the pill.
    local artwork = ctx.select("media", "artwork")
    -- Artwork a little smaller than the column, so it weighs about as much
    -- as an app icon; it recedes while paused.
    local cover = size - 4
    local opacity = if playing.playing then 1 else 0.6
    local art = if artwork
        then ui.image{ image = artwork, w = cover, h = cover, radius = 10,
            opacity = opacity, animate = 0.2 }
        else ui.stack{ w = cover, h = cover, radius = 10, fill = "foreground/0.06",
            opacity = opacity, animate = 0.2,
            ui.icon{ app = ctx.select("media", "bundle"), w = cover * 0.7, h = cover * 0.7, placeholder = "music.note" } }
    items[#items + 1] = ui.stack(look.presence(look.pressable(opens({ key = "media", w = size, h = size,
        radius = look.tileRadius, hover = look.controlHover,
        onRightClick = playing.toggle, help = playing.help,
        -- Play state as a small translucent disc lifted by a soft shadow so
        -- it reads over both light and dark album art.
        ui.stack{ w = cover, h = cover, art,
            ui.stack{ align = "bottomTrailing", dx = 0, dy = 0, w = 14, h = 14, radius = 7,
                fill = "background/0.85", shadow = "#00000040", shadowRadius = 2,
                pulse = look.bounce(if playing.playing then "play" else "pause"),
                ui.symbol{ name = if playing.playing then "play.fill" else "pause.fill",
                    size = 7, dx = if playing.playing then 0.5 else 0, color = "foreground" } } } }, "media"))))
end

function render(ctx)
    if not ctx.select("bar", "style", "vertical") then
        return ui.box{ w = 0, h = 0 }
    end
    local size = look.pillWidth(ctx) -- same inner width as the other panels
    local glyph = look.controlGlyph * look.scale(ctx)
    local items = { gap = 4, center = true }

    -- Window mode / prefix / paused: a tile at the top of the pill.
    local chip = look.modeChip({ keyboardMode = ctx.select("bar", "style", "keyboardMode") }, size)
    if chip then
        items[#items + 1] = chip
    end

    addAlerts(ctx, items, size, glyph)
    addStatus(ctx, items, size, glyph)
    local statusCount = #items

    local showPercent = setting(ctx, "batteryPercent", true)
    local function caption(text: string): string?
        return if showPercent then text else nil
    end
    local output = util.defaultOutput(ctx)
    local volume = audio.state(ctx)
    addBatteries(ctx, items, size, glyph, caption, output, volume.muted)
    addVolume(ctx, items, size, glyph, caption, output, volume)
    addMedia(ctx, items, size)

    if statusCount > 0 and #items > statusCount then
        table.insert(items, statusCount + 1,
            ui.box{ key = "controls-divider", w = size - 10, h = look.hairlineFor(ctx), fill = look.separator,
                decorative = true })
    end

    if #items == 0 then
        return ui.box{ w = 0, h = 0 }
    end
    return look.pill(items, ctx)
end

-- Right-clicking the keyboard layout keycap opens a native macOS Input Source
-- menu with solid keycap badges and a leading checkmark on the active layout.
local function layoutMenu(ctx)
    local layout = ctx.data.inputSource
    if not layout or #layout.sources == 0 then
        return nil
    end
    local light = ctx.data.appearance == "light"
    local keyFill = if light then "foreground" else "#FFFFFFFF"
    local keyInk = if light then "background" else "#000000E6"
    local width = 216
    local rows = { w = width + 16, pad = 8, gap = 2, radius = 20 }
    for _, entry in layout.sources do
        local current = entry.id == layout.id
        rows[#rows + 1] = ui.row(look.pressable({ w = width, gap = 8, pad = 6, radius = 12,
            hover = look.hover, onClick = "input-source select " .. entry.id,
            look.glyph{ name = "checkmark", w = 12, h = 12, color = "foreground",
                opacity = if current then 1 else 0 },
            ui.stack{ w = 24, h = 17, radius = 4.5, fill = keyFill,
                ui.text{ text = entry.short, size = 10, weight = "bold", color = keyInk, maxWidth = 22 } },
            look.text{ text = entry.name, size = 13, grow = 1, maxWidth = width - 64 } }, 0.97))
    end
    return look.panel(ctx, rows)
end

-- The panel the last tile clicked asked for, next to that tile.
function popout(ctx)
    local panel = ctx.state.panel
    if panel == "batteries" then
        return batteriesPanel.panel(ctx)
    elseif panel == "volume" then
        return look.panel(ctx, { w = look.width + 28, audio.content(ctx, nil, audio.model(ctx)) })
    elseif panel == "media" then
        return look.mediaPanel(ctx, media.model(ctx))
    end
    return layoutMenu(ctx)
end

-- Commands for keyboard shortcuts and scripts, run with
-- "omniwmctl shell trigger controls <name>":
--   join      opens the call link of the meeting running now or starting
--             within 30 minutes (the closest start), as Join does
--   mic-mute  mutes or unmutes the default input, as the mic tile does
-- The hook runs once per display, so each acts once (util.once).
function trigger(ctx, event)
    if event.source == "host" then
        return
    end
    if event.name == "join" then
        if not util.once("join", 3) then
            return
        end
        local meeting = meetings.current(ctx)
        if meeting then
            omniwm.open(meeting.url)
        else
            omniwm.log("mullion: no meeting with a call link to join")
        end
    elseif event.name == "mic-mute" then
        if util.once("mic-mute", 2) then
            omniwm.run("microphone mute")
        end
    end
end
