-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Native macOS 27 Golden Gate Control Center: the Overview's floating glass
-- modules, and toggles and sliders in the other tabs.

local glass = require("./glass")
local controls = require("./controls-ui")
local drag = require("./slider-drag")

local BT_RUNE = "M7 7.5 L17 16.5 L12 21 L12 3 L17 7.5 L7 16.5"

-- Upgrades Control Center's sub-tab content tree in place with macOS 27 Golden
-- Gate interactive toggle switches (Night Shift) and brightness sliders.
local function upgradeControlCenterNode(ctx, node, depth: number)
    if type(node) ~= "table" or depth <= 0 then
        return
    end
    local onLabel, offLabel = omniwm.l10n("On"), omniwm.l10n("Off")
    local darkLabel, nightLabel = omniwm.l10n("Dark Mode"), omniwm.l10n("Night Shift")
    local dragging = ctx.state and ctx.state.brightnessDrag ~= nil

    -- Interactive Dark Mode / Night Shift cards: replace plain "On"/"Off" text
    -- with a real macOS 27 Liquid Glass toggle switch + circular icon badge.
    if node.onClick == "appearance toggle" or node.onClick == "night-shift on" or node.onClick == "night-shift off" then
        local row = node[1]
        if type(row) == "table" and type(row[1]) == "table" and type(row[2]) == "table" and type(row[3]) == "table" then
            local label = row[2].text
            local stateText = row[3].text
            if (label == darkLabel or label == nightLabel) and (stateText == onLabel or stateText == offLabel) then
                local isOn = stateText == onLabel
                local glyph = row[1]
                local badgeColor = if label == nightLabel then "warning" else "accent"
                glyph.w, glyph.h = 14, 14
                glyph.color = if isOn then "accentForeground" else "secondaryForeground"
                row[1] = ui.stack{ w = 26, h = 26, radius = 13,
                    fill = if isOn then badgeColor else "foreground/0.12", glyph }
                row[3] = controls.toggle(ctx, isOn, { color = badgeColor })
                return
            end
        end
    end

    for index, child in ipairs(node) do
        if type(child) == "table" then
            if type(child.key) == "string" and string.sub(child.key, 1, 19) == "display-brightness-"
                and type(child.w) == "number" then
                node[index] = controls.slider(ctx, {
                    key = child.key, w = child.w, h = 24, trackH = 5, thumbW = 22, thumbH = 15,
                    value = child.value, color = "accent", dragging = dragging,
                    help = child.help, onChange = child.onChange,
                })
            else
                upgradeControlCenterNode(ctx, child, depth - 1)
            end
        end
    end
end

local function activeBadgeColors(ctx, active: boolean, activeTint: string?)
    local tint = activeTint or "accent"
    if not active then
        return "foreground/0.12", "secondaryForeground"
    end
    if ctx.data.appearance == "light" then
        return tint, "accentForeground"
    end
    -- Dark Mode native macOS 27 Control Center: crisp white circular badge with
    -- accent-tinted glyph inside.
    return "#FFFFFFFF", tint
end

local function floatingModule(ctx, props)
    props.material = "glass"
    props.fill = props.fill or glass.popoverTint(ctx)
    if props.onClick or props.onRightClick then
        props.hover = props.hover or glass.HOVER
        glass.pressable(props, 0.97)
    end
    return props
end

local function capsuleTile(L, ctx, opts)
    local w: number = opts.w
    local h: number = opts.h or 56
    local textW = math.max(40, w - 66)
    local badgeFill, iconColor = activeBadgeColors(ctx, opts.active, opts.tint)
    local icon = if opts.rune
        then ui.path{ w = 18, h = 18, viewBox = { 0, 0, 24, 24 }, d = BT_RUNE,
            border = iconColor, borderWidth = 1.8 }
        else L.glyph{ name = opts.symbol, w = 17, h = 17, color = iconColor }
    return ui.row(floatingModule(ctx, {
        w = w, h = h, radius = h / 2, pad = 10, gap = 9,
        onClick = opts.onClick, help = opts.help,
        ui.stack{ w = 36, h = 36, radius = 18, fill = badgeFill, icon },
        ui.column{ gap = 1, grow = 1, center = false,
            L.text{ text = opts.title, size = 13, weight = "semibold", maxWidth = textW },
            L.text{ text = opts.subtitle, size = 11, color = "secondaryForeground", maxWidth = textW } },
    }))
end

local function circleToggle(L, ctx, opts)
    local size: number = opts.size or 56
    local light = ctx.data.appearance == "light"
    local on = opts.active == true
    local iconColor = if not on then (if opts.disabled then "secondaryForeground" else "foreground")
        elseif light then "accentForeground"
        else (opts.onIconColor or "#000000E6")
    local props = {
        w = size, h = size, radius = size / 2,
        onClick = opts.onClick, help = opts.help,
        L.glyph{ name = opts.symbol, w = opts.iconSize or 21, h = opts.iconSize or 21,
            color = iconColor, pulse = opts.pulse },
    }
    if on then
        props.fill = if light then (opts.lightFill or "accent") else "#FFFFFFFF"
        props.shadow = "#00000032"
        props.shadowRadius = 5
        props.shadowOffset = { x = 0, y = 1 }
        if opts.onClick then
            if light then
                props.hoverOpacity = 0.90
                props.pressOpacity = 0.80
            else
                props.hover = "#FFFFFFEA"
                props.pressFill = "#FFFFFFD0"
            end
            glass.pressable(props, 0.94)
        end
    else
        floatingModule(ctx, props)
    end
    return ui.stack(props)
end

local function mediaSquircle(L, ctx, w: number, h: number)
    local m = ctx.data.media
    local hasMedia = m ~= nil and m.title ~= ""
    local inner = w - 24
    local artSize = 38
    local cover
    if hasMedia and m.artwork then
        cover = ui.image{ image = m.artwork, w = artSize, h = artSize, radius = 9,
            shadow = "#00000036", shadowRadius = 4, shadowOffset = { x = 0, y = 1 } }
    elseif hasMedia then
        cover = ui.stack{ w = artSize, h = artSize, radius = 9, fill = "foreground/0.10",
            ui.icon{ app = m.bundle, w = 22, h = 22, placeholder = "music.note" } }
    else
        cover = ui.stack{ w = artSize, h = artSize, radius = 9, fill = "foreground/0.10",
            L.glyph{ name = "music.note", w = 18, h = 18, color = "secondaryForeground" } }
    end
    local artRow = if hasMedia
        then ui.row{ w = inner,
            ui.stack(glass.pressable({ w = artSize, h = artSize, radius = 9,
                onClick = "media open", help = omniwm.l10n("Open"), cover }, 0.94)),
            ui.box{ grow = 1 } }
        else ui.row{ w = inner, cover, ui.box{ grow = 1 } }

    local title = if hasMedia then m.title else omniwm.l10n("Media")
    local subtitle = if not hasMedia then omniwm.l10n("Nothing is playing")
        elseif m.artist and m.artist ~= "" and m.album and m.album ~= "" then (m.artist .. " — " .. m.album)
        elseif m.artist and m.artist ~= "" then m.artist
        else (m.album or "")

    local playSymbol = if hasMedia and m.playing then "pause.fill" else "play.fill"
    local transportColor = if hasMedia then "foreground" else "secondaryForeground/0.55"
    local function transportBtn(symbol: string, cmd: string?, size: number, pulse)
        local btn = { w = 28, h = 28, radius = 14,
            hover = if cmd then glass.HOVER else nil, onClick = cmd,
            L.glyph{ name = symbol, w = size, h = size, color = transportColor, pulse = pulse } }
        if cmd then
            glass.pressable(btn, 0.90)
        end
        return ui.stack(btn)
    end
    local transport = ui.row{ w = inner, gap = 6,
        ui.box{ grow = 1 },
        transportBtn("backward.fill", if hasMedia then "media previous" else nil, 14, nil),
        transportBtn(playSymbol, if hasMedia then "media toggle" else nil, 17,
            if hasMedia then glass.bounce(if m.playing then "cc-play" else "cc-pause") else nil),
        transportBtn("forward.fill", if hasMedia then "media next" else nil, 14, nil),
        ui.box{ grow = 1 } }

    return ui.column(floatingModule(ctx, {
        w = w, h = h, radius = 26, pad = 12, gap = 6, center = false,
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

local function overviewModules(L, ctx, outerW: number)
    local gap = 10
    local halfW = (outerW - gap) / 2
    local pillH = 56
    local leftH = pillH * 2 + gap

    -- Wi-Fi / Ethernet state
    local wifiData = ctx.data.wifi
    local conn = ctx.data.connection
    local wired = conn ~= nil and conn.kind == "ethernet"
    local wifiActive = wired or (wifiData ~= nil and wifiData.power and wifiData.connected)
    local wifiTitle = if wired then omniwm.l10n("Ethernet") else omniwm.l10n("Wi-Fi")
    local wifiSub = if wired then omniwm.l10n("Connected")
        elseif not wifiData then omniwm.l10n("Unavailable")
        elseif not wifiData.power then omniwm.l10n("Off")
        elseif wifiData.ssid and wifiData.ssid ~= "" then wifiData.ssid
        elseif wifiData.connected then omniwm.l10n("Connected")
        else omniwm.l10n("Not Connected")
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
    local btSub = if not bt then omniwm.l10n("Unavailable")
        elseif not btGranted then omniwm.l10n("Allow Access")
        elseif not bt.power then omniwm.l10n("Off")
        elseif btConnected > 0 then (tostring(btConnected) .. " · " .. omniwm.l10n("Connected"))
        else omniwm.l10n("On")

    local heroRow = ui.row{ w = outerW, gap = gap,
        ui.column{ w = halfW, gap = gap, center = false,
            capsuleTile(L, ctx, {
                w = halfW, h = pillH, active = wifiActive, symbol = wifiSymbol,
                title = wifiTitle, subtitle = wifiSub, onClick = "wifi settings",
            }),
            capsuleTile(L, ctx, {
                w = halfW, h = pillH, active = btActive, rune = true,
                title = omniwm.l10n("Bluetooth"), subtitle = btSub,
                onClick = if bt and not btGranted then "bluetooth authorize" else "bluetooth settings",
            }) },
        mediaSquircle(L, ctx, halfW, leftH) }

    -- Quick toggles row: Dark Mode circle + Night Shift circle + Battery/Appearance pill
    local isDark = ctx.data.appearance == "dark"
    local night = ctx.data.nightShift
    local nightAvail = night ~= nil and night.available
    local nightOn = nightAvail and night.enabled
    local trailingW = outerW - pillH * 2 - gap * 2
    local trailingPill
    if ctx.data.battery ~= nil then
        local level = ctx.data.battery
        local charging = ctx.data.charging == true
        local sym = if charging then "battery.100percent.bolt"
            elseif level > 75 then "battery.100percent"
            elseif level > 50 then "battery.75percent"
            elseif level > 25 then "battery.50percent"
            else "battery.25percent"
        trailingPill = capsuleTile(L, ctx, {
            w = trailingW, h = pillH, active = true,
            tint = if level <= 20 and not charging then "warning" else "success",
            symbol = sym, title = omniwm.l10n("Battery"),
            subtitle = ctx.format.percent(level / 100), onClick = "battery settings",
        })
    else
        trailingPill = capsuleTile(L, ctx, {
            w = trailingW, h = pillH, active = isDark, symbol = "paintpalette.fill",
            title = omniwm.l10n("Appearance"),
            subtitle = if isDark then omniwm.l10n("Dark") else omniwm.l10n("Light"),
            onClick = "appearance settings",
        })
    end

    local togglesRow = ui.row{ w = outerW, gap = gap,
        circleToggle(L, ctx, {
            size = pillH, active = isDark, symbol = "circle.lefthalf.filled",
            onIconColor = "#000000E6", onClick = "appearance toggle", help = omniwm.l10n("Dark Mode"),
            pulse = glass.bounce(if isDark then "cc-dark" else "cc-light"),
        }),
        circleToggle(L, ctx, {
            size = pillH, active = nightOn, disabled = not nightAvail, symbol = "sun.horizon.fill",
            onIconColor = "warning", lightFill = "warning",
            onClick = if not nightAvail then nil elseif nightOn then "night-shift off" else "night-shift on",
            help = omniwm.l10n("Night Shift"),
            pulse = if nightAvail then glass.bounce(if nightOn then "cc-night-on" else "cc-night-off") else nil,
        }),
        trailingPill }

    local items = { heroRow, togglesRow }

    -- Display brightness floating slider pill (when display brightness is controllable)
    local disp = primaryDisplay(ctx)
    if disp then
        local level = drag.level(ctx.state, "ccBrightnessDrag", math.clamp(disp.value / 100, 0, 1))
        local inner = outerW - 24
        items[#items + 1] = ui.column(floatingModule(ctx, {
            w = outerW, radius = 24, pad = 12, gap = 4, center = false,
            L.text{ text = omniwm.l10n("Display"), size = 13, weight = "semibold", maxWidth = inner },
            ui.row{ w = inner, gap = 8,
                L.glyph{ name = "sun.min", w = 15, h = 15, color = "secondaryForeground" },
                controls.slider(ctx, {
                    key = "cc-display-brightness-" .. disp.id, w = inner - 48, h = 24,
                    trackH = 4.5, thumbW = 22, thumbH = 15, value = level,
                    color = "accent", dragging = drag.active(ctx.state, "ccBrightnessDrag"),
                    onChange = drag.handler("ccBrightnessDrag", drag.setPercent(disp.command)),
                }),
                L.glyph{ name = "sun.max", w = 17, h = 17, color = "secondaryForeground" } },
        }))
    end

    -- Sound floating slider pill
    local vol = ctx.data.volume
    if vol ~= nil then
        local muted = ctx.data.muted == true
        local level = drag.level(ctx.state, "volumeDrag", math.clamp(vol / 100, 0, 1))
        local inner = outerW - 24
        items[#items + 1] = ui.column(floatingModule(ctx, {
            w = outerW, radius = 24, pad = 12, gap = 4, center = false,
            L.text{ text = omniwm.l10n("Sound"), size = 13, weight = "semibold", maxWidth = inner },
            ui.row{ w = inner, gap = 8,
                L.muteButton(muted, "volume mute", { w = 18, h = 20, radius = 9 }),
                controls.slider(ctx, {
                    key = "cc-sound-volume", w = inner - 54, h = 24,
                    trackH = 4.5, thumbW = 22, thumbH = 15, value = level,
                    muted = muted, dragging = drag.active(ctx.state, "volumeDrag"),
                    onChange = drag.handler("volumeDrag", drag.setPercent("volume"), true),
                }),
                L.glyph{ name = "speaker.wave.3.fill", size = 14, w = 20, h = 18, color = "secondaryForeground" } },
        }))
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
local function controlCenterPanel(L, ctx, props, panelOpen: number, panelClose: number)
    local outerW: number = props.w or 308
    local tabs = props[2]
    if type(tabs) == "table" and #tabs >= 2 then
        local gap = 2
        local pad = 3
        local tabWidth = (outerW - pad * 2 - gap * (#tabs - 1)) / #tabs
        tabs.w = outerW
        tabs.pad = pad
        tabs.gap = gap
        tabs.radius = 17
        tabs.material = "glass"
        tabs.fill = glass.popoverTint(ctx)
        for _, tab in ipairs(tabs) do
            if type(tab) == "table" then
                local active = tab.fill ~= nil
                tab.w = tabWidth
                tab.h = 28
                tab.radius = 14
                tab.fill = if active then "foreground/0.16" else nil
                tab.hover = if active then nil else glass.HOVER
                tab.pressFill = if active then nil else glass.PRESS_FILL
                local glyph = tab[1]
                if type(glyph) == "table" then
                    glyph.color = if active then "foreground" else "secondaryForeground"
                end
            end
        end
    end

    local tabId = ctx.state.tab or (ctx.data.settings or {}).tab or "overview"
    local shell = {
        w = outerW, gap = 10, center = false,
        open = panelOpen, close = panelClose, enter = glass.panelEnter(ctx),
        tabs,
    }
    if tabId == "overview" then
        for _, mod in overviewModules(L, ctx, outerW) do
            shell[#shell + 1] = mod
        end
        return ui.column(shell)
    end

    upgradeControlCenterNode(ctx, props[3], 6)
    shell[#shell + 1] = L.panel(ctx, { w = outerW, props[1], props[3] })
    return ui.column(shell)
end

return controlCenterPanel
