-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- The bottom pills and tiles on the vertical bar: the shared capsule, its
-- tiles (see widgets/controls), the mode chip, the glass tile that OmniWM's
-- own bar widgets sit on, and the clock. Some need the finished skin's
-- helpers (glyph, barGlyph, px), which they reach through glass.look.

local glass = require("./glass")
local gauges = require("./gauges")
local menubar = require("./menubar")

local HOVER = glass.HOVER
local CAPTION = glass.CAPTION_COLOR
local IDLE_HINT = glass.IDLE_HINT
local TEXT_SHADOW, TEXT_LIFT = glass.TEXT_SHADOW, glass.TEXT_LIFT
local pressable, presence, capsulePresence, tileHeight =
    glass.pressable, glass.presence, glass.capsulePresence, glass.tileHeight
local pillWidth = glass.pillWidth

-- The finished look (glass.look).
local L = glass.look

local pills = {}

-- Window mode / prefix / paused chip, shaped like a workspace tile: a faint
-- green (amber when paused) tile with the symbol. Drawn by the live activity pill.
function pills.modeChip(style, w: number, ctx: Context?)
    local mode = style.keyboardMode
    if mode == nil or mode == "normal" then
        return nil
    end
    local tint = if mode == "paused" then "warning" else "success"
    local help = if mode == "paused"
        then "OmniWM shortcuts are paused."
        elseif mode == "prefix" then "Prefix: the next key runs an OmniWM command. Escape cancels."
        elseif mode == "named" then "Key mode: its keys run their commands until you press Escape."
        else "Window mode: keys run OmniWM commands until you press Escape."
    return ui.stack(presence({
        key = "mode",
        w = w,
        h = w,
        radius = w / 2,
        fill = L.statusFill(tint, "alert", ctx),
        help = help,
        ui.symbol {
            name = if mode == "paused" then "pause.fill" else "keyboard",
            size = math.round(w * 0.5),
            weight = "semibold",
            color = L.statusInk(tint, ctx),
        },
    }))
end

-- Shared capsule for the bar pills (controls, live, AirPods, mic):
-- the same cross-axis footprint as workspaces, on its own glass capsule.
-- Vertical bars stack tiles in a column; horizontal bars place them in a row.
-- Animating both containers lets the glass capsule spring smoothly when tiles
-- enter or leave. items.capsuleKey keys the capsule, for a widget that draws
-- more than one (widgets/live).
function pills.pill(items, ctx)
    local vertical = glass.isVertical(ctx)
    if vertical then
        items.w = pillWidth(ctx)
    else
        items.h = pillWidth(ctx)
    end
    items.animate = items.animate or glass.SPRING
    -- "none" holds the glass still too (widgets/controls' More).
    local still = items.animate == "none"
    local inner = if vertical then ui.column(items) else ui.row(items)
    local outer = glass.props({ inner }, ctx)
    outer.key = items.capsuleKey
    items.capsuleKey = nil
    outer.animate = if still then "none" else outer.animate or glass.SPRING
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
        -- hover = false: a button that answers the pointer some other way.
        if props.hover == false then
            props.hover = nil
        else
            props.hover = props.hover or HOVER
        end
        pressable(props)
    end
    props[1] = child
    return ui.stack(props)
end

-- Symbol with a small caption (alerts, batteries). On a vertical bar the
-- caption sits under the symbol; on a horizontal bar it sits beside it in a
-- pill row. text nil: the symbol alone, larger (look.captionlessGlyph),
-- centred in a plain tile.
function pills.captionedTile(ctx, size: number, glyph: number, symbol: string, text: string?, color: string?, props)
    local idle = glass.idleSymbol(ctx)
    if not text then
        return pills.tile(
            size,
            L.barGlyph(ctx, { name = symbol, size = glyph * L.captionlessGlyph, color = color or idle }),
            props,
            ctx
        )
    end
    props = props or {}
    if props.onClick or props.onRightClick or props.onScroll then
        props.hover = props.hover or HOVER
        pressable(props)
    end

    if not glass.isVertical(ctx) then
        props.h = size
        props.center = true
        props.radius = size / 2
        local gap = 4
        local side = math.max(3, math.round(size * 0.24) - gap)
        props.gap = gap
        props[1] = ui.box { w = side, h = 1 }
        props[2] = L.barGlyph(ctx, { name = symbol, size = glyph, color = color or idle })
        props[3] = ui.text {
            fontSmoothing = glass.fontSmoothing(ctx),
            text = text,
            size = math.max(11, glass.barTextSize(ctx) - 1),
            weight = "semibold",
            color = color or "secondaryForeground",
        }
        props[4] = ui.box { w = side, h = 1 }
        return ui.row(props)
    end

    props.w = size
    props.gap = 1
    props.center = true
    props.radius = size / 2
    props[1] = ui.box { w = 1, h = 2 }
    props[2] = L.barGlyph(ctx, { name = symbol, size = glyph, color = color or idle })
    props[3] = ui.text {
        fontSmoothing = glass.fontSmoothing(ctx),
        text = text,
        size = glass.CAPTION_SIZE,
        weight = "semibold",
        color = color or CAPTION,
        maxWidth = size - 2,
    }
    props[4] = ui.box { w = 1, h = 2 }
    return ui.column(props)
end

-- Hook for an OmniWM bar widget that repeats a menu bar item:
-- nothing while the helper's option for `key` hides it
-- (lib/mullion/menubar): a hidden tile takes no room, so it leaves no gap on
-- the bar. "shell toggle" keyboard shortcuts still open its panel, at the
-- screen's top-right corner, under the menu bar item that replaced it.
-- Otherwise renders the matched Mullion glass tile.
local function menuBarTile(ctx, key: string, child)
    if not menubar.shows(ctx, key) then
        return ui.box { w = 0, h = 0 }
    end
    return pills.barButton(ctx, { hover = HOVER, child })
end

-- OmniWM's Wi-Fi bars: 3 from -60 dBm, 2 from -70, 1 from -80, else 0. The
-- bar's fan, Control Center and the summary's words all read these edges.
function pills.wifiBars(rssi: number): number
    return if rssi >= -60 then 3 elseif rssi >= -70 then 2 elseif rssi >= -80 then 1 else 0
end

local WIFI_QUALITY = table.freeze({ [0] = "Weak", "Fair", "Good", "Excellent" })

-- The connected network's one-line summary, as macOS words it: signal quality,
-- band and security ("Excellent · 5 GHz · WPA3 Personal"). The dBm reading
-- and channel number stay out: they pushed the line to a second row.
function pills.wifiSummary(data: any): string?
    if type(data) ~= "table" then
        return nil
    end
    local parts = {}
    local rssi = data.rssi
    if type(rssi) == "number" then
        parts[#parts + 1] = WIFI_QUALITY[pills.wifiBars(rssi)]
    end
    for _, value in { data.band, data.security } do
        if type(value) == "string" and value ~= "" then
            parts[#parts + 1] = value
        end
    end
    return if #parts > 0 then table.concat(parts, " · ") else nil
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
    if
        type(previous) == "number"
        and previous >= pills.wifiBars(rssi - WIFI_MARGIN)
        and previous <= pills.wifiBars(rssi + WIFI_MARGIN)
    then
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
    local idle = glass.idleSymbol(ctx)
    if state.wired then
        return L.barGlyph(ctx, { name = "network", size = glyph * 1.15, color = idle })
    elseif not state.power then
        return L.barGlyph(ctx, { name = "wifi.slash", size = glyph * 1.15, color = IDLE_HINT })
    end
    local level = pills.steadyWifiLevel(ctx, state)
    local weak = state.connected and level == 0
    -- 1.05: the full fan outweighed the symbols around it at 1.15.
    local fan = glass.centred(ctx, glyph * 1.05, pillWidth(ctx))
    return gauges.wifiFan(level, fan, if weak then "warning" else idle, if weak then "warning/0.3" else nil)
end

-- Monochrome Bluetooth rune (HIG › Liquid Glass › Color on glass: reserve
-- accent color for the active workspace). Connected keeps full foreground
-- vibrancy; on-but-idle dims to 45%, like an inactive Control Center symbol,
-- with no badge (macOS draws none); off fades to secondaryForeground and
-- splits the rune cleanly around a diagonal slash, so off never rests on
-- colour alone (HIG › Accessibility).
-- Clearly below the light-mode symbol (foreground/0.80), so idle and
-- connected stay apart in both appearances.
local BT_IDLE = "foreground/0.45"

function pills.bluetoothIcon(ctx, state)
    local size = glass.centred(ctx, L.controlGlyph * L.scale(ctx) * 1.12, pillWidth(ctx))
    local rune = glass.centred(ctx, size * 0.85, size)
    local idle = glass.idleSymbol(ctx)
    local connected = state.power and state.connected > 0
    local runeColor = if connected then idle elseif state.power then BT_IDLE else IDLE_HINT
    local stack: { [any]: any } = {
        w = size,
        h = size,
        ui.path {
            key = "bt-rune",
            w = rune,
            h = rune,
            viewBox = { 0, 0, 24, 24 },
            d = if state.power then gauges.BT_RUNE else gauges.BT_RUNE_OFF,
            border = runeColor,
            borderWidth = 1.65,
        },
    }
    if not state.power then
        stack[#stack + 1] = ui.path {
            key = "bt-slash",
            w = rune,
            h = rune,
            viewBox = { 0, 0, 24, 24 },
            d = gauges.BT_SLASH,
            border = runeColor,
            borderWidth = 1.65,
            decorative = true,
        }
    end
    return ui.stack(stack)
end

function pills.controlCenterBar(ctx, state)
    local glyph = L.controlGlyph * L.scale(ctx) * L.captionlessGlyph
    return menuBarTile(
        ctx,
        "controlCenter",
        L.barGlyph(ctx, { name = state.symbol, size = glyph, color = glass.idleSymbol(ctx) })
    )
end

-- Weather tile: the condition symbol and the temperature, beside each
-- other on a horizontal bar, the temperature under it on a vertical one.
function pills.weatherBar(ctx, state)
    local vertical = glass.isVertical(ctx)
    local w = pillWidth(ctx)
    local glyph = L.controlGlyph * L.scale(ctx)
    local idle = glass.idleSymbol(ctx)
    if not vertical then
        return pills.barButton(ctx, {
            hover = HOVER,
            gap = 5,
            L.barGlyph(ctx, { name = state.symbol, size = glyph, color = idle }),
            ui.text {
                text = state.temp,
                size = glass.barTextSize(ctx),
                weight = "semibold",
                color = idle,
                fontSmoothing = glass.fontSmoothing(ctx),
            },
        })
    end
    return pills.barButton(ctx, {
        hover = HOVER,
        L.barGlyph(ctx, { name = state.symbol, size = glyph, color = idle }),
        ui.text {
            fontSmoothing = glass.fontSmoothing(ctx),
            text = state.temp,
            size = glass.CAPTION_SIZE,
            weight = "semibold",
            color = CAPTION,
            maxWidth = w - 2,
        },
    })
end

-- Hook for a widget the controls or live pill draws: an empty slot that only
-- anchors the widget's own panel for "shell toggle" keyboard shortcuts.
function pills.anchor(_ctx, _state)
    return ui.box { w = 1, h = 1 }
end

-- A lone app icon or menu bar snapshot (OmniWM's Menu Bar Apps widget, in
-- Themed or Mirror) comes sized for the Default skin: shrink it into
-- Mullion's app icon box, shape kept. Across a vertical bar it stays in the
-- box; along a horizontal bar a wide snapshot keeps its length and returns
-- true, so the capsule grows around it.
local function fitLoneImage(ctx, props, vertical: boolean): boolean
    local child = props[1]
    if
        #props ~= 1
        or type(child) ~= "table"
        or (child.image == nil and child.app == nil)
        or type(child.w) ~= "number"
        or type(child.h) ~= "number"
        or child.w <= 0
        or child.h <= 0
    then
        return false
    end
    local box = L.px(ctx, "icon")
    local k = math.min(1, box / child.h, if vertical then box / child.w else 1)
    child.w, child.h = child.w * k, child.h * k
    return not vertical and child.w > box
end

-- Bar button of any OmniWM widget (clock, weather, notifications, Control
-- Center…) on vertical and horizontal bars: one tile on its own Liquid Glass
-- capsule, the same cross-axis footprint as the shared pills, so any widget
-- added in Settings > Styles & Widgets > Bar fits in. The widget sets its
-- click and tooltip on the returned capsule.
function pills.barButton(ctx, props)
    if props.symbol then
        table.insert(
            props,
            1,
            L.barGlyph(
                ctx,
                { name = props.symbol, size = L.px(ctx, "symbol"), color = props.tint or glass.idleSymbol(ctx) }
            )
        )
    end
    local fit = props.fit == true
    local explicitSide = props.side
    props.symbol, props.tint, props.hue, props.joined, props.fit, props.side = nil, nil, nil, nil, nil, nil
    local interactive = props.onClick ~= nil
        or props.onPress ~= nil
        or props.onRightClick ~= nil
        or props.onScroll ~= nil
    if interactive then
        props.hover = props.hover or HOVER
    end
    local size = pillWidth(ctx)
    local vertical = glass.isVertical(ctx)
    fit = fitLoneImage(ctx, props, vertical) or fit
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
        props.pad = 0
        props.radius = h / 2
        local outer
        if #props <= 1 and not fit then
            -- A stack centers its child and has no gap.
            props.gap, props.center = nil, nil
            props.w = props.w or h
            outer = capsulePresence(glass.props({ ui.stack(props) }, ctx), ctx)
        else
            props.gap = props.gap or 4
            props.center = true
            local side = explicitSide or math.max(4, math.round(h * 0.28) - props.gap)
            table.insert(props, 1, ui.box { w = side, h = 1 })
            props[#props + 1] = ui.box { w = side, h = 1 }
            outer = capsulePresence(glass.props({ ui.row(props) }, ctx), ctx)
        end
        return ui.row(attachOuter(outer))
    end

    props.w = size
    props.pad = 0
    props.radius = size / 2
    -- A lone standalone symbol sits in a true circular macOS 27 Liquid Glass
    -- button (size x size, matching Titlebars and Toolbars XL 36x36 circles)
    -- instead of a squashed oval; multi-child tiles (symbol + caption) keep
    -- vertical breathing room concentric with the capsule pad.
    local outer
    if #props <= 1 and not fit then
        props.gap, props.center = nil, nil
        props.h = props.h or size
        outer = capsulePresence(glass.props({ ui.stack(props) }, ctx), ctx)
    else
        props.gap = props.gap or 1
        props.center = true
        table.insert(props, 1, ui.box { w = 1, h = 3 })
        props[#props + 1] = ui.box { w = 1, h = 3 }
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

local function rolling(ctx, key: string, text: string, label: { [string]: any })
    label.fontSmoothing = glass.fontSmoothing(ctx)
    local size = label.size
    -- 0.60 gives the 18 pt hour and minute an 11 pt cell width on the 48 pt
    -- bar, keeping stacked digits aligned and preventing narrow digits like
    -- "1" from drifting apart. A row as tall as the size keeps the hour and
    -- minute closer together than the time is to the date.
    local width = math.ceil(size * 0.60)
    local height = math.ceil(size)
    local count = utf8.len(text) or 0
    local row = { key = key, gap = 0 }
    local index = 0
    for _, code in utf8.codes(text) do
        index += 1
        local place = tostring(count - index)
        if code >= 48 and code <= 57 then
            local strip = {
                key = "strip",
                w = width,
                gap = 0,
                align = "topLeading",
                dy = -(code - 48) * height,
                animate = ROLL,
                appear = { animate = "none" },
            }
            for digit = 0, 9 do
                local props = table.clone(label)
                props.text = tostring(digit)
                strip[#strip + 1] = ui.box { key = tostring(digit), w = width, h = height, ui.text(props) }
            end
            row[#row + 1] = ui.stack {
                key = "digit:" .. place,
                w = width,
                h = height,
                decorative = true,
                ui.path {
                    key = "clip",
                    d = "M0 0 H1 V1 H0 Z",
                    viewBox = { 0, 0, 1, 1 },
                    w = width,
                    h = height,
                    mask = true,
                },
                ui.column(strip),
            }
        else
            local props = table.clone(label)
            props.text = utf8.char(code)
            row[#row + 1] = ui.box { key = "literal:" .. place, h = height, ui.text(props) }
        end
    end
    return ui.row(row)
end

-- The weekday and the day of the month under the vertical clock, worked out
-- once per date (`date` is ctx.data.date, which changes at midnight in the
-- same update as ctx.data.clock). OmniWM counts any os.time() call during a
-- draw as reading ctx.data.seconds, but only for that draw: it collects a
-- draw's reads afresh each time. So the draw after a date change brings one
-- extra redraw a second later, and otherwise the clock redraws only when
-- ctx.data.clock changes, once a minute.
local day = { date = nil :: string?, weekday = "", monthDay = "" }

local function dayParts(ctx, date: string): (string, string)
    if day.date ~= date then
        local now = os.time()
        day.date = date
        day.weekday = ctx.format.date(now, "EEE") or ""
        day.monthDay = ctx.format.date(now, "d") or ""
    end
    return day.weekday, day.monthDay
end

-- Clock on vertical and horizontal bars: rolling odometer digits, plus the
-- date when the clock's "Show date" option is on. Click opens the calendar
-- (month and events). It reads no time while drawing (dayParts aside), and
-- menubar.shows does not age the helper's reading for it, so it redraws
-- once a minute, not every second.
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
            props[#props + 1] =
                L.barGlyph(ctx, { name = "calendar", size = textSize - 1, color = glass.idleSymbol(ctx) })
            props[#props + 1] = ui.box { w = 5, h = 1 }
        end
        if m.showDate then
            -- ctx.data.date, which OmniWM formats from the same EEEdMMM
            -- template, so the clock reads no time while drawing.
            props[#props + 1] = ui.text {
                text = m.date,
                size = textSize - 1,
                weight = "medium",
                color = IDLE_HINT,
                fontSmoothing = glass.fontSmoothing(ctx),
            }
            props[#props + 1] = ui.box { w = 7, h = 1 }
        end
        local digitStyle = {
            size = textSize,
            weight = "semibold",
            style = "rounded",
            color = "foreground/0.94",
            shadow = shadow,
            shadowRadius = shadowRadius,
            shadowOffset = shadowOffset,
        }
        -- "下午8:05", "오후 8:05": the meridiem goes where the locale puts it.
        local function meridiem()
            return ui.text {
                fontSmoothing = glass.fontSmoothing(ctx),
                text = m.meridiem,
                size = math.max(10, textSize - 2),
                weight = "semibold",
                color = IDLE_HINT,
            }
        end
        if m.meridiem and m.meridiemFirst then
            props[#props + 1] = meridiem()
            props[#props + 1] = ui.box { w = 3, h = 1 }
        end
        props[#props + 1] = rolling(ctx, "hour", m.hour, digitStyle)
        props[#props + 1] = ui.text {
            fontSmoothing = glass.fontSmoothing(ctx),
            text = ":",
            size = textSize,
            weight = "semibold",
            style = "rounded",
            dy = -0.5,
            color = "foreground/0.72",
            shadow = shadow,
            shadowRadius = shadowRadius,
            shadowOffset = shadowOffset,
        }
        props[#props + 1] = rolling(ctx, "minute", m.minute, digitStyle)
        if m.meridiem and not m.meridiemFirst then
            props[#props + 1] = ui.box { w = 3, h = 1 }
            props[#props + 1] = meridiem()
        end
        props.help = m.date .. " " .. m.time
        return pills.barButton(ctx, props)
    end

    local w = pillWidth(ctx)
    local factor = w / 32
    local hourSize = math.round(16 * factor)
    -- One size for both rows: the hour leads by weight and tone, as a 1 pt
    -- step read as a mistake.
    local minuteSize = hourSize
    local smallSize = math.max(10, math.round(10 * factor))
    local iconSize = math.round(11 * factor)
    -- hover: the clock widget adds its click after this returns; barButton
    -- adds pressable motion whenever hover is set.
    local props = { gap = 0, hover = HOVER }
    if m.showIcon then
        props[#props + 1] = L.barGlyph(ctx, { name = "calendar", size = iconSize, color = glass.idleSymbol(ctx) })
        props[#props + 1] = ui.box { w = 1, h = 2 }
    else
        -- Clear the top 21 pt capsule curve evenly with the date at the bottom.
        props[#props + 1] = ui.box { w = 1, h = glass.px(ctx, 2.5) }
    end
    -- The hour leads, bold; the minutes sit lighter under it. A subtle 1 pt
    -- shadow keeps white digits crisp over bright wallpaper in Dark Mode,
    -- while Light Mode stays clean without a dark halo behind dark text.
    props[#props + 1] = rolling(ctx, "hour", m.hour, {
        size = hourSize,
        weight = "bold",
        style = "rounded",
        shadow = shadow,
        shadowRadius = shadowRadius,
        shadowOffset = shadowOffset,
    })
    props[#props + 1] = rolling(ctx, "minute", m.minute, {
        size = minuteSize,
        weight = "medium",
        style = "rounded",
        color = "foreground/0.86",
        shadow = shadow,
        shadowRadius = shadowRadius,
        shadowOffset = shadowOffset,
    })
    if m.meridiem then
        props[#props + 1] = ui.text {
            fontSmoothing = glass.fontSmoothing(ctx),
            text = m.meridiem,
            size = smallSize,
            weight = "semibold",
            color = IDLE_HINT,
            maxWidth = w - 2,
        }
    end
    if m.showDate then
        local weekday, monthDay = dayParts(ctx, m.date)
        props[#props + 1] = ui.box { w = 1, h = 4 }
        props[#props + 1] = glass.insetRule(ctx, w)
        props[#props + 1] = ui.box { w = 1, h = 4 }
        props[#props + 1] = ui.text {
            text = weekday,
            size = smallSize,
            weight = "medium",
            color = CAPTION,
            maxWidth = w - 2,
            fontSmoothing = glass.fontSmoothing(ctx),
        }
        props[#props + 1] = ui.text {
            fontSmoothing = glass.fontSmoothing(ctx),
            text = monthDay,
            size = smallSize + 1,
            weight = "semibold",
            style = "rounded",
            color = "foreground/0.9",
            maxWidth = w - 2,
        }
        props[#props + 1] = ui.box { w = 1, h = glass.px(ctx, 1.5) }
    elseif not m.showIcon then
        -- Balance the 2.5 pt top spacer when showing time alone.
        props[#props + 1] = ui.box { w = 1, h = glass.px(ctx, 2.5) }
    end
    props.help = m.date .. " " .. m.time
    return pills.barButton(ctx, props)
end

return table.freeze(pills)
