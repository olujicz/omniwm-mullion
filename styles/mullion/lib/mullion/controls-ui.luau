-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- macOS 27 Golden Gate popover controls and surfaces:
-- * Liquid Glass linear slider (slim accent track + horizontal lozenge thumb
--   that morphs into a Liquid Glass lens while dragged);
-- * Liquid Glass capsule toggle switch (for interactive On/Off controls such
--   as Dark Mode and Night Shift in Control Center);
-- * Native macOS 27 Now Playing popover (artwork with app badge, Liquid Glass
--   scrubber, centered transport controls, synced lyrics);
-- * Control Center visual upgrades (2-up circular connectivity tiles,
--   interactive toggles, Golden Gate brightness sliders).

local glass = require("./glass")

local SLIDER_MOTION = table.freeze({ duration = 0.12, curve = "fastEffects" })
local CONTROLS = {}

-- macOS 27 Golden Gate Liquid Glass linear slider: slim accent-filled track
-- with a horizontal lozenge thumb that expands and morphs into a translucent
-- Liquid Glass lens while actively dragged (HIG › Materials & Sliders › macOS).
-- Enlarges only the invisible hit target (touch-on-mac.md).
function CONTROLS.slider(ctx, opts)
    local width: number = opts.w
    local trackH: number = opts.trackH or 5
    local thumbW: number = opts.thumbW or 22
    local thumbH: number = opts.thumbH or 15
    local hitH: number = opts.h or math.max(26, thumbH + 10)
    local level = math.clamp(opts.value or 0, 0, 1)
    local dragging = opts.dragging == true
    local muted = opts.muted == true
    local light = ctx and ctx.data.appearance == "light"
    local hairline = glass.hairline(ctx and ctx.data.bar and ctx.data.bar.style)
    local activeW = if dragging then thumbW + 6 else thumbW
    local activeH = if dragging then thumbH + 5 else thumbH
    local travel = math.max(0, width - thumbW)
    local restX = math.round(travel * level)
    local thumbX = if dragging then math.clamp(restX - 3, 0, math.max(0, width - activeW)) else restX
    local fillW = math.max(trackH, math.round(restX + thumbW / 2))
    local animate = if dragging then nil else SLIDER_MOTION
    local thumbProps = {
        align = "leading",
        dx = thumbX,
        w = activeW,
        h = activeH,
        radius = activeH / 2,
        material = if dragging then "glass" else nil,
        fill = if dragging then (if light then "#FFFFFF32" else "#FFFFFF20")
            elseif muted then "foreground/0.65"
            else "#FFFFFFFF",
        border = if dragging then "#FFFFFF55" elseif light then "foreground/0.14" else nil,
        borderWidth = if dragging or light then hairline else nil,
        shadow = if dragging then "#00000028" else "#00000038",
        shadowRadius = if dragging then 4 else 3,
        shadowOffset = if dragging then nil else { x = 0, y = 1 },
        animate = animate,
    }
    return ui.stack{ w = width, h = hitH,
        ui.box{ w = width, h = trackH, radius = trackH / 2, fill = "foreground/0.18" },
        ui.box{ align = "leading", w = fillW, h = trackH, radius = trackH / 2,
            fill = if muted then "mutedForeground" else (opts.color or "accent"), animate = animate },
        ui.box(thumbProps),
        ui.slider{ key = opts.key, value = level, w = width, h = hitH, opacity = 0.001,
            help = opts.help, onChange = opts.onChange } }
end

-- macOS 27 Golden Gate capsule toggle switch (40×20 pt, wide horizontal white
-- lozenge thumb matching native Control Center / Bluetooth popovers). Used only
-- on controls that actually toggle when clicked.
function CONTROLS.toggle(ctx, on: boolean, opts)
    local w: number = (opts and opts.w) or 40
    local h: number = (opts and opts.h) or 20
    local thumbW: number = math.round(w * 0.55)
    local thumbH: number = h - 4
    local pad: number = 2
    local dx = if on then (w - thumbW - pad) else pad
    local light = ctx and ctx.data.appearance == "light"
    local hairline = glass.hairline(ctx and ctx.data.bar and ctx.data.bar.style)
    local trackColor = if on then ((opts and opts.color) or "accent") else "foreground/0.16"
    return ui.stack{ w = w, h = h, radius = h / 2, fill = trackColor, animate = glass.GENTLE,
        ui.box{ align = "leading", dx = dx, w = thumbW, h = thumbH, radius = thumbH / 2,
            fill = "#FFFFFFFF",
            border = if light and not on then "foreground/0.12" else nil,
            borderWidth = if light and not on then hairline else nil,
            shadow = "#00000030", shadowRadius = 2.5, shadowOffset = { x = 0, y = 1 },
            animate = glass.SPRING } }
end

local function formatClock(seconds: number): string
    local total = math.max(0, math.floor(seconds))
    local hours, minutes, rest = total // 3600, total % 3600 // 60, total % 60
    if hours > 0 then
        return string.format("%d:%02d:%02d", hours, minutes, rest)
    end
    return string.format("%02d:%02d", minutes, rest)
end

-- Thumbless-at-rest macOS 27 Now Playing scrub bar: slim accent-filled track
-- matching native Music/Now Playing; reveals a Liquid Glass handle while dragged.
local function scrubBar(ctx, opts)
    local width: number = opts.w
    local trackH: number = opts.trackH or 4.5
    local hitH: number = opts.h or 16
    local level = math.clamp(opts.value or 0, 0, 1)
    local dragging = opts.dragging == true
    local light = ctx and ctx.data.appearance == "light"
    local hairline = glass.hairline(ctx and ctx.data.bar and ctx.data.bar.style)
    local barH = if dragging then trackH + 1.5 else trackH
    local fillW = math.max(barH, math.round(width * level))
    local animate = if dragging then nil else SLIDER_MOTION
    local stack = { w = width, h = hitH,
        ui.box{ w = width, h = barH, radius = barH / 2, fill = "foreground/0.18", animate = animate },
        ui.box{ align = "leading", w = fillW, h = barH, radius = barH / 2,
            fill = opts.color or "accent", animate = animate } }
    if dragging then
        local knobW, knobH = 16, 11
        local knobX = math.clamp(math.round(width * level - knobW / 2), 0, math.max(0, width - knobW))
        stack[#stack + 1] = ui.box{ align = "leading", dx = knobX, w = knobW, h = knobH, radius = knobH / 2,
            material = "glass", fill = if light then "#FFFFFF40" else "#FFFFFF28",
            border = "#FFFFFF60", borderWidth = hairline, shadow = "#00000028", shadowRadius = 3 }
    end
    stack[#stack + 1] = ui.slider{ key = opts.key, value = level, w = width, h = hitH, opacity = 0.001,
        help = opts.help, onChange = opts.onChange }
    return ui.stack(stack)
end

-- Native macOS 27 Now Playing popover: single smoky Liquid Glass card with
-- large square album artwork on the left, title/subtitle + waveform indicator,
-- bare centered transport glyphs, and thumbless accent scrub bar with elapsed
-- and remaining (-MM:SS) timestamps on the right. Synced lyrics sit cleanly
-- below a hairline divider on the same glass surface.
function CONTROLS.mediaPanel(L, ctx, m, width: number)
    local hairline = glass.hairline(ctx.data.bar and ctx.data.bar.style)
    if not m then
        return L.panel(ctx, { w = width + 28, gap = 10,
            L.text{ text = omniwm.l10n("Media"), size = 13, weight = "semibold" },
            ui.box{ w = width, h = hairline, fill = "foreground/0.12" },
            L.text{ text = omniwm.l10n("Nothing is playing"), size = 13, color = "secondaryForeground" } })
    end

    local contentW = math.max(width, 304)
    local artSize = 104
    local gap = 14
    local rightW = contentW - artSize - gap

    local art = if m.artwork
        then ui.image{ image = m.artwork, w = artSize, h = artSize, radius = 12,
            shadow = "#00000040", shadowRadius = 7, shadowOffset = { x = 0, y = 2 } }
        else ui.stack{ w = artSize, h = artSize, radius = 12, fill = "foreground/0.08",
            ui.icon{ app = m.bundle, w = 48, h = 48, placeholder = "music.note" } }
    local coverInner = if m.artwork and m.bundle and m.bundle ~= ""
        then ui.stack{ w = artSize, h = artSize, art,
            ui.stack{ align = "bottomTrailing", dx = 0, dy = 0, w = 20, h = 20, radius = 6,
                fill = "background/0.85", shadow = "#00000040", shadowRadius = 2,
                ui.icon{ app = m.bundle, w = 15, h = 15, placeholder = "music.note" } } }
        else art
    local cover = ui.stack(glass.pressable({ w = artSize, h = artSize, radius = 12,
        onClick = m.open, help = omniwm.l10n("Open"), coverInner }, 0.96))

    local subtitle = if m.artist and m.artist ~= "" and m.album and m.album ~= "" then (m.artist .. " — " .. m.album)
        elseif m.artist and m.artist ~= "" then m.artist
        else (m.album or "")

    local topRow = ui.row{ w = rightW, gap = 6,
        ui.column{ gap = 1, grow = 1, center = false,
            L.text{ text = m.title, size = 14, weight = "semibold", maxWidth = rightW - 28 },
            L.text{ text = subtitle, size = 12, color = "secondaryForeground", maxWidth = rightW - 28 } },
        L.button("waveform", m.open, {
            w = 22, h = 22, radius = 11, size = 13,
            color = if m.playing then "foreground/0.65" else "secondaryForeground/0.55",
            help = omniwm.l10n("Open"),
        }) }

    local transport = { w = rightW, gap = 4, center = true }
    if m.shuffle ~= nil then
        transport[#transport + 1] = L.button("shuffle", m.shuffleCommand, {
            active = m.shuffle, w = 24, h = 24, size = 11,
            color = if m.shuffle then "accent" else "secondaryForeground/0.75",
            help = omniwm.l10n("Shuffle"),
        })
    end
    transport[#transport + 1] = ui.box{ grow = 1 }
    transport[#transport + 1] = L.button("backward.fill", m.previous, {
        w = 30, h = 30, size = 16, color = "foreground/0.88", help = omniwm.l10n("Previous"),
    })
    transport[#transport + 1] = L.button(m.playSymbol, m.toggle, {
        w = 36, h = 34, radius = 17, size = 20, color = "foreground",
        pulse = glass.bounce(if m.playing then "play" else "pause"),
        help = if m.playing then omniwm.l10n("Pause") else omniwm.l10n("Play"),
    })
    transport[#transport + 1] = L.button("forward.fill", m.next, {
        w = 30, h = 30, size = 16, color = "foreground/0.88", help = omniwm.l10n("Next"),
    })
    transport[#transport + 1] = ui.box{ grow = 1 }
    if m.repeatMode ~= nil then
        transport[#transport + 1] = L.button(m.repeatSymbol, m.repeatCommand, {
            active = m.repeating, w = 24, h = 24, size = 11,
            color = if m.repeating then "accent" else "secondaryForeground/0.75",
            help = omniwm.l10n("Repeat"),
        })
    end

    local rightCol = { w = rightW, h = artSize, gap = 0, center = false,
        topRow,
        ui.box{ grow = 1 },
        ui.row(transport),
        ui.box{ grow = 1 } }

    if m.duration and m.duration > 0 then
        local drag = ctx.state.mediaDrag
        local fraction = if type(drag) == "number" then drag else (m.fraction or 0)
        local duration = m.duration
        local position = if type(drag) == "number" then (drag * duration) else (m.position or fraction * duration)
        local elapsedText = formatClock(position)
        local remainingText = "-" .. formatClock(math.max(0, duration - position))
        local function onSeek(owner, event)
            local next = event.value and math.clamp(event.value, 0, 1)
            if event.phase == "ended" or event.phase == "cancelled" then
                owner.state.mediaDrag = nil
                if event.phase == "ended" and next then
                    omniwm.run(string.format("media seek %.1f", next * duration))
                end
            elseif next then
                owner.state.mediaDrag = next
            end
        end
        rightCol[#rightCol + 1] = ui.column{ w = rightW, gap = 2, center = false,
            scrubBar(ctx, { key = "media-scrub", w = rightW, h = 14, trackH = 4.5,
                value = fraction, dragging = drag ~= nil, onChange = onSeek }),
            ui.row{ w = rightW,
                L.text{ text = elapsedText, size = 11, color = "secondaryForeground" },
                ui.box{ grow = 1 },
                L.text{ text = remainingText, size = 11, color = "secondaryForeground" } } }
    end

    local panelRows = { w = contentW + 28, gap = 10, radius = 22,
        ui.row{ w = contentW, gap = gap, cover, ui.column(rightCol) } }

    local lyric = m.lyrics
    if lyric then
        panelRows[#panelRows + 1] = ui.box{ w = contentW, h = hairline, fill = "foreground/0.12" }
        local rows = { w = contentW, gap = 3, center = false,
            L.text{ text = omniwm.l10n("Lyrics"), size = 12, weight = "semibold", color = "secondaryForeground" } }
        if lyric.visible then
            for _, line in lyric.visible do
                rows[#rows + 1] = ui.row(glass.pressable({ w = contentW, pad = 5, radius = 10, hover = glass.HOVER,
                    fill = if line.current then "foreground/0.06" else nil,
                    onClick = line.seek,
                    L.text{ text = line.text, size = 12, maxWidth = contentW - 10, lines = 2,
                        weight = if line.current then "semibold" else "regular",
                        color = if line.current then "foreground" else "secondaryForeground/0.75" } }, 0.98))
            end
        else
            rows[#rows + 1] = L.text{ text = lyric.message, size = 12, color = "secondaryForeground" }
        end
        panelRows[#panelRows + 1] = ui.column(rows)
    end
    return L.panel(ctx, panelRows)
end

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
                row[3] = CONTROLS.toggle(ctx, isOn, { color = badgeColor })
                return
            end
        end
    end

    for index, child in ipairs(node) do
        if type(child) == "table" then
            if type(child.key) == "string" and string.sub(child.key, 1, 19) == "display-brightness-"
                and type(child.w) == "number" then
                node[index] = CONTROLS.slider(ctx, {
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

local BT_RUNE = "M7 7.5 L17 16.5 L12 21 L12 3 L17 7.5 L7 16.5"
local SEPARATOR = "foreground/0.12"
local WIFI_SPREAD = math.rad(45)
local WIFI_BANDS = { { 0, 2.8 }, { 5.2, 7.8 }, { 10, 12.6 }, { 14.8, 17.4 } }

local function wifiSector(inner: number, outer: number): string
    local x, y = math.sin(WIFI_SPREAD), math.cos(WIFI_SPREAD)
    return string.format("M%.2f %.2f A%.2f %.2f 0 0 1 %.2f %.2f L%.2f %.2f A%.2f %.2f 0 0 0 %.2f %.2f Z",
        12 - outer * x, 20.5 - outer * y, outer, outer, 12 + outer * x, 20.5 - outer * y,
        12 + inner * x, 20.5 - inner * y, inner, inner, 12 - inner * x, 20.5 - inner * y)
end

local function wifiFan(level: number, size: number, color: string, dim: string)
    local stack = { w = size, h = size }
    for index, band in WIFI_BANDS do
        stack[#stack + 1] = ui.path{ w = size, h = size, viewBox = { 0, 0, 24, 24 },
            d = wifiSector(band[1], band[2]), fill = if index - 1 <= level then color else dim }
    end
    return ui.stack(stack)
end

local function batteryPill(level: number, low: boolean)
    local fillW = math.max(2, math.round(20 * math.clamp(level, 0, 100) / 100))
    return ui.row{ gap = 1.5,
        ui.stack{ w = 20, h = 10, radius = 3, fill = "foreground/0.14",
            ui.box{ align = "leading", w = fillW, h = 10, radius = 3,
                fill = if low then "error" else "foreground/0.55" } },
        ui.box{ w = 1.5, h = 4, radius = 0.75, fill = "foreground/0.35" } }
end

local function footerRow(L, text: string, command: string, width: number, wrap: boolean?, symbol: string?)
    local row = { w = width, gap = 8, pad = 6, radius = 10, hover = glass.HOVER, onClick = command }
    if symbol then
        row[#row + 1] = L.glyph{ name = symbol, w = 15, h = 15, color = "secondaryForeground" }
    end
    row[#row + 1] = L.text{ text = text, size = 13, color = "foreground",
        maxWidth = width - (if symbol then 35 else 12), lines = if wrap then 2 else 1 }
    return ui.row(glass.pressable(row, 0.98))
end

-- Native macOS 27 Bluetooth popover: single smoky Liquid Glass sheet with
-- hairline dividers, 28×28 blue/neutral circular device badges, clean
-- single-line device names, pill battery indicator, and Settings footer.
function CONTROLS.bluetoothPanel(L, ctx, m, width: number)
    local hairline = glass.hairline(ctx.data.bar and ctx.data.bar.style)
    local function divider()
        return ui.box{ w = width, h = hairline, fill = SEPARATOR }
    end
    if not m then
        return L.panel(ctx, { w = width + 28,
            L.text{ text = omniwm.l10n("Bluetooth"), size = 13, weight = "semibold" },
            divider(),
            L.text{ text = omniwm.l10n("Unavailable"), size = 13, color = "secondaryForeground" } })
    end
    local header = { w = width,
        L.text{ text = omniwm.l10n("Bluetooth"), size = 13, weight = "semibold", grow = 1 } }
    if m.status then
        header[#header + 1] = L.text{ text = m.status, size = 12, color = "secondaryForeground" }
    end
    local rows = { w = width + 28, gap = 8, ui.row(header) }
    if m.power and #m.devices > 0 then
        rows[#rows + 1] = divider()
        local list = { w = width, gap = 2, center = false }
        for _, entry in m.devices do
            local row = { w = width, gap = 10, pad = 3, radius = 10,
                ui.stack{ w = 26, h = 26, radius = 13,
                    fill = if entry.connected then "accent" else "foreground/0.12",
                    L.glyph{ name = entry.symbol, size = 13, w = 15, h = 15,
                        color = if entry.connected then "accentForeground" else "secondaryForeground" } },
                L.text{ text = entry.name, size = 13, grow = 1,
                    weight = if entry.connected then "medium" else "regular",
                    color = "foreground",
                    maxWidth = width - (if entry.battery then 102 else 42) } }
            if entry.battery then
                row[#row + 1] = L.text{ text = entry.batteryText, size = 12, color = "secondaryForeground" }
                row[#row + 1] = batteryPill(entry.battery, entry.lowBattery == true)
            end
            list[#list + 1] = ui.row(row)
        end
        rows[#rows + 1] = ui.column(list)
    end
    if #m.actions > 0 then
        rows[#rows + 1] = divider()
        local footer = { w = width, gap = 2, center = false }
        for _, action in m.actions do
            footer[#footer + 1] = footerRow(L, action.text, action.command, width, action.wrap,
                if action.prompt then action.symbol else nil)
        end
        rows[#rows + 1] = ui.column(footer)
    end
    return L.panel(ctx, rows)
end

-- Native macOS 27 Wi-Fi popover: single smoky Liquid Glass sheet with hairline
-- dividers, 28×28 solid blue circle + white Wi-Fi signal fan, compact network
-- details, and Settings footer.
function CONTROLS.wifiPanel(L, ctx, m, width: number)
    local hairline = glass.hairline(ctx.data.bar and ctx.data.bar.style)
    local function divider()
        return ui.box{ w = width, h = hairline, fill = SEPARATOR }
    end
    if not m then
        return L.panel(ctx, { w = width + 28,
            L.text{ text = omniwm.l10n("Wi-Fi"), size = 13, weight = "semibold" },
            divider(),
            L.text{ text = omniwm.l10n("Unavailable"), size = 13, color = "secondaryForeground" } })
    end
    local rows = { w = width + 28, gap = 8 }
    if m.wired then
        rows[#rows + 1] = ui.row{ w = width, gap = 10, pad = 3,
            ui.stack{ w = 26, h = 26, radius = 13, fill = "accent",
                L.glyph{ name = "network", size = 13, w = 15, h = 15, color = "accentForeground" } },
            ui.column{ gap = 1, grow = 1, center = false,
                L.text{ text = omniwm.l10n("Ethernet"), size = 13, weight = "medium", maxWidth = width - 42 },
                L.text{ text = omniwm.l10n("Connected"), size = 11, color = "secondaryForeground" } } }
        if m.available then
            rows[#rows + 1] = divider()
        end
    end
    if m.available then
        rows[#rows + 1] = ui.row{ w = width,
            L.text{ text = omniwm.l10n("Wi-Fi"), size = 13, weight = "semibold", grow = 1 },
            L.text{ text = m.status, size = 12, color = "secondaryForeground" } }
        if m.power then
            rows[#rows + 1] = divider()
            if m.connected then
                local summaryParts = {}
                for _, entry in m.details do
                    summaryParts[#summaryParts + 1] = entry.value
                end
                local textCol = { gap = 2, grow = 1, center = false,
                    L.text{ text = m.name, size = 13, weight = "medium", maxWidth = width - 42 } }
                if #summaryParts > 0 then
                    textCol[#textCol + 1] = L.text{ text = table.concat(summaryParts, " · "),
                        size = 11, color = "secondaryForeground", maxWidth = width - 42, lines = 2 }
                end
                rows[#rows + 1] = ui.row{ w = width, gap = 10, pad = 3,
                    ui.stack{ w = 26, h = 26, radius = 13, fill = "accent",
                        wifiFan(m.level, 15, "accentForeground", "accentForeground/0.32") },
                    ui.column(textCol) }
            else
                rows[#rows + 1] = L.text{ text = omniwm.l10n("Not Connected"), size = 13, color = "secondaryForeground" }
            end
        end
    end
    if #m.actions > 0 then
        rows[#rows + 1] = divider()
        local footer = { w = width, gap = 2, center = false }
        for _, action in m.actions do
            footer[#footer + 1] = footerRow(L, action.text, action.command, width, action.wrap,
                if action.prompt then action.symbol else nil)
        end
        rows[#rows + 1] = ui.column(footer)
    end
    return L.panel(ctx, rows)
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
        local drag = ctx.state.ccBrightnessDrag
        local level = if type(drag) == "number" then drag else math.clamp(disp.value / 100, 0, 1)
        local command = disp.command
        local inner = outerW - 24
        items[#items + 1] = ui.column(floatingModule(ctx, {
            w = outerW, radius = 24, pad = 12, gap = 4, center = false,
            L.text{ text = omniwm.l10n("Display"), size = 13, weight = "semibold", maxWidth = inner },
            ui.row{ w = inner, gap = 8,
                L.glyph{ name = "sun.min", w = 15, h = 15, color = "secondaryForeground" },
                CONTROLS.slider(ctx, {
                    key = "cc-display-brightness-" .. disp.id, w = inner - 48, h = 24,
                    trackH = 4.5, thumbW = 22, thumbH = 15, value = level,
                    color = "accent", dragging = drag ~= nil,
                    onChange = function(owner, event)
                        local next = event.value and math.clamp(event.value, 0, 1)
                        if event.phase == "ended" or event.phase == "cancelled" then
                            owner.state.ccBrightnessDrag = nil
                            if event.phase == "ended" and next then
                                omniwm.run(string.format("%s set %d", command, math.round(next * 100)))
                            end
                        elseif next then
                            owner.state.ccBrightnessDrag = next
                        end
                    end,
                }),
                L.glyph{ name = "sun.max", w = 17, h = 17, color = "secondaryForeground" } },
        }))
    end

    -- Sound floating slider pill
    local vol = ctx.data.volume
    if vol ~= nil then
        local muted = ctx.data.muted == true
        local drag = ctx.state.volumeDrag
        local level = if type(drag) == "number" then drag else math.clamp(vol / 100, 0, 1)
        local inner = outerW - 24
        items[#items + 1] = ui.column(floatingModule(ctx, {
            w = outerW, radius = 24, pad = 12, gap = 4, center = false,
            L.text{ text = omniwm.l10n("Sound"), size = 13, weight = "semibold", maxWidth = inner },
            ui.row{ w = inner, gap = 8,
                L.button(if muted then "speaker.slash.fill" else "speaker.fill", "volume mute", {
                    w = 18, h = 20, radius = 9, size = 12,
                    fill = if muted then "error/0.18" else nil,
                    color = if muted then "error" else "secondaryForeground",
                    help = if muted then omniwm.l10n("Unmute") else omniwm.l10n("Mute"),
                }),
                CONTROLS.slider(ctx, {
                    key = "cc-sound-volume", w = inner - 54, h = 24,
                    trackH = 4.5, thumbW = 22, thumbH = 15, value = level,
                    muted = muted, dragging = drag ~= nil,
                    onChange = function(owner, event)
                        local next = event.value and math.clamp(event.value, 0, 1)
                        if event.phase == "ended" or event.phase == "cancelled" then
                            owner.state.volumeDrag = nil
                            if event.phase == "ended" and next then
                                omniwm.run(string.format("volume set %d", math.round(next * 100)))
                            end
                        elseif next then
                            owner.state.volumeDrag = next
                            omniwm.run(string.format("volume set %d", math.round(next * 100)))
                        end
                    end,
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
function CONTROLS.controlCenterPanel(L, ctx, props, panelOpen: number, panelClose: number)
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

return table.freeze(CONTROLS)
