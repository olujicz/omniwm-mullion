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
-- Settings (widgets/controls/settings.luau): mainLayout, batteryPercent.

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

local setting, slot, captioned = util.setting, util.slot, util.captioned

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
        local factor = size / 32
        local pillH = math.round(17 * factor)
        local fontSize = math.max(8.5, math.round(9.5 * factor * 2) / 2)
        items[#items + 1] = slot(size,
            ui.stack{ w = size - 6, h = pillH, radius = pillH / 2,
                fill = if away then "warning/0.20" else "foreground/0.12",
                border = if away then "warning/0.50" else nil,
                borderWidth = if away then hairline else nil,
                ui.text{ text = layout.short, size = fontSize, weight = "semibold", style = "rounded",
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
        and not muted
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
        if device ~= shownDevice and device.level <= power.LOW and device.name ~= headphonesShown then
            local level = ctx.format.percent(device.level / 100)
            items[#items + 1] = captioned(ctx, size, glyph, look.batterySymbol(device.level, device.charging), caption(level),
                power.tint(device.level, device.charging),
                opens({ key = "battery-low-" .. device.name, help = device.name .. " " .. level }, "batteries"))
        end
    end
end

-- Volume: scroll changes it, middle click mutes or unmutes, click opens the
-- sound panel. Keeps one stable container kind under key = "volume" so muting
-- Bluetooth headphones never tears down the tile, and uses the layered vector
-- speaker for non-Bluetooth outputs so waves ripple smoothly across levels.
local function addVolume(ctx, items, size: number, glyph: number, caption, output, volume)
    local volumeProps = devices.volumeControls({ key = "volume", help = omniwm.l10n("Volume") }, true)
    local volumeGlyph = glyph * 1.1
    local isBluetooth = output ~= nil and output.transport == "bluetooth"
    if isBluetooth then
        local symbol = devices.HEADPHONES[output.kind] or "headphones"
        local level = devices.battery(ctx, output)
        local percent = if level then ctx.format.percent(level / 100) else nil
        local shownCaption = if percent and not volume.muted then caption(percent) else nil
        volumeProps.help = if percent then (output.name .. " " .. percent) else output.name
        local icon = if volume.muted
            then look.speakerIcon(0, true, volumeGlyph, look.controlTint, "secondaryForeground")
            else look.barGlyph(ctx, { key = "bt-volume-glyph", name = symbol,
                size = if shownCaption then glyph else volumeGlyph,
                color = if level then power.tint(level) else look.controlTint,
                pulse = look.mutePulse(false, "bt-volume") })
        local col = look.presence(look.pressable(volumeProps))
        col.w = size
        col.gap = 1
        col.center = true
        col.radius = size / 2
        col.hover = col.hover or look.hover
        if shownCaption then
            col[1] = ui.box{ key = "bt-pad-top", w = 1, h = 2, decorative = true }
            col[2] = icon
            col[3] = ui.text(look.presence({ key = "bt-caption", text = shownCaption,
                size = look.captionSize(size), weight = "semibold",
                color = if level then power.tint(level) else "secondaryForeground",
                maxWidth = size - 2 }))
            col[4] = ui.box{ key = "bt-pad-bottom", w = 1, h = 2, decorative = true }
        else
            col.h = look.tileHeight(size)
            col.radius = math.min(size, col.h) / 2
            col[1] = icon
        end
        items[#items + 1] = ui.column(col)
    else
        items[#items + 1] = slot(size,
            look.speakerIcon(volume.volume, volume.muted, volumeGlyph, look.controlTint, "secondaryForeground"),
            volumeProps)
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

    util.insertDivider(ctx, items, topCount, size, "controls-divider")

    if #items == 0 then
        return ui.box{ w = 0, h = 0 }
    end
    util.loneOrb(items, size)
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
    elseif panel == "layout" then
        return layoutMenu(ctx)
    end
    return nil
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
