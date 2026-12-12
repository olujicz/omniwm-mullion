-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- The bottom pills and tiles on the vertical bar: the shared capsule, its
-- tiles (see widgets/controls), the mode chip, the glass tile that OmniWM's
-- own bar widgets sit on, and the clock. Some need the finished skin's
-- helpers (glyph, barGlyph, px), which lib/look.luau hands over with bind()
-- once skin() has built them.

local gauges = require("./gauges")
local glass = require("./glass")
local menubar = require("./menubar")
local weatherPanel = require("./weather-panel")

local HOVER = glass.HOVER
local IDLE_SYMBOL, IDLE_HINT = glass.IDLE_SYMBOL, glass.IDLE_HINT
local TEXT_SHADOW, TEXT_LIFT = glass.TEXT_SHADOW, glass.TEXT_LIFT
local pressable, presence, capsulePresence, tileHeight = glass.pressable, glass.presence, glass.capsulePresence, glass.tileHeight
local pillWidth = glass.pillWidth

-- The finished look (lib/look.luau), set by pills.bind.
local L: any = nil

local pills = {}

function pills.bind(look)
    L = look
end

-- Window mode / prefix / paused chip, shaped like a workspace tile: a faint
-- green (amber when paused) tile with the symbol. Drawn by the live activity pill.
function pills.modeChip(style, w: number)
    local mode = style.keyboardMode
    if mode == nil or mode == "normal" then
        return nil
    end
    local tint = if mode == "paused" then "warning" else "success"
    local help = if mode == "paused" then "OmniWM shortcuts are paused."
        elseif mode == "prefix" then "Prefix: the next key runs an OmniWM command. Escape cancels."
        elseif mode == "named" then "Key mode: its keys run their commands until you press Escape."
        else "Window mode: keys run OmniWM commands until you press Escape."
    return ui.stack(presence({ key = "mode", w = w, h = w, radius = w / 2, fill = tint .. "/0.18",
        help = help,
        ui.symbol{ name = if mode == "paused" then "pause.fill" else "keyboard", size = math.round(w * 0.5),
            weight = "semibold", color = tint } }))
end

-- Shared capsule for the bar pills (controls, live, AirPods, mic, utilities):
-- the same cross-axis footprint as workspaces, on its own glass capsule.
-- Vertical bars stack tiles in a column; horizontal bars place them in a row.
-- Animating both containers lets the glass capsule spring smoothly when tiles
-- enter or leave.
function pills.pill(items, ctx)
    local vertical = glass.isVertical(ctx)
    if vertical then
        items.w = pillWidth(ctx)
    else
        items.h = pillWidth(ctx)
    end
    items.animate = items.animate or glass.SPRING
    local inner = if vertical then ui.column(items) else ui.row(items)
    local outer = glass.props({ inner }, ctx)
    outer.animate = outer.animate or glass.SPRING
    local wrapped = capsulePresence(outer, ctx)
    return if vertical then ui.column(wrapped) else ui.row(wrapped)
end

-- A tile in a bar pill (see widgets/controls): on a vertical bar, `size` wide
-- and one symbol tall; on a horizontal bar, `size` tall (square by default),
-- with the hover and press motion of a button when it is one.
function pills.tile(size: number, child, props, ctx)
    props = props or {}
    if ctx ~= nil and not glass.isVertical(ctx) then
        props.w = props.w or size
        props.h = props.h or size
    else
        props.w = size
        props.h = props.h or tileHeight(size)
    end
    props.radius = math.min(props.w, props.h) / 2
    if props.onClick or props.onRightClick or props.onScroll then
        props.hover = props.hover or HOVER
        pressable(props)
    end
    props[1] = child
    return ui.stack(props)
end

-- Symbol with a small caption (alerts, batteries, headphones). On a vertical
-- bar the caption sits under the symbol; on a horizontal bar it sits beside it
-- in a pill row. text nil: the symbol alone, larger (look.captionlessGlyph),
-- centred in a plain tile.
-- icon: an element drawn instead of the symbol (symbol is then unused). The
-- tile then stays one container kind with or without its caption, so a caption
-- coming and going (muting headphones) never rebuilds it; its parts are keyed
-- from props.key and the caption glides in and out.
function pills.captionedTile(ctx, size: number, glyph: number, symbol: string, text: string?, color: string?, props,
    icon: any?)
    if not text and not icon then
        return pills.tile(size, L.barGlyph(ctx, { name = symbol, size = glyph * L.captionlessGlyph,
            color = color or IDLE_SYMBOL }), props, ctx)
    end
    props = props or {}
    local vertical = glass.isVertical(ctx)
    if props.onClick or props.onRightClick or props.onScroll then
        props.hover = props.hover or HOVER
        pressable(props)
    end
    local key = if icon then props.key else nil
    local function part(name: string): string?
        return if key then key .. "-" .. name else nil
    end

    if not vertical then
        props.h = size
        props.center = true
        props.radius = size / 2
        local iconNode = if icon then ui.stack{ key = part("icon"), w = if text then nil else size, h = size, icon }
            else L.barGlyph(ctx, { name = symbol, size = glyph, color = color or IDLE_SYMBOL })
        if not text then
            props.w = size
            props.gap = 0
            props[1] = iconNode
            return ui.row(props)
        end
        local gap = 4
        local side = math.max(3, math.round(size * 0.24) - gap)
        props.gap = gap
        local caption = { key = part("caption"), text = text, size = math.max(11, glass.barTextSize(ctx) - 1),
            weight = "semibold", color = color or "secondaryForeground" }
        props[1] = ui.box{ key = part("pad-start"), w = side, h = 1, decorative = if key then true else nil }
        props[2] = iconNode
        props[3] = ui.text(if key then presence(caption) else caption)
        props[4] = ui.box{ key = part("pad-end"), w = side, h = 1, decorative = if key then true else nil }
        return ui.row(props)
    end

    props.w = size
    props.gap = 1
    props.center = true
    props.radius = size / 2
    if not text then
        props.h = tileHeight(size)
        props.radius = math.min(size, props.h) / 2
        props[1] = icon
        return ui.column(props)
    end
    local caption = { key = part("caption"), text = text, size = glass.captionSize(size), weight = "semibold",
        color = color or "secondaryForeground", maxWidth = size - 2 }
    props[1] = ui.box{ key = part("pad-top"), w = 1, h = 2, decorative = if key then true else nil }
    props[2] = icon or L.barGlyph(ctx, { name = symbol, size = glyph, color = color or IDLE_SYMBOL })
    props[3] = ui.text(if key then presence(caption) else caption)
    props[4] = ui.box{ key = part("pad-bottom"), w = 1, h = 2, decorative = if key then true else nil }
    return ui.column(props)
end

-- Hook for an OmniWM bar widget that repeats a menu bar item: stays an
-- invisible 1×1 popout anchor while the helper's option for `key` hides it
-- (lib/mullion/menubar) so "shell toggle" keyboard shortcuts still work;
-- otherwise renders the matched Mullion glass tile.
local function menuBarTile(ctx, key: string, child)
    if not menubar.shows(ctx, key) then
        return pills.anchor(ctx)
    end
    return pills.barButton(ctx, { hover = HOVER, child })
end

-- OmniWM's Wi-Fi bars: 3 from -60 dBm, 2 from -70, 1 from -80, else 0.
function pills.wifiBars(rssi: number): number
    return if rssi >= -60 then 3 elseif rssi >= -70 then 2 elseif rssi >= -80 then 1 else 0
end

-- The fan keeps its bars until the signal is WIFI_MARGIN dBm past an edge,
-- so a signal on the edge between two levels does not flicker between them.
local WIFI_MARGIN = 3

-- The bars to draw for Wi-Fi `state` (rssi, connected, level), kept in
-- ctx.state.wifiLevel between renders.
function pills.steadyWifiLevel(ctx, state): number
    local rssi = state.rssi
    if not state.connected or type(rssi) ~= "number" then
        ctx.state.wifiLevel = nil
        return state.level
    end
    local previous = ctx.state.wifiLevel
    local level = pills.wifiBars(rssi)
    if type(previous) == "number" and previous >= pills.wifiBars(rssi - WIFI_MARGIN)
        and previous <= pills.wifiBars(rssi + WIFI_MARGIN) then
        level = previous
    end
    -- Set during render, so it asks for no extra redraw.
    ctx.state.wifiLevel = level
    return level
end

-- A weak signal (no bar past the first) turns the fan amber, as alerts do,
-- since that is when calls start to break up.
function pills.wifiIcon(ctx, state)
    local glyph = L.controlGlyph * L.scale(ctx)
    if state.wired then
        return L.barGlyph(ctx, { name = "network", size = glyph * 1.15, color = IDLE_SYMBOL })
    elseif not state.power then
        return L.barGlyph(ctx, { name = "wifi.slash", size = glyph * 1.15, color = IDLE_HINT })
    end
    local level = pills.steadyWifiLevel(ctx, state)
    local weak = state.connected and level == 0
    return glass.wifiFan(level, glyph * 1.15, if weak then "warning" else IDLE_SYMBOL,
        if weak then "warning/0.3" else nil)
end

-- Monochrome Bluetooth rune (HIG › Liquid Glass › Color on glass: reserve
-- accent color for the active workspace). Connected keeps full foreground
-- vibrancy plus a subtle monochrome dot; on-but-idle dims slightly; off fades
-- to secondaryForeground.
function pills.bluetoothIcon(ctx, state)
    local size = L.controlGlyph * L.scale(ctx) * 1.12
    local rune = size * 0.85
    local connected = state.power and state.connected > 0
    local runeColor = if connected then IDLE_SYMBOL
        elseif state.power then "foreground/0.68"
        else IDLE_HINT
    local stack = { w = size, h = size,
        ui.path{ w = rune, h = rune, viewBox = { 0, 0, 24, 24 }, d = glass.BT_RUNE,
            border = runeColor, borderWidth = 1.65 } }
    if connected then
        local dot = math.max(3.5, size * 0.22)
        stack[#stack + 1] = ui.box{ align = "bottomTrailing", w = dot, h = dot, radius = dot / 2,
            fill = IDLE_SYMBOL, shadow = glass.BADGE_SHADOW, shadowRadius = 1.5, decorative = true }
    end
    return ui.stack(stack)
end

function pills.controlCenterBar(ctx, state)
    local glyph = L.controlGlyph * L.scale(ctx) * L.captionlessGlyph
    return menuBarTile(ctx, "controlCenter", L.barGlyph(ctx, { name = state.symbol, size = glyph, color = IDLE_SYMBOL }))
end

-- Weather tile on vertical and horizontal bars: on vertical bars, renders a
-- compact 36x36 watchOS-style open temperature arc (low -> high, tinted by
-- temperature band) with the current temperature centered and condition symbol
-- tucked into the bottom gap; falls back to symbol + temp if daily range is
-- unavailable.
function pills.weatherBar(ctx, state)
    local vertical = glass.isVertical(ctx)
    local w = pillWidth(ctx)
    local glyph = L.controlGlyph * L.scale(ctx)
    if not vertical then
        return pills.barButton(ctx, {
            hover = HOVER,
            gap = 5,
            L.barGlyph(ctx, { name = state.symbol, size = glyph, color = IDLE_SYMBOL }),
            ui.text{ text = state.temp, size = glass.barTextSize(ctx), weight = "semibold", color = "foreground/0.9" },
        })
    end
    local tempVal = ctx.select("weather", "temp")
    local lowVal = ctx.select("weather", "low")
    local highVal = ctx.select("weather", "high")
    local unitVal = ctx.select("weather", "unit")
    if type(tempVal) == "number" and type(lowVal) == "number" and type(highVal) == "number" and highVal > lowVal then
        local ringSize = gauges.ringSize(w)
        local fraction = math.clamp((tempVal - lowVal) / (highVal - lowVal), 0, 1)
        local arcColor = weatherPanel.tempColor(weatherPanel.toCelsius(tempVal, if type(unitVal) == "string" then unitVal else nil))
        return pills.barButton(ctx, {
            hover = HOVER,
            h = w,
            gauges.open(ctx, {
                key = "weather",
                size = ringSize,
                fraction = fraction,
                color = arcColor,
                center = gauges.valueLabel(state.temp, ringSize, IDLE_SYMBOL),
                badge = gauges.badgeSymbol(state.symbol, ringSize, IDLE_SYMBOL),
            }),
        })
    end
    return pills.barButton(ctx, {
        hover = HOVER,
        L.barGlyph(ctx, { name = state.symbol, size = glyph, color = IDLE_SYMBOL }),
        ui.text{ text = state.temp, size = glass.captionSize(w), weight = "semibold",
            color = IDLE_HINT, maxWidth = w - 2 },
    })
end

-- Hook for a widget the controls or live pill draws: an empty slot that only
-- anchors the widget's own panel for "shell toggle" keyboard shortcuts.
function pills.anchor(_ctx, _state)
    return ui.box{ w = 1, h = 1 }
end

-- Bar button of any OmniWM widget (clock, weather, notifications, Control
-- Center…) on vertical and horizontal bars: one tile on its own Liquid Glass
-- capsule, the same cross-axis footprint as the shared pills, so any widget
-- added in Settings > Styles & Widgets > Bar fits in. The widget sets its
-- click and tooltip on the returned capsule.
function pills.barButton(ctx, props)
    if props.symbol then
        table.insert(props, 1, L.barGlyph(ctx, { name = props.symbol, size = L.px(ctx, "symbol"),
            color = props.tint or IDLE_SYMBOL }))
    end
    local fit = props.fit == true
    local explicitSide = props.side
    props.symbol, props.tint, props.hue, props.joined, props.fit, props.side = nil, nil, nil, nil, nil, nil
    local interactive = props.onClick ~= nil or props.onPress ~= nil or props.onRightClick ~= nil or props.onScroll ~= nil
    if interactive then
        props.hover = props.hover or HOVER
    end
    local size = pillWidth(ctx)
    local vertical = glass.isVertical(ctx)
    if props.hover then
        props.hoverAnimate = props.hoverAnimate or "smooth"
    end
    -- Hoist interaction handlers to the outer capsule so every standalone
    -- button (whether handlers come from props or from OmniWM after return)
    -- shares identical capsule press physics.
    local hoisted = {
        onClick = props.onClick,
        onPress = props.onPress,
        onRightClick = props.onRightClick,
        onScroll = props.onScroll,
        popout = props.popout,
        help = props.help,
    }
    props.onClick, props.onPress, props.onRightClick, props.onScroll, props.popout, props.help =
        nil, nil, nil, nil, nil, nil

    local function attachOuter(outer)
        for k, v in hoisted do
            outer[k] = v
        end
        if interactive or props.hover then
            pressable(outer)
        end
        return outer
    end

    if not vertical then
        local h = props.h or size
        props.h = h
        props.gap = props.gap or 4
        props.pad = 0
        props.center = true
        props.radius = h / 2
        local outer
        if #props <= 1 and not fit then
            props.w = props.w or h
            outer = capsulePresence(glass.props({ ui.stack(props) }, ctx), ctx)
        else
            local side = explicitSide or math.max(4, math.round(h * 0.28) - props.gap)
            table.insert(props, 1, ui.box{ w = side, h = 1 })
            props[#props + 1] = ui.box{ w = side, h = 1 }
            outer = capsulePresence(glass.props({ ui.row(props) }, ctx), ctx)
        end
        return ui.row(attachOuter(outer))
    end

    props.w = size
    props.gap = props.gap or 1
    props.pad = 0
    props.center = true
    props.radius = size / 2
    -- A lone standalone symbol sits in a true circular macOS 27 Liquid Glass
    -- button (size x size, matching Titlebars and Toolbars XL 36x36 circles)
    -- instead of a squashed oval; multi-child tiles (symbol + caption) keep
    -- vertical breathing room concentric with the capsule pad.
    local outer
    if #props <= 1 and not fit then
        props.h = props.h or size
        outer = capsulePresence(glass.props({ ui.stack(props) }, ctx), ctx)
    else
        table.insert(props, 1, ui.box{ w = 1, h = 3 })
        props[#props + 1] = ui.box{ w = 1, h = 3 }
        outer = capsulePresence(glass.props({ ui.column(props) }, ctx), ctx)
    end
    return ui.column(attachOuter(outer))
end

-- Clock digits that roll: each digit is a column of 0 to 9 behind a mask,
-- slid to its value with a soft spring when the minute turns, like an
-- odometer. Keyed from the right, so a ones digit keeps its column when
-- the hour gains a digit; other characters (a 12-hour clock's "AM") are
-- plain text. The cell is a fixed width so the column never jitters.
local ROLL = table.freeze({ response = 0.42, bounce = 0.08 })

local function rolling(key: string, text: string, label: { [string]: any })
    local size = label.size
    -- 0.60 gives both the 18 pt hour and 17 pt minute an equal 11 pt cell
    -- width on the 48 pt bar, keeping stacked digits aligned and preventing
    -- narrow digits like "1" from drifting apart.
    local width = math.ceil(size * 0.60)
    local height = math.ceil(size * 1.12)
    local count = utf8.len(text) or 0
    local row = { key = key, gap = 0 }
    local index = 0
    for _, code in utf8.codes(text) do
        index += 1
        local place = tostring(count - index)
        if code >= 48 and code <= 57 then
            local strip = { key = "strip", w = width, gap = 0, align = "topLeading",
                dy = -(code - 48) * height, animate = ROLL, appear = { animate = "none" } }
            for digit = 0, 9 do
                local props = table.clone(label)
                props.text = tostring(digit)
                strip[#strip + 1] = ui.box{ key = tostring(digit), w = width, h = height, ui.text(props) }
            end
            row[#row + 1] = ui.stack{ key = "digit:" .. place, w = width, h = height, decorative = true,
                ui.path{ key = "clip", d = "M0 0 H1 V1 H0 Z", viewBox = { 0, 0, 1, 1 },
                    w = width, h = height, mask = true },
                ui.column(strip) }
        else
            local props = table.clone(label)
            props.text = utf8.char(code)
            row[#row + 1] = ui.box{ key = "literal:" .. place, h = height, ui.text(props) }
        end
    end
    return ui.row(row)
end

-- Clock on vertical and horizontal bars: rolling odometer digits, plus the
-- date when the clock's "Show date" option is on. Click opens the calendar
-- (month and events).
function pills.clockBar(ctx, m)
    if not menubar.shows(ctx, "clock") then
        return pills.anchor(ctx)
    end
    local dark = not glass.isLight(ctx)
    local shadow = if dark then TEXT_SHADOW else nil
    local shadowRadius = if dark then 2 else nil
    local shadowOffset = if dark then TEXT_LIFT else nil

    if not glass.isVertical(ctx) then
        local textSize = glass.barTextSize(ctx)
        local props: { [any]: any } = { gap = 0, hover = HOVER }
        if m.showIcon then
            props[#props + 1] = L.barGlyph(ctx, { name = "calendar", size = textSize - 1, color = IDLE_SYMBOL })
            props[#props + 1] = ui.box{ w = 5, h = 1 }
        end
        if m.showDate then
            local now = os.time()
            local dateText = ctx.format.date(now, "EEEdMMM") or m.date
            props[#props + 1] = ui.text{ text = dateText, size = textSize - 1, weight = "medium",
                color = IDLE_HINT }
            props[#props + 1] = ui.box{ w = 7, h = 1 }
        end
        local digitStyle = { size = textSize, weight = "semibold", style = "rounded",
            color = "foreground/0.94", shadow = shadow, shadowRadius = shadowRadius, shadowOffset = shadowOffset }
        props[#props + 1] = rolling("hour", m.hour, digitStyle)
        props[#props + 1] = ui.text{ text = ":", size = textSize, weight = "semibold", style = "rounded",
            dy = -0.5, color = "foreground/0.72", shadow = shadow, shadowRadius = shadowRadius, shadowOffset = shadowOffset }
        props[#props + 1] = rolling("minute", m.minute, digitStyle)
        if m.meridiem then
            props[#props + 1] = ui.box{ w = 3, h = 1 }
            props[#props + 1] = ui.text{ text = m.meridiem, size = math.max(10, textSize - 2), weight = "semibold",
                color = IDLE_HINT }
        end
        props.help = m.date .. " " .. m.time
        return pills.barButton(ctx, props)
    end

    local w = pillWidth(ctx)
    local factor = w / 32
    local hourSize = math.round(16 * factor)
    local minuteSize = math.round(15 * factor)
    local smallSize = math.max(9, math.round(10 * factor))
    local iconSize = math.round(11 * factor)
    -- hover: the clock widget adds its click after this returns; barButton
    -- adds pressable motion whenever hover is set.
    local props = { gap = 0, hover = HOVER }
    if m.showIcon then
        props[#props + 1] = L.barGlyph(ctx, { name = "calendar", size = iconSize, color = IDLE_SYMBOL })
        props[#props + 1] = ui.box{ w = 1, h = 2 }
    else
        -- Clear the top 21 pt capsule curve evenly with the date at the bottom.
        props[#props + 1] = ui.box{ w = 1, h = 2.5 }
    end
    -- The hour leads, bold; the minutes sit lighter under it. A subtle 1 pt
    -- shadow keeps white digits crisp over bright wallpaper in Dark Mode,
    -- while Light Mode stays clean without a dark halo behind dark text.
    props[#props + 1] = rolling("hour", m.hour, { size = hourSize, weight = "bold", style = "rounded",
        shadow = shadow, shadowRadius = shadowRadius, shadowOffset = shadowOffset })
    props[#props + 1] = rolling("minute", m.minute, { size = minuteSize, weight = "medium", style = "rounded",
        color = "foreground/0.8", shadow = shadow, shadowRadius = shadowRadius, shadowOffset = shadowOffset })
    if m.meridiem then
        props[#props + 1] = ui.text{ text = m.meridiem, size = smallSize, weight = "semibold", color = IDLE_HINT,
            maxWidth = w - 2 }
    end
    if m.showDate then
        -- os.time(), not ctx.data.seconds: reading that feed would redraw
        -- the clock on every timed update, while the clock's own data
        -- (ctx.data.clock) changes once a minute and brings the date along.
        local now = os.time()
        props[#props + 1] = ui.box{ w = 1, h = 3 }
        props[#props + 1] = glass.divider(ctx, glass.insetSpan(w))
        props[#props + 1] = ui.box{ w = 1, h = 3 }
        props[#props + 1] = ui.text{ text = ctx.format.date(now, "EEE") or "", size = smallSize, weight = "medium",
            color = IDLE_HINT, maxWidth = w - 2 }
        props[#props + 1] = ui.text{ text = ctx.format.date(now, "d") or "", size = smallSize + 1, weight = "semibold",
            style = "rounded", color = "foreground/0.9", maxWidth = w - 2 }
        props[#props + 1] = ui.box{ w = 1, h = 1.5 }
    elseif not m.showIcon then
        -- Balance the 2.5 pt top spacer when showing time alone.
        props[#props + 1] = ui.box{ w = 1, h = 2.5 }
    end
    props.help = m.date .. " " .. m.time
    return pills.barButton(ctx, props)
end

return table.freeze(pills)
