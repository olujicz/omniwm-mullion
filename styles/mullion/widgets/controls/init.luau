-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Unified System & Connectivity capsule at the bottom of the vertical bar
-- (see look.pill): Wi-Fi and Bluetooth (while hidden from the macOS menu bar),
-- keyboard layout, batteries, and volume. Transient live states (Now Playing,
-- meeting countdown, CPU/thermal/disk/memory alerts, Keep Awake, Secure Input,
-- window mode) live in the center-lane Live Activity capsule (widgets/live)
-- so this hardware rail keeps a calm, stable height.
-- Each tile opens its popover directly beside itself; the wifi, bluetooth,
-- batteries, volume and media widgets remain in the bar as empty anchors for
-- "shell toggle" keyboard shortcuts.
-- Settings (widgets/controls/settings.luau): mainLayout, batteryPercent,
-- volumeWithAirPods.

local look = require("../lib/look")
local audio = require("../lib/audio")
local bluetooth = require("../lib/bluetooth")
local wifi = require("../lib/wifi")
local battery = require("../lib/battery")
local devices = require("../lib/mullion/devices")
local menubar = require("../lib/mullion/menubar")
local power = require("../lib/mullion/power")
local util = require("../lib/mullion/util")
local batteriesPanel = require("../lib/mullion/batteries-panel")
local meetings = require("../lib/mullion/meetings")

local setting = util.setting

-- A tile that opens `panel` (see popout below) next to itself: the click
-- names the panel first, then OmniWM opens this widget's popout anchored at
-- the tile.
local function opens(props, panel: string)
    props.onClick = function(next) next.state.panel = panel end
    props.popout = true
    return props
end

-- The keyboard layout you normally type in; any other shows an amber pill.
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

local function slot(size: number, child, props)
    return look.tile(size, child, look.presence(props or {}))
end

local function captioned(ctx, size: number, glyph: number, symbol: string, text: string?, color: string?, props)
    return look.captionedTile(ctx, size, glyph, symbol, text, color, look.presence(props))
end

-- Connectivity (Wi-Fi, Bluetooth when hidden from the macOS menu bar) and
-- keyboard layout: top sub-section of the unified System capsule.
local function addConnectivityAndInput(ctx, items, size: number)
    if menubar.shows(ctx, "wifi") then
        local state = wifi.state(ctx)
        if state then
            items[#items + 1] = slot(size, look.wifiIcon(ctx, state),
                opens({ key = "wifi", help = state.help }, "wifi"))
        end
    end

    if menubar.shows(ctx, "bluetooth") then
        local state = bluetooth.state(ctx)
        if state then
            items[#items + 1] = slot(size, look.bluetoothIcon(ctx, state),
                opens({ key = "bluetooth", help = state.help }, "bluetooth"))
        end
    end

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
        -- neutral pill on main layout, warm amber pill when away). Left-click
        -- cycles to the next layout; right-click opens the Input Source menu.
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
              onPress = function(next, event)
                  if event.button == "right" and event.phase == "down" then
                      next.state.panel = "layout"
                  end
              end,
              help = omniwm.l10n("%@ (click for %@)", layout.name, nextSource.name) })
    end
end

-- Batteries: the Mac's own, or the lowest connected device on a Mac without
-- one; low keyboards and mice add an alert tile.
local function addBatteries(ctx, items, size: number, glyph: number, caption, output, muted: boolean)
    local mac = battery.state(ctx)
    local others = power.devices(ctx)
    local shownDevice = nil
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
            items[#items + 1] = captioned(ctx, size, glyph, look.batterySymbol(device.level, device.charging), caption(level),
                power.tint(device.level, device.charging),
                opens({ key = "battery-low-" .. device.name, help = device.name .. " " .. level }, "batteries"))
        end
    end
end

-- Volume: scroll changes it, middle click mutes or unmutes, click opens the
-- sound panel.
local function addVolume(ctx, items, size: number, glyph: number, caption, output, volume)
    local volumeProps = devices.volumeControls({ key = "volume", help = omniwm.l10n("Volume") }, true)
    if devices.isAirPods(output) then
        if setting(ctx, "volumeWithAirPods", true) then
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

function render(ctx)
    if not ctx.select("bar", "style", "vertical") then
        return ui.box{ w = 0, h = 0 }
    end
    local size = look.pillWidth(ctx)
    local glyph = look.controlGlyph * look.scale(ctx)
    local items = { gap = 2, center = true }

    addConnectivityAndInput(ctx, items, size)
    local topCount = #items

    local showPercent = setting(ctx, "batteryPercent", true)
    local function caption(text: string): string?
        return if showPercent then text else nil
    end
    local output = util.defaultOutput(ctx)
    local volume = audio.state(ctx)
    addBatteries(ctx, items, size, glyph, caption, output, volume.muted)
    addVolume(ctx, items, size, glyph, caption, output, volume)

    if topCount > 0 and #items > topCount then
        table.insert(items, topCount + 1,
            ui.stack{ key = "controls-divider", w = size, h = 5, decorative = true,
                ui.box{ w = math.max(12, size - 12), h = look.hairlineFor(ctx), fill = look.separator,
                    decorative = true } })
    end

    if #items == 0 then
        return ui.box{ w = 0, h = 0 }
    end
    return look.pill(items, ctx)
end

-- Right-clicking the keyboard layout pill opens a native macOS Input Source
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

-- The panel the last tile clicked asked for, anchored directly next to it.
function popout(ctx)
    local panel = ctx.state.panel
    if panel == "wifi" then
        return wifi.popout(ctx)
    elseif panel == "bluetooth" then
        return bluetooth.popout(ctx)
    elseif panel == "batteries" then
        return batteriesPanel.panel(ctx)
    elseif panel == "volume" then
        return look.panel(ctx, { w = look.width + 28, audio.content(ctx, nil, audio.model(ctx)) })
    end
    return layoutMenu(ctx)
end

-- Commands for keyboard shortcuts and scripts, run with
-- "omniwmctl shell trigger controls <name>":
--   join      opens the call link of the meeting running now or starting
--             within 30 minutes (the closest start), as Join does
--   mic-mute  mutes or unmutes the default input, as the mic tile does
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
