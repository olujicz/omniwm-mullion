-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Native macOS 27 Golden Gate Control Center: the Overview's floating glass
-- modules, and toggles and sliders in the other tabs.

local glass = require("./glass")
local controls = require("./controls-ui")
local drag = require("./slider-drag")
local hold = require("./media-hold")
local media = require("./media-panel")
local networkPanels = require("./network-panels")
local power = require("./power")

local controlCenter = {}
local TAB_SLIDE = table.freeze({ response = 0.26, bounce = 0.12 })
local BT_KINDS = table.freeze({
    headphones = "headphones",
    keyboard = "keyboard",
    mouse = "magicmouse",
    gamepad = "gamecontroller",
    phone = "iphone",
    computer = "laptopcomputer",
})

local function rssiBars(rssi: number?): number
    if not rssi then
        return 0
    elseif rssi >= -60 then
        return 3
    elseif rssi >= -70 then
        return 2
    end
    return if rssi >= -80 then 1 else 0
end

local function rssiQuality(rssi: number): string
    if rssi >= -60 then
        return "Excellent"
    elseif rssi >= -70 then
        return "Good"
    end
    return if rssi >= -80 then "Fair" else "Weak"
end

-- Lightweight Wi-Fi model for Control Center's inline detail view (avoids a
-- circular require back through default/lib/wifi -> lib/look).
local function inlineWifiModel(ctx)
    local data = ctx.data.wifi
    local connection = ctx.data.connection
    local wired = connection ~= nil and connection.kind == "ethernet"
    if not data and not wired then
        return nil
    end
    local m: { [string]: any } = {
        wired = wired,
        available = data ~= nil,
        power = data ~= nil and data.power == true,
        connected = data ~= nil and data.connected == true,
        level = if data and data.connected then rssiBars(data.rssi) else -1,
        details = {},
        actions = {},
    }
    if data then
        m.status = if data.power then "On" else "Off"
        m.name = data.ssid or "Network name hidden"
        if data.power and data.connected then
            if data.rssi then
                m.details[#m.details + 1] = { value = string.format("%d dBm · %s", data.rssi, rssiQuality(data.rssi)) }
            end
            if data.band then
                m.details[#m.details + 1] = {
                    value = if data.channel then string.format("%s · %d", data.band, data.channel) else data.band,
                }
            end
            if data.security then
                m.details[#m.details + 1] = { value = data.security }
            end
        end
        if data.power and data.location ~= "authorized" then
            m.actions[#m.actions + 1] = {
                symbol = "location.fill",
                text = "Allow Location Access to show the network name",
                command = "wifi authorize",
                wrap = true,
                prompt = true,
            }
        end
    end
    m.actions[#m.actions + 1] = { symbol = "gearshape", text = "Wi-Fi Settings…", command = "wifi settings", wrap = true }
    return m
end

-- Lightweight Bluetooth model for Control Center's inline detail view.
local function inlineBluetoothModel(ctx)
    local data = ctx.data.bluetooth
    if not data then
        return nil
    end
    local granted = data.access == "granted"
    local m: { [string]: any } = {
        power = data.power == true,
        granted = granted,
        status = if not granted then nil elseif data.power then "On" else "Off",
        devices = {},
        actions = {},
    }
    if data.power then
        for _, entry in data.devices or {} do
            local battery = if entry.connected then entry.battery else nil
            m.devices[#m.devices + 1] = {
                name = entry.name,
                connected = entry.connected == true,
                symbol = BT_KINDS[entry.kind] or "dot.radiowaves.left.and.right",
                battery = battery,
                batteryText = if battery then ctx.format.percent(battery / 100) else nil,
                lowBattery = battery ~= nil and battery <= power.LOW,
            }
        end
    end
    if not granted then
        m.actions[#m.actions + 1] = {
            symbol = "lock.fill",
            text = "Allow Bluetooth access to list devices",
            command = "bluetooth authorize",
            wrap = true,
            prompt = true,
        }
    end
    m.actions[#m.actions + 1] = { symbol = "gearshape", text = "Bluetooth Settings…", command = "bluetooth settings" }
    return m
end

-- Upgrades Control Center's sub-tab content tree in place with macOS 27 Golden
-- Gate interactive toggle switches (Night Shift) and brightness sliders.
-- The labels and drag state are looked up once by the caller, not at each
-- node of the tree.
-- The key OmniWM's Default Control Center (widgets/control-center/init.luau)
-- gives each display's brightness slider, followed by the display's id.
local BRIGHTNESS_PREFIX = "display-brightness-"

type Labels = { on: string, off: string, night: string, dragId: string? }

local function upgradeControlCenterNode(ctx, node, depth: number, labels: Labels)
    if type(node) ~= "table" or depth <= 0 then
        return
    end
    local onLabel, offLabel, nightLabel = labels.on, labels.off, labels.night
    local dragId = labels.dragId

    -- Interactive Night Shift card in the Displays sub-tab: replace plain
    -- "On"/"Off" text with a real macOS 27 Liquid Glass toggle switch + badge.
    if node.onClick == "night-shift on" or node.onClick == "night-shift off" then
        local row = node[1]
        if type(row) == "table" and type(row[1]) == "table" and type(row[2]) == "table" and type(row[3]) == "table" then
            local label = row[2].text
            local stateText = row[3].text
            if label == nightLabel and (stateText == onLabel or stateText == offLabel) then
                local isOn = stateText == onLabel
                local glyph = row[1]
                glyph.name = if isOn then "sun.horizon.fill" else "sun.horizon"
                glyph.w, glyph.h = 14, 14
                glyph.color = if isOn then "accentForeground" else "secondaryForeground"
                row[1] = glass.badge(isOn, glyph, "warning")
                row[3] = controls.toggle(ctx, isOn, { color = "warning" })
                return
            end
        end
    end

    for index, child in ipairs(node) do
        if type(child) == "table" then
            if type(child.key) == "string" and string.sub(child.key, 1, #BRIGHTNESS_PREFIX) == BRIGHTNESS_PREFIX
                and type(child.w) == "number" then
                -- Match Overview's Display pill: secondary sun glyph and
                -- tabular mono percentage so dragging never shifts the row.
                local leading = node[index - 1]
                if type(leading) == "table" and leading.name == "sun.max" and leading.color == nil then
                    leading.color = "secondaryForeground"
                end
                local trailing = node[index + 1]
                if type(trailing) == "table" and type(trailing.text) == "string" then
                    trailing.style = "mono"
                    trailing.color = "secondaryForeground"
                end
                node[index] = controls.slider(ctx, {
                    key = child.key, w = child.w, h = controls.SLIDER_H,
                    value = child.value, color = "accent", dragging = dragId ~= nil and child.key == BRIGHTNESS_PREFIX .. dragId,
                    help = child.help, onChange = child.onChange,
                })
            elseif child.key == nil and type(child.value) == "number" and type(child.w) == "number"
                and child.h == 12 and type(child.onChange) == "function" then
                -- Upgrade OmniWM's default Media tab scrub bar to Mullion's
                -- Liquid Glass scrub bar with drag-lens tracking.
                local forward = child.onChange
                node[index] = controls.scrubBar(ctx, {
                    key = "cc-media-scrub", w = child.w, h = 20, trackH = 4.5,
                    value = drag.level(ctx.state, "ccMediaDrag", child.value),
                    dragging = drag.active(ctx.state, "ccMediaDrag"),
                    onChange = drag.handler("ccMediaDrag", function(level: number)
                        forward(ctx, { phase = "ended", value = level })
                    end),
                })
            elseif type(child.value) == "number" and child.h == 4 and child.fill == "foreground/0.08"
                and child.onChange == nil then
                -- Upgrade System tab gauges to macOS 27 Small over-glass
                -- progress bars so the empty track stays crisp in Light Mode.
                child.h = 6
                child.radius = 3
                child.fill = glass.emptyTrack(ctx)
            elseif child.h == 4 and child.radius == 2 and child.fill == "foreground/0.12"
                and child.onChange == nil and type(child[1]) == "table" then
                -- Upgrade compact Weather tab range tracks so the empty track
                -- stays legible in Light Mode.
                child.fill = glass.emptyTrack(ctx)
            else
                upgradeControlCenterNode(ctx, child, depth - 1, labels)
            end
        end
    end
end

local function activeBadgeColors(ctx, active: boolean, activeTint: string?)
    local tint = activeTint or "accent"
    if not active then
        return "foreground/0.12", "secondaryForeground"
    end
    if glass.isLight(ctx) then
        return tint, "accentForeground"
    end
    -- Dark Mode native macOS 27 Control Center: crisp white circular badge with
    -- accent-tinted glyph inside.
    return "#FFFFFFFF", tint
end

local function floatingModule(ctx, props)
    props.material = "glass"
    props.fill = props.fill or glass.popoverTint(ctx)
    if props.onClick ~= nil then
        props.hover = props.hover or glass.HOVER
        glass.pressable(props, 0.97)
    end
    return props
end

-- The 36 pt round badge holding a module's icon, `fill` behind it.
local function badgeDisc(fill: string, icon)
    return ui.stack{ w = 36, h = 36, radius = 18, fill = fill, animate = glass.GENTLE, icon }
end

local function capsuleTile(L, ctx, opts)
    local w: number = opts.w
    local h: number = opts.h or 56
    local textW = math.max(40, w - 70)
    local badgeFill, iconColor = activeBadgeColors(ctx, opts.active, opts.tint)
    local icon = if opts.rune
        then ui.path{ w = 18, h = 18, viewBox = { 0, 0, 24, 24 }, d = glass.BT_RUNE,
            border = iconColor, borderWidth = 1.8 }
        else L.glyph{ name = opts.symbol, w = 17, h = 17, color = iconColor, pulse = opts.pulse }
    return ui.row(floatingModule(ctx, {
        w = w, h = h, radius = h / 2, pad = 10, gap = 9,
        onClick = opts.onClick, onRightClick = opts.onRightClick, help = opts.help,
        opacity = if opts.disabled then 0.55 else nil,
        badgeDisc(badgeFill, icon),
        ui.column{ gap = 1, grow = 1, center = false,
            L.text{ text = opts.title, size = 13, weight = "semibold", maxWidth = textW },
            L.text{ text = opts.subtitle, size = 11, color = "secondaryForeground", maxWidth = textW } },
    }))
end

-- Compact 56 pt Liquid Glass circular toggle holding a centered 36 pt badge
-- (matching capsuleTile's 10 pt ring and badge rhythm, never an opaque white disc).
local function circleToggle(L, ctx, opts)
    local size: number = opts.size or 56
    local on = opts.active == true
    local badgeFill, iconColor = activeBadgeColors(ctx, on, opts.tint)
    local props = {
        w = size, h = size, radius = size / 2,
        onClick = opts.onClick, onRightClick = opts.onRightClick, help = opts.help,
        opacity = if opts.disabled then 0.55 else nil,
        badgeDisc(badgeFill, L.glyph{ name = opts.symbol, w = opts.iconSize or 17, h = opts.iconSize or 17,
            color = iconColor, pulse = opts.pulse }),
    }
    floatingModule(ctx, props)
    return ui.stack(props)
end

local function mediaSquircle(L, ctx, w: number, h: number)
    local m = hold.media(ctx, "ccMediaHold", ctx.data.media)
    local hasMedia = m ~= nil and m.title ~= ""
    local inner = w - 20
    local artSize = 36
    local cover
    -- Concentric with the 22 pt squircle outer radius (22 - 10 pad = 12).
    if hasMedia and m.artwork then
        cover = ui.image{ image = m.artwork, w = artSize, h = artSize, radius = 12,
            shadow = "#00000036", shadowRadius = 4, shadowOffset = { x = 0, y = 1 } }
    elseif hasMedia then
        cover = ui.stack{ w = artSize, h = artSize, radius = 12, fill = "foreground/0.10",
            ui.icon{ app = m.bundle, w = 22, h = 22, placeholder = "music.note" } }
    else
        cover = ui.stack{ w = artSize, h = artSize, radius = 12, fill = "foreground/0.10",
            L.glyph{ name = "music.note", w = 18, h = 18, color = "secondaryForeground" } }
    end
    -- Reopen by bundle id like media-panel.luau so players whose main window
    -- is closed (Spotifast, Spotify) actually reappear.
    local artRow = if hasMedia
        then ui.row{ w = inner,
            ui.stack(glass.pressable({ w = artSize, h = artSize, radius = 12,
                onClick = media.openPlayer(m.bundle, "media open"),
                help = "Open", cover }, 0.94)),
            ui.box{ grow = 1 } }
        else ui.row{ w = inner, cover, ui.box{ grow = 1 } }

    local title = if hasMedia then m.title else "Media"
    local subtitle = if hasMedia then media.subtitle(m) else "Nothing is playing"

    local playSymbol = if hasMedia and m.playing then "pause.fill" else "play.fill"
    local transportColor = if hasMedia then "foreground" else "secondaryForeground/0.55"
    local function transportBtn(key: string, symbol: string, cmd: (string | (any) -> ())?, size: number, pulse, help: string, dx: number?)
        local btn = { key = key, w = 26, h = 26, radius = 13,
            hover = if cmd then glass.HOVER else nil, onClick = cmd,
            help = if cmd then help else nil,
            L.glyph{ name = symbol, size = size, weight = "medium", dx = dx, color = transportColor,
                pulse = pulse, animate = glass.GENTLE } }
        if cmd then
            glass.pressable(btn, 0.90)
        end
        return ui.stack(btn)
    end
    local toggle = if hasMedia then hold.toggle(m, "media toggle") else nil
    local transport = ui.row{ w = inner, gap = 6,
        ui.box{ grow = 1 },
        transportBtn("cc-prev", "backward.fill", if hasMedia then "media previous" else nil, 14, nil, "Previous"),
        transportBtn("cc-play", playSymbol, toggle, 16,
            if hasMedia then glass.bounce(if m.playing then "cc-play" else "cc-pause") else nil,
            if hasMedia and m.playing then "Pause" else "Play",
            if playSymbol == "play.fill" then 1 else nil),
        transportBtn("cc-next", "forward.fill", if hasMedia then "media next" else nil, 14, nil, "Next"),
        ui.box{ grow = 1 } }

    return ui.column(floatingModule(ctx, {
        w = w, h = h, radius = 22, pad = 10, gap = 2, center = false,
        artRow,
        ui.column{ w = inner, gap = 1, center = false,
            L.text{ text = title, size = 13, weight = "semibold", maxWidth = inner },
            L.text{ text = subtitle, size = 11, color = "secondaryForeground", maxWidth = inner } },
        ui.box{ grow = 1 },
        transport,
    }))
end

local function primaryDisplay(ctx)
    local b = ctx.data.brightness
    if not b then
        return nil
    end
    if b.available then
        local id = b.mainDisplayId
        return {
            id = id or "main",
            value = b.value,
            command = if id then ("brightness display " .. id) else "brightness",
        }
    end
    for _, display in b.displays or {} do
        if display.available then
            return {
                id = display.id,
                value = display.value,
                command = "brightness display " .. display.id,
            }
        end
    end
    return nil
end

local GAP, PILL_H = 10, 56

-- Wi-Fi and Bluetooth capsules stacked beside the Now Playing squircle.
local function heroRow(L, ctx, outerW: number)
    local halfW = (outerW - GAP) / 2

    -- Wi-Fi / Ethernet state
    local wifiData = ctx.data.wifi
    local conn = ctx.data.connection
    local wired = conn ~= nil and conn.kind == "ethernet"
    local wifiActive = wired or (wifiData ~= nil and wifiData.power and wifiData.connected)
    local wifiTitle = if wired then "Ethernet" else "Wi-Fi"
    local wifiSub = if wired then "Connected"
        elseif not wifiData then "Unavailable"
        elseif not wifiData.power then "Off"
        elseif wifiData.ssid and wifiData.ssid ~= "" then wifiData.ssid
        elseif wifiData.connected then "Connected"
        else "Not Connected"
    local wifiSymbol = if wired then "network"
        elseif wifiData and wifiData.power then "wifi"
        else "wifi.slash"

    -- Bluetooth state
    local bt = ctx.data.bluetooth
    local btConnected = 0
    if bt and bt.devices then
        for _, device in bt.devices do
            if device.connected then
                btConnected += 1
            end
        end
    end
    local btGranted = bt ~= nil and bt.access == "granted"
    local btActive = bt ~= nil and bt.power
    local btSub = if not bt then "Unavailable"
        elseif not btGranted then "Allow Access"
        elseif not bt.power then "Off"
        elseif btConnected > 0 then (tostring(btConnected) .. " Connected")
        else "On"

    return ui.row{ w = outerW, gap = GAP,
        ui.column{ w = halfW, gap = GAP, center = false,
            capsuleTile(L, ctx, {
                w = halfW, h = PILL_H, active = wifiActive, symbol = wifiSymbol,
                title = wifiTitle, subtitle = wifiSub,
                onClick = function(next) next.state.overviewDetail = "wifi" end,
                onRightClick = "wifi settings",
                help = "Show Wi-Fi details (right-click for Settings)",
            }),
            capsuleTile(L, ctx, {
                w = halfW, h = PILL_H, active = btActive, rune = true,
                title = "Bluetooth", subtitle = btSub,
                onClick = if bt and not btGranted then "bluetooth authorize"
                    else function(next) next.state.overviewDetail = "bluetooth" end,
                onRightClick = "bluetooth settings",
                help = if bt and not btGranted then "Allow Bluetooth Access"
                    else "Show Bluetooth details (right-click for Settings)",
            }) },
        mediaSquircle(L, ctx, halfW, PILL_H * 2 + GAP) }
end

-- Quick toggles row: on Macs with a battery, Dark Mode and Night Shift sit as
-- compact glass circles beside the Battery capsule; on desktop Macs they expand
-- into two balanced half-width capsules aligned with the columns above, avoiding
-- a redundant Appearance pill beside Dark Mode.
local function togglesRow(L, ctx, outerW: number)
    local isDark = not glass.isLight(ctx)
    local night = ctx.data.nightShift
    local nightAvail = night ~= nil and night.available
    local nightOn = nightAvail and night.enabled
    local nightCmd = if not nightAvail then nil elseif nightOn then "night-shift off" else "night-shift on"
    local darkPulse = glass.bounce(if isDark then "cc-dark" else "cc-light")
    local nightPulse = if nightAvail then glass.bounce(if nightOn then "cc-night-on" else "cc-night-off") else nil

    if ctx.data.battery ~= nil then
        local level = ctx.data.battery
        local charging = ctx.data.charging == true
        return ui.row{ w = outerW, gap = GAP,
            circleToggle(L, ctx, {
                size = PILL_H, active = isDark, symbol = "circle.lefthalf.filled",
                onClick = "appearance toggle", onRightClick = "appearance settings",
                help = "Dark Mode", pulse = darkPulse,
            }),
            circleToggle(L, ctx, {
                size = PILL_H, active = nightOn, disabled = not nightAvail, symbol = "sun.horizon.fill",
                tint = "warning", onClick = nightCmd, onRightClick = "brightness settings",
                help = if nightAvail then "Night Shift" else "Night Shift (Unavailable)", pulse = nightPulse,
            }),
            capsuleTile(L, ctx, {
                w = outerW - PILL_H * 2 - GAP * 2, h = PILL_H, active = true,
                tint = if level <= power.LOW and not charging then "warning" else "success",
                symbol = L.batterySymbol(level, charging), title = "Battery",
                subtitle = ctx.format.percent(level / 100), onClick = "battery settings",
            }) }
    end

    local halfW = (outerW - GAP) / 2
    local nightSub = if not nightAvail then "Unavailable"
        elseif nightOn then "On" else "Off"
    return ui.row{ w = outerW, gap = GAP,
        capsuleTile(L, ctx, {
            w = halfW, h = PILL_H, active = isDark, symbol = "circle.lefthalf.filled",
            title = "Dark Mode",
            subtitle = if isDark then "On" else "Off",
            onClick = "appearance toggle", onRightClick = "appearance settings",
            pulse = darkPulse,
        }),
        capsuleTile(L, ctx, {
            w = halfW, h = PILL_H, active = nightOn, disabled = not nightAvail, tint = "warning", symbol = "sun.horizon.fill",
            title = "Night Shift", subtitle = nightSub,
            onClick = nightCmd, onRightClick = "brightness settings",
            pulse = nightPulse,
        }) }
end

-- A floating pill with a title over a slider row.
local function sliderPill(L, ctx, outerW: number, title: string, row)
    return ui.column(floatingModule(ctx, {
        w = outerW, radius = 24, pad = 12, gap = 4, center = false,
        L.panelTitle(title, outerW - 24),
        row,
    }))
end

-- The main display's brightness, when it can be set. Leading and trailing
-- slots match soundPill's mute button (22 pt) and trailing value slot (28 pt)
-- so the Display and Sound slider tracks line up vertically.
local function displayPill(L, ctx, outerW: number)
    local disp = primaryDisplay(ctx)
    if not disp then
        return nil
    end
    local inner = outerW - 24
    local level = drag.level(ctx.state, "ccBrightnessDrag", math.clamp(disp.value / 100, 0, 1))
    local dragging = drag.active(ctx.state, "ccBrightnessDrag")
    return sliderPill(L, ctx, outerW, "Display", ui.row{ w = inner, gap = 8,
        ui.stack{ w = 22, h = 22, L.glyph{ name = "sun.min", size = 14, color = "secondaryForeground" } },
        controls.slider(ctx, {
            key = "cc-display-brightness-" .. disp.id, w = inner - 66, h = controls.SLIDER_H,
            color = "accent",
            value = level,
            dragging = dragging,
            onChange = drag.handler("ccBrightnessDrag", drag.setPercent(disp.command)),
        }),
        controls.trailingValue(L, ctx, { key = "cc-display", symbol = "sun.max", size = 16,
            level = level, dragging = dragging }) })
end

-- The output volume, with a mute button.
local function soundPill(L, ctx, outerW: number)
    local vol = ctx.data.volume
    if vol == nil then
        return nil
    end
    local muted = ctx.data.muted == true
    local inner = outerW - 24
    return sliderPill(L, ctx, outerW, "Sound", controls.volumeRow(L, ctx, { key = "cc-sound",
        w = inner, sliderW = inner - 66, muteH = 22, muted = muted, mute = "volume mute",
        level = math.clamp(vol / 100, 0, 1) }))
end

-- The Overview tab's floating modules, top to bottom.
local function overviewModules(L, ctx, outerW: number)
    local items = { heroRow(L, ctx, outerW), togglesRow(L, ctx, outerW) }
    local display = displayPill(L, ctx, outerW)
    if display then
        items[#items + 1] = display
    end
    local sound = soundPill(L, ctx, outerW)
    if sound then
        items[#items + 1] = sound
    end
    return items
end

-- Native macOS 27 Golden Gate Control Center:
-- * Floating glass tab switcher pill pinned cleanly at the top;
-- * Overview renders as separate floating Liquid Glass capsules, circular
--   toggles (solid white when active), Now Playing squircle, and Display /
--   Sound slider pills — matching native macOS 27 Control Center;
-- * Sub-tabs (Audio, Displays, Media, Calendar, Weather, System) open in a
--   matching 308 pt smoky Liquid Glass sheet directly beneath the switcher.
function controlCenter.panel(L, ctx, props, panelOpen: number, panelClose: number)
    local outerW: number = props.w or 308
    local tabs = props[2]
    local tabBar = tabs
    if type(tabs) == "table" and #tabs >= 2 then
        -- The macOS 27 UI Kit's over-glass segmented control (Large, 28 pt)
        -- with a single sliding glass lens gliding between segments (matching
        -- workspace-hooks.luau) and softly fading 1 pt dividers.
        local pad = 3
        local count = #tabs
        local innerW = outerW - pad * 2
        local tabWidth = (innerW - (count - 1)) / count
        local light = glass.isLight(ctx)
        local chosen = {}
        local activeIndex = 1
        local row: { [any]: any } = { w = innerW, h = 28, gap = 0, pad = 0 }
        for index, tab in ipairs(tabs) do
            if type(tab) == "table" then
                local active = tab.fill ~= nil
                chosen[index] = active
                if active then
                    activeIndex = index
                end
                tab.w = tabWidth
                tab.h = 28
                tab.radius = 14
                tab.fill = nil
                tab.shadow = nil
                tab.shadowRadius = nil
                tab.shadowOffset = nil
                tab.hover = if active then nil else glass.HOVER
                tab.pressFill = if active then nil else glass.PRESS_FILL
                tab.pressScale = if active then nil else glass.PRESS
                local prevClick = tab.onClick
                if type(prevClick) == "function" then
                    tab.onClick = function(owner, event)
                        owner.state.overviewDetail = nil
                        prevClick(owner, event)
                    end
                end
                local glyph = tab[1]
                if type(glyph) == "table" then
                    glyph.color = if active then "foreground" else glass.IDLE_SYMBOL
                end
                row[#row + 1] = tab
            end
        end
        for index = count - 1, 1, -1 do
            local divided = not chosen[index] and not chosen[index + 1]
            table.insert(row, index + 1, ui.box{
                key = "cc-tab-div-" .. tostring(index),
                w = 1,
                h = 14,
                radius = 0.5,
                fill = glass.SEPARATOR,
                opacity = if divided then 1 else 0,
                animate = glass.GENTLE,
                decorative = true,
            })
        end
        local lens = ui.box{
            key = "cc-tab-lens",
            align = "leading",
            dx = (activeIndex - 1) * (tabWidth + 1),
            w = tabWidth,
            h = 28,
            radius = 14,
            fill = if light then "#FFFFFFCC" else "foreground/0.16",
            shadow = if light then "#0000001A" else nil,
            shadowRadius = if light then 2 else nil,
            shadowOffset = if light then { x = 0, y = 0.5 } else nil,
            animate = TAB_SLIDE,
            trail = true,
            decorative = true,
        }
        tabBar = ui.stack{
            key = "cc-tab-bar",
            w = outerW,
            pad = pad,
            radius = 17,
            material = "glass",
            fill = glass.popoverTint(ctx),
            ui.stack{ w = innerW, h = 28, align = "leading", lens, ui.row(row) },
        }
    end

    local tabId = ctx.state.tab or (ctx.data.settings or {}).tab or "overview"
    local shell = {
        w = outerW, gap = 10, center = false,
        open = panelOpen, close = panelClose, enter = glass.panelEnter(ctx),
        tabBar,
    }
    if tabId == "overview" then
        local detail = ctx.state.overviewDetail
        if detail == "wifi" or detail == "bluetooth" then
            local innerW = outerW - 2 * glass.PANEL_PAD
            local back = function(owner)
                owner.state.overviewDetail = nil
            end
            local detailRows = if detail == "wifi"
                then networkPanels.wifiRows(L, ctx, inlineWifiModel(ctx), innerW, back)
                else networkPanels.bluetoothRows(L, ctx, inlineBluetoothModel(ctx), innerW, back)
            shell[#shell + 1] = L.panel(ctx, detailRows)
            return ui.column(shell)
        end
        for _, mod in overviewModules(L, ctx, outerW) do
            shell[#shell + 1] = mod
        end
        return ui.column(shell)
    end

    upgradeControlCenterNode(ctx, props[3], 6, {
        on = "On", off = "Off",
        night = "Night Shift",
        -- Only the slider being dragged shows the lens, not every display's.
        dragId = (ctx.state.brightnessDrag or {}).id,
    })
    -- audio.content ("Sound") and calendar.content (month title) already start
    -- with their own header row, so omit the duplicate tab heading above them.
    local sheet = if tabId == "audio" or tabId == "calendar" then { w = outerW, props[3] }
        else { w = outerW, props[1], props[3] }
    shell[#shell + 1] = L.panel(ctx, sheet)
    return ui.column(shell)
end

return table.freeze(controlCenter)
