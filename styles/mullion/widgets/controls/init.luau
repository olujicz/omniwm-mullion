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
local glass = require("../lib/mullion/glass")
local gauges = require("../lib/mullion/gauges")
local audio = require("../lib/audio")
local bluetooth = require("../lib/bluetooth")
local wifi = require("../lib/wifi")
local battery = require("../lib/battery")
local devices = require("../lib/mullion/devices")
local menubar = require("../lib/mullion/menubar")
local power = require("../lib/mullion/power")
local scrollHud = require("../lib/mullion/scroll-hud")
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
    local vertical = look.isVertical(ctx)
    if menubar.shows(ctx, "wifi") then
        local state = wifi.state(ctx)
        if state then
            items[#items + 1] = slot(size, look.wifiIcon(ctx, state),
                opens({ key = "wifi", help = state.help }, "wifi"), ctx)
        end
    end

    if menubar.shows(ctx, "bluetooth") then
        local state = bluetooth.state(ctx)
        if state then
            items[#items + 1] = slot(size, look.bluetoothIcon(ctx, state),
                opens({ key = "bluetooth", help = state.help }, "bluetooth"), ctx)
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
        -- Calm macOS keycap outline on the main layout (HIG › Toolbars ›
        -- Actions: avoid heavy filled bezels at rest inside a glass capsule),
        -- switching to a filled amber pill only when on a secondary layout.
        -- Left-click cycles to the next layout; right-click opens the Input
        -- Source menu.
        local away = main ~= nil and layout.id ~= main.id
        local hairline = look.hairlineFor(ctx)
        local chip = look.layoutChip
        local factor = size / chip.base
        local pillH = if vertical then math.round(chip.h * factor) else math.clamp(size - 6, 16, 20)
        local pillW = if vertical
            then math.min(size - 6, math.round(pillH * 1.48))
            else math.max(26, math.round(pillH * 1.45))
        local fontSize = if vertical
            then math.max(8.5, math.round(chip.text * factor * 2) / 2)
            else math.max(9.5, math.round(pillH * 0.56))
        local radius = if away then pillH / 2 else math.min(5, math.round(pillH * 0.28))
        items[#items + 1] = slot(size,
            ui.stack{ w = pillW, h = pillH, radius = radius,
                fill = if away then "warning/0.20" else nil,
                border = if away then "warning/0.50" else "foreground/0.36",
                borderWidth = if away then hairline else 1.1,
                animate = glass.GENTLE,
                ui.text{ text = layout.short, size = fontSize, weight = "semibold", style = "rounded",
                    color = if away then "warning" else glass.IDLE_SYMBOL, maxWidth = pillW - 2 } },
            { key = "layout", w = if vertical then nil else pillW + 4,
              onClick = "input-source select " .. nextSource.id, onRightClick = ui.popout,
              onPress = function(next, event)
                  if event.button == "right" and event.phase == "down" then
                      next.state.panel = "layout"
                  end
              end,
              help = string.format("%s (click for %s)", layout.name, nextSource.name) }, ctx)
    end
end

-- watchOS circular battery complication for the vertical bar: a 360° closed
-- ring for plain Mac battery, or a 276° open-bottom ring when a charging bolt,
-- plug, or peripheral device symbol sits in the bottom opening. Keeps resting
-- charge monochrome on Liquid Glass and tints only for charging or low levels.
local function batteryGaugeTile(ctx, size: number, opts: {
    key: string,
    level: number,
    charging: boolean?,
    plugged: boolean?,
    symbol: string,
    showPercent: boolean,
    badge: string?,
    help: string,
})
    local ringSize = if opts.showPercent then gauges.ringSize(size) else gauges.compactRingSize(size)
    local tint = power.tint(opts.level, opts.charging)
    local ringColor = tint or look.controlTint
    local props = opens({ key = opts.key, h = size, help = opts.help }, "batteries")
    local ring
    if opts.showPercent then
        local label = gauges.valueLabel(tostring(math.round(opts.level)), ringSize, tint or look.controlTint)
        if opts.badge then
            local badgeColor = if opts.charging then "success"
                elseif opts.plugged and not opts.charging then "secondaryForeground"
                else ringColor
            ring = gauges.open(ctx, {
                key = opts.key,
                size = ringSize,
                fraction = opts.level / 100,
                color = ringColor,
                center = label,
                badge = gauges.badgeSymbol(opts.badge, ringSize, badgeColor),
            })
        else
            ring = gauges.closed(ctx, {
                key = opts.key,
                size = ringSize,
                fraction = opts.level / 100,
                color = ringColor,
                center = label,
            })
        end
    else
        local glyphName = if opts.charging then "bolt.fill" else opts.symbol
        ring = gauges.closed(ctx, {
            key = opts.key,
            size = ringSize,
            fraction = opts.level / 100,
            color = ringColor,
            center = look.barGlyph(ctx, {
                name = glyphName,
                size = math.max(10, math.round(ringSize * 0.44)),
                color = ringColor,
            }),
        })
    end
    return slot(size, ring, props, ctx)
end

-- Batteries: the Mac's own, or the lowest connected device on a Mac without
-- one; low keyboards and mice add an alert tile.
local function addBatteries(ctx, items, size: number, glyph: number, showPercent: boolean, caption, output, muted: boolean)
    local vertical = look.isVertical(ctx)
    local mac = battery.state(ctx)
    local others = power.devices(ctx)
    local shownDevice = nil
    local headphonesShown = output and output.transport == "bluetooth"
        and not muted
        and devices.battery(ctx, output) ~= nil and output.name or nil
    if mac then
        if vertical then
            local badge = if mac.charging then "bolt.fill"
                elseif mac.plugged then "powerplug.fill"
                else nil
            items[#items + 1] = batteryGaugeTile(ctx, size, {
                key = "battery",
                level = mac.level,
                charging = mac.charging,
                plugged = mac.plugged,
                symbol = "laptopcomputer",
                showPercent = showPercent,
                badge = badge,
                help = mac.percent,
            })
        else
            items[#items + 1] = captioned(ctx, size, glyph, mac.symbol, caption(mac.percent),
                power.tint(mac.level, mac.charging),
                opens({ key = "battery", help = mac.percent }, "batteries"))
        end
    elseif others[1] then
        shownDevice = others[1]
        local level = ctx.format.percent(shownDevice.level / 100)
        if vertical then
            items[#items + 1] = batteryGaugeTile(ctx, size, {
                key = "battery",
                level = shownDevice.level,
                charging = shownDevice.charging,
                symbol = shownDevice.symbol,
                showPercent = showPercent,
                badge = if shownDevice.charging then "bolt.fill" else shownDevice.symbol,
                help = shownDevice.name .. " " .. level,
            })
        else
            items[#items + 1] = captioned(ctx, size, glyph, look.batterySymbol(shownDevice.level, shownDevice.charging), caption(level),
                power.tint(shownDevice.level, shownDevice.charging),
                opens({ key = "battery", help = shownDevice.name .. " " .. level }, "batteries"))
        end
    end
    -- Tiles are keyed by the device's id when it has one, else by its name,
    -- with a count for a second device of the same name, so two devices
    -- named alike get a tile each.
    local named = {}
    for _, device in others do
        if device ~= shownDevice and device.level <= power.LOW and device.name ~= headphonesShown then
            local id = device.id
            if type(id) ~= "string" then
                named[device.name] = (named[device.name] or 0) + 1
                id = if named[device.name] > 1 then device.name .. "#" .. named[device.name] else device.name
            end
            local level = ctx.format.percent(device.level / 100)
            if vertical then
                items[#items + 1] = batteryGaugeTile(ctx, size, {
                    key = "battery-low-" .. id,
                    level = device.level,
                    charging = device.charging,
                    symbol = device.symbol,
                    showPercent = showPercent,
                    badge = device.symbol,
                    help = device.name .. " " .. level,
                })
            else
                items[#items + 1] = captioned(ctx, size, glyph, look.batterySymbol(device.level, device.charging), caption(level),
                    power.tint(device.level, device.charging),
                    opens({ key = "battery-low-" .. id, help = device.name .. " " .. level }, "batteries"))
            end
        end
    end
end

-- Volume: scroll changes it (briefly showing an in-place circular level HUD
-- for ~1.2 s so continuous scroll steps read clearly without opening the
-- popover), middle click mutes or unmutes, click opens the sound panel. Keeps
-- one stable container kind under key = "volume" so muting Bluetooth
-- headphones never tears down the tile, wraps Bluetooth headphones in a closed
-- watchOS battery ring on the vertical bar, and uses the layered vector
-- speaker for non-Bluetooth outputs so waves ripple smoothly across levels.
local function addVolume(ctx, items, size: number, glyph: number, showPercent: boolean, caption, output, volume)
    local vertical = look.isVertical(ctx)
    local volumeProps = devices.volumeControls({ key = "volume", help = "Volume" }, true, "volumeHud")
    local volumeGlyph = glyph * look.volumeGlyph
    local isBluetooth = output ~= nil and output.transport == "bluetooth"
    local hudActive, hudValue = scrollHud.active(ctx.state, "volumeHud")
    if hudActive and not volume.muted then
        local live = volume.volume
        local shownLevel = if type(live) == "number" and live ~= ctx.state.volumeHudBase then live
            elseif type(hudValue) == "number" then hudValue
            else (live or 0)
        local rounded = math.round(shownLevel)
        volumeProps.help = string.format("Volume %d%%", rounded)
        local btCaptionOnHorizontal = not vertical and isBluetooth and showPercent
            and devices.battery(ctx, output) ~= nil
        if btCaptionOnHorizontal then
            -- Keep the wide horizontal captioned pill width steady while
            -- scrolling instead of collapsing to a narrow circle.
            local icon = look.speakerIcon(rounded, false, glyph, look.controlTint, "secondaryForeground")
            items[#items + 1] = captioned(ctx, size, glyph, "speaker.wave.2.fill",
                ctx.format.percent(rounded / 100), nil, volumeProps, icon)
            return
        end
        local ringSize = gauges.ringSize(size)
        local ringColor = if rounded == 0 then "secondaryForeground" else look.controlTint
        if vertical then
            volumeProps.h = size
        end
        local ring = gauges.closed(ctx, {
            key = "volume-hud",
            size = ringSize,
            fraction = rounded / 100,
            color = ringColor,
            center = gauges.valueLabel(tostring(rounded), ringSize, ringColor),
        })
        items[#items + 1] = slot(size, ring, volumeProps, ctx)
        return
    end
    if isBluetooth then
        local symbol = devices.HEADPHONES[output.kind] or "headphones"
        local level = devices.battery(ctx, output)
        local percent = if level then ctx.format.percent(level / 100) else nil
        volumeProps.help = if percent then (output.name .. " " .. percent) else output.name
        if vertical then
            volumeProps.h = size
            local icon
            if volume.muted then
                icon = look.speakerIcon(0, true, volumeGlyph, look.controlTint, "secondaryForeground")
            elseif level ~= nil and showPercent then
                local ringSize = gauges.compactRingSize(size)
                local ringColor = power.tint(level) or look.controlTint
                icon = gauges.closed(ctx, {
                    key = "bt-volume",
                    size = ringSize,
                    fraction = level / 100,
                    color = ringColor,
                    center = look.barGlyph(ctx, {
                        key = "bt-volume-glyph",
                        name = symbol,
                        size = math.max(11, math.round(ringSize * 0.46)),
                        color = ringColor,
                        pulse = look.mutePulse(false, "bt-volume"),
                    }),
                })
            else
                icon = look.barGlyph(ctx, {
                    key = "bt-volume-glyph",
                    name = symbol,
                    size = volumeGlyph,
                    color = (if level then power.tint(level) else nil) or look.controlTint,
                    pulse = look.mutePulse(false, "bt-volume"),
                })
            end
            items[#items + 1] = slot(size, icon, volumeProps, ctx)
            return
        end
        local shownCaption = if percent and not volume.muted then caption(percent) else nil
        local icon = if volume.muted
            then look.speakerIcon(0, true, volumeGlyph, look.controlTint, "secondaryForeground")
            else look.barGlyph(ctx, { key = "bt-volume-glyph", name = symbol,
                size = if shownCaption then glyph else volumeGlyph,
                color = (if level then power.tint(level) else nil) or look.controlTint,
                pulse = look.mutePulse(false, "bt-volume") })
        items[#items + 1] = captioned(ctx, size, glyph, symbol, shownCaption,
            if level then power.tint(level) else nil, volumeProps, icon)
    else
        if vertical then
            volumeProps.h = size
        end
        volumeProps.help = if volume.muted then "Muted"
            elseif volume.percent then ("Volume " .. volume.percent)
            else "Volume"
        items[#items + 1] = slot(size,
            look.speakerIcon(volume.volume, volume.muted, volumeGlyph, look.controlTint, "secondaryForeground"),
            volumeProps, ctx)
    end
end

function render(ctx)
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
    addBatteries(ctx, items, size, glyph, showPercent, caption, output, volume.muted)
    addVolume(ctx, items, size, glyph, showPercent, caption, output, volume)

    util.insertDivider(ctx, items, topCount, size, "controls-divider")

    if #items == 0 then
        return ui.box{ w = 0, h = 0 }
    end
    util.loneOrb(items, size)
    return look.pill(items, ctx)
end

-- Right-clicking the keyboard layout pill opens a native macOS 27 Input Source
-- menu (glass.MENU: 24 pt rows, 8 pt corners, solid accent hover) with solid
-- keycap badges and a leading checkmark on the active layout.
local function layoutMenu(ctx)
    local layout = ctx.data.inputSource
    if not layout or #layout.sources == 0 then
        return nil
    end
    local light = glass.isLight(ctx)
    local keyFill = if light then "foreground" else "#FFFFFFFF"
    local keyInk = if light then "background" else "#000000E6"
    local width = 216
    local rows = { w = width, gap = 0 }
    for _, entry in layout.sources do
        local current = entry.id == layout.id
        local hovered = ctx.state.menuHover == entry.id
        local badgeFill = if hovered then "#FFFFFFFF" else keyFill
        local badgeInk = if hovered and light then "accent" elseif hovered then "#000000E6" else keyInk
        local row = { key = entry.id, w = width, gap = 0, pad = 0,
            onClick = "input-source select " .. entry.id,
            ui.box{ w = 6, h = 1 },
            ui.row{ gap = 8, grow = 1,
                look.glyph{ name = "checkmark", size = 11, weight = "semibold", w = 12, h = 12,
                    color = "foreground", opacity = if current then 1 else 0 },
                ui.stack{ w = 28, h = 16, radius = 4, fill = badgeFill,
                    ui.text{ text = entry.short, size = 9.5, weight = "bold", color = badgeInk, maxWidth = 26 } },
                look.text{ text = entry.name, size = 13, weight = "medium", grow = 1, maxWidth = width - 72 } },
            ui.box{ w = 6, h = 1 } }
        rows[#rows + 1] = ui.row(glass.menuRow(ctx, row, entry.id))
    end
    return look.panel(ctx, { pad = glass.MENU.pad, gap = 0, radius = glass.MENU.radius, ui.column(rows) })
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
        return look.panel(ctx, { w = look.panelOuter(look.width), audio.content(ctx, nil, audio.model(ctx)) })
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
