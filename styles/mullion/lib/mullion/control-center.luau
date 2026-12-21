-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Native macOS 27 Golden Gate Control Center: one smoky Liquid Glass sheet,
-- like every other Mullion popover, holding the Overview's modules. A
-- module opens its detail in place (Wi-Fi, Bluetooth, Now Playing, Sound,
-- Displays, System Stats, Extras), with a Back button; there are no tabs.

local footer = require("./footer")
local glass = require("./glass")
-- The finished look (glass.look): lib/look.luau requires this file, so
-- it cannot be required back.
local L = glass.look
local controls = require("./controls-ui")
local dimmerly = require("./dimmerly")
local drag = require("./slider-drag")
local media = require("./media-panel")
local networkPanels = require("./network-panels")
local pills = require("./pills")
local power = require("./power")
local vars = require("./vars")
local scrollHud = require("./scroll-hud")
local statsModel = require("./stats-model")
local systemStats = require("./system-stats")
local util = require("./util")

local controlCenter = {}

-- The details a module opens (ctx.state.overviewDetail). Wi-Fi, Bluetooth,
-- Now Playing and System Stats are drawn here from their models; Sound,
-- Displays and Extras are the widget's body (widgets/control-center/init.luau).
local DETAILS = table.freeze({
    wifi = "Wi-Fi",
    bluetooth = "Bluetooth",
    media = "Now Playing",
    sound = "Sound",
    displays = "Displays",
    stats = "System Stats",
    extras = "Extras",
})

-- The detail open, or nil for the Overview: anything else stored is dropped.
function controlCenter.detail(state): string?
    local detail = state.overviewDetail
    if type(detail) == "string" and DETAILS[detail] then
        return detail
    end
    state.overviewDetail = nil
    return nil
end

-- Control Center opens on the Overview, not on the detail it was closed on
-- (OmniWM keeps the widget's state). OmniWM tells a widget neither that its
-- popover is open nor that it closed, and the bar button's click must stay
-- ui.popout (OmniWM opens the popover only for that exact value). So while
-- the sheet shows it renders at least every ALIVE seconds (keepAlive), and
-- a press on the bar button resets the detail only when the sheet has not
-- rendered for longer than that: the popover is closed and this press
-- opens it. A press that closes it leaves the detail alone, so the sheet
-- does not flash back to the Overview on its way out.
local ALIVE = 1
local function keepAlive(ctx)
    local state = ctx.state
    state.ccAliveAt = os.clock()
    if state.ccBeat == nil then
        state.ccBeat = omniwm.after(ALIVE, function()
            state.ccBeat = nil
            state.ccBeatAt = os.clock()
        end)
    end
end

function controlCenter.reset(owner, event, now: number?)
    if event.phase ~= "down" then
        return
    end
    local state = owner.state
    local alive = state.ccAliveAt
    if type(alive) == "number" and (now or os.clock()) - alive <= ALIVE * 1.5 then
        return -- the popover is open: this press closes it
    end
    state.overviewDetail = nil
    state.ccTitleHover = nil
end

local function opener(detail: string)
    return function(next)
        next.state.overviewDetail = detail
    end
end

-- Lightweight Wi-Fi model for Control Center's inline detail view (avoids a
-- circular require back through default/lib/wifi -> lib/look).
local function inlineWifiModel(ctx)
    local data = vars.demo.wifi(ctx, ctx.data.wifi)
    local connection = ctx.data.connection
    local wired = connection ~= nil and connection.kind == "ethernet"
    if not data and not wired then
        return nil
    end
    local connected = data ~= nil and data.connected == true
    local m: { [string]: any } = {
        wired = wired,
        available = data ~= nil,
        power = data ~= nil and data.power == true,
        connected = connected,
        -- Steadied with the same thresholds and margin as the bar's fan
        -- (pills.steadyWifiLevel); each keeps its own history, so near a
        -- threshold the two can differ.
        level = pills.steadyWifiLevel(
            ctx,
            { rssi = if data then data.rssi else nil, connected = connected, level = if connected then 0 else -1 }
        ),
        details = {},
        actions = {},
    }
    if data then
        m.status = if data.power then "On" else "Off"
        m.name = data.ssid or "Network name hidden"
        -- The connected row's summary comes from networkPanels.wifiSummary.
        if data.power and data.location ~= "authorized" then
            m.actions[#m.actions + 1] = {
                symbol = "location.fill",
                text = "Allow location access to show the network name",
                command = "wifi authorize",
                wrap = true,
                prompt = true,
            }
        end
    end
    m.actions[#m.actions + 1] =
        { symbol = "gearshape", text = "Wi-Fi Settings…", command = "wifi settings", wrap = true }
    return m
end

-- Lightweight Bluetooth model for Control Center's inline detail view.
-- AirPods report their buds and case instead of one battery; the level
-- shown is the lower bud's (power.budLevel), as in the batteries panel.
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
            local battery = if entry.connected then power.budLevel(entry) else nil
            m.devices[#m.devices + 1] = {
                id = entry.id,
                name = entry.name,
                connected = entry.connected == true,
                symbol = power.deviceSymbol(entry.name, entry.kind),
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
controlCenter.bluetoothModel = inlineBluetoothModel

-- The ctx.state key of a display's brightness drag (lib/mullion/slider-drag),
-- in the Displays detail and the Overview's Display pill alike, so a level
-- dragged or released on one display never shows on another.
function controlCenter.brightnessDragKey(id: string): string
    return "brightnessDrag-" .. id
end

-- Every display's brightness row: { id, name, value (0–100), available },
-- with the command OmniWM sets it by, or the UUID Dimmerly sets it by
-- (lib/mullion/dimmerly.luau, once the user connected it; OmniWM keeps
-- every display it can set itself). The main display comes first when OmniWM reports it without an id.
function controlCenter.brightnessDisplays(ctx)
    local b = ctx.data.brightness
    local rows = {}
    if b and b.available and not b.mainDisplayId then
        rows[1] = { id = "main", name = "Main Display", value = b.value, available = true, command = "brightness" }
    end
    for _, display in (b and b.displays) or {} do
        rows[#rows + 1] = {
            id = display.id,
            name = display.name,
            value = display.value,
            available = display.available == true,
            command = if display.available then "brightness display " .. display.id else nil,
        }
    end
    local known = dimmerly.displays(ctx.state)
    if not known then
        return rows
    end
    local matched = {}
    for _, row in rows do
        local key = if type(row.id) == "string" then string.upper(row.id) else nil
        local display = key and known[key]
        if display then
            matched[key] = true
            if not row.available then
                row.available, row.value, row.dimmerly = true, display.value, display.uuid
            end
        end
    end
    local rest = {}
    for key in known do
        if not matched[key] then
            rest[#rest + 1] = key
        end
    end
    table.sort(rest)
    for _, key in rest do
        local display = known[key]
        rows[#rows + 1] = {
            id = display.uuid,
            name = display.name,
            value = display.value,
            available = true,
            dimmerly = display.uuid,
        }
    end
    return rows
end

-- What to say about connecting Dimmerly, or nil: OmniWM reports no display
-- it could help with, or its displays are there.
function controlCenter.dimmerlyStatus(ctx): dimmerly.Status?
    if not ctx.data.brightness then
        return nil
    end
    local rows = controlCenter.brightnessDisplays(ctx)
    for _, row in rows do
        if not row.available then
            return dimmerly.status(ctx.state)
        end
    end
    return if #rows == 0 then dimmerly.status(ctx.state) else nil
end

-- The click on Connect in the Displays detail.
function controlCenter.connectDimmerly(owner)
    dimmerly.connect(owner.state)
end

-- The ctx.state key of a display's scroll steps (scroll-hud.luau), per
-- display, so a step never builds on another display's level.
local function brightnessHudKey(id: string): string
    return "ccBrightnessHud-" .. id
end

-- Sets a brightnessDisplays row to percent (0–100), through OmniWM or
-- Dimmerly.
function controlCenter.setBrightness(state, row, percent: number)
    local value = math.clamp(math.round(percent), 0, 100)
    if row.dimmerly then
        dimmerly.set(state, row.dimmerly, value)
    elseif row.command then
        omniwm.run(string.format("%s set %d", row.command, value))
    end
end

-- Sets a row to a dragged level (0–1), from the Overview's Display pill or
-- the Displays detail. A drag ends any scroll run, so the next scroll
-- starts from the drag.
function controlCenter.dragBrightness(state, row, level: number)
    state[brightnessHudKey(row.id) .. "Target"] = nil
    controlCenter.setBrightness(state, row, level * 100)
end

-- A module badge's fill and glyph colour, the same as glass.badge in the
-- Bluetooth and Wi-Fi rows: filled (accent, or activeTint) when on, grey
-- when off.
local function activeBadgeColors(ctx, active: boolean, activeTint: string?)
    if not active then
        return glass.FILL.strong, glass.badgeInk(ctx)
    end
    return activeTint or "accent", "accentForeground"
end

-- A module card on the Control Center sheet (glass.CARD_FILL, as look.group).
local function floatingModule(ctx, props)
    props.fill = props.fill or glass.cardFill(ctx)
    if props.onClick ~= nil then
        props.hover = props.hover or glass.HOVER
        glass.pressable(props, glass.PRESS_ROW)
    end
    return props
end

-- The 34 pt round badge holding a module's icon, `fill` behind it.
local function badgeDisc(fill: string, icon)
    return ui.stack(glass.circle(34, { fill = fill, animate = glass.GENTLE, icon }))
end

local function moduleTile(ctx, opts)
    local w: number = opts.w
    local h: number = opts.h or 54
    local textW = math.max(40, w - 58)
    local badgeFill, iconColor = activeBadgeColors(ctx, opts.active, opts.tint)
    local icon = if opts.rune
        then ui.path {
            w = 17,
            h = 17,
            viewBox = { 0, 0, 24, 24 },
            d = glass.BT_RUNE,
            border = iconColor,
            borderWidth = 1.8,
        }
        else L.glyph { name = opts.symbol, w = 16, h = 16, color = iconColor, pulse = opts.pulse }
    return ui.row(floatingModule(ctx, {
        key = opts.key,
        w = w,
        h = h,
        radius = glass.RADIUS.card,
        pad = 8,
        gap = 8,
        onClick = opts.onClick,
        onRightClick = opts.onRightClick,
        help = opts.help,
        opacity = if opts.disabled then 0.55 else nil,
        badgeDisc(badgeFill, icon),
        ui.column {
            gap = 1,
            grow = 1,
            center = false,
            L.text { text = opts.title, size = 13, weight = "semibold", maxWidth = textW },
            L.caption { text = opts.subtitle, maxWidth = textW },
        },
    }))
end

-- Compact 56 pt Liquid Glass circular toggle holding a centered 36 pt badge
-- (matching moduleTile's 10 pt ring and badge rhythm, never an opaque white disc).
local function circleToggle(ctx, opts)
    local size: number = opts.size or 56
    local on = opts.active == true
    local badgeFill, iconColor = activeBadgeColors(ctx, on, opts.tint)
    local props = {
        key = opts.key,
        w = size,
        h = size,
        radius = size / 2,
        onClick = opts.onClick,
        onRightClick = opts.onRightClick,
        help = opts.help,
        opacity = if opts.disabled then 0.55 else nil,
        badgeDisc(
            badgeFill,
            L.glyph {
                name = opts.symbol,
                w = opts.iconSize or 17,
                h = opts.iconSize or 17,
                color = iconColor,
                pulse = opts.pulse,
            }
        ),
    }
    floatingModule(ctx, props)
    return ui.stack(props)
end

-- The Display pill's display: the main one when it can be set, else the
-- first that can.
local function primaryDisplay(ctx)
    local rows = controlCenter.brightnessDisplays(ctx)
    local b = ctx.data.brightness
    local main = b and (b.mainDisplayId or "main")
    local first
    for _, row in rows do
        if row.available then
            if row.id == main then
                return row
            end
            first = first or row
        end
    end
    return first
end

local GAP, PILL_H = 10, 56
-- Trackpad points per brightness step (a mouse wheel notch is one step),
-- the step in percent, and how long a step builds on the last one.
local SCROLL_POINTS, BRIGHTNESS_STEP = 12, 5
local BRIGHTNESS_HOLD: scrollHud.StepOptions = { hold = 1 }

-- Wi-Fi and Bluetooth tiles side by side.
local function heroRow(ctx, outerW: number)
    local halfW = (outerW - GAP) / 2

    -- Wi-Fi / Ethernet state
    local wifiData = vars.demo.wifi(ctx, ctx.data.wifi)
    local conn = ctx.data.connection
    local wired = conn ~= nil and conn.kind == "ethernet"
    local wifiActive = wired or (wifiData ~= nil and wifiData.power and wifiData.connected)
    local wifiTitle = if wired then "Ethernet" else "Wi-Fi"
    local wifiSub = if wired
        then "Connected"
        elseif not wifiData then "Unavailable"
        elseif not wifiData.power then "Off"
        elseif wifiData.ssid and wifiData.ssid ~= "" then wifiData.ssid
        elseif wifiData.connected then "Connected"
        else "Not Connected"
    local wifiSymbol = if wired then "network" elseif wifiData and wifiData.power then "wifi" else "wifi.slash"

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
    local btSub = if not bt
        then "Unavailable"
        elseif not btGranted then "Allow Access"
        elseif not bt.power then "Off"
        elseif btConnected > 0 then (tostring(btConnected) .. " Connected")
        else "On"

    return ui.row {
        w = outerW,
        gap = GAP,
        moduleTile(ctx, {
            w = halfW,
            h = PILL_H,
            active = wifiActive,
            symbol = wifiSymbol,
            title = wifiTitle,
            subtitle = wifiSub,
            onClick = opener("wifi"),
            onRightClick = "wifi settings",
            help = "Show Wi-Fi details (right-click for Settings)",
        }),
        moduleTile(ctx, {
            w = halfW,
            h = PILL_H,
            active = btActive,
            rune = true,
            title = "Bluetooth",
            subtitle = btSub,
            onClick = if bt and not btGranted then "bluetooth authorize" else opener("bluetooth"),
            onRightClick = "bluetooth settings",
            help = if bt and not btGranted
                then "Allow Bluetooth Access"
                else "Show Bluetooth details (right-click for Settings)",
        }),
    }
end

-- OmniWM's Dim Inactive Windows: whether it is on, and the tile's click.
-- Widgets cannot read the setting, so the Mullion helper publishes it as
-- mullion.dimming (widgets/helper/menubar.zsh), within a few seconds of a
-- change. Without a reading (the helper not running) the state is unknown:
-- nil, and the tile claims neither On nor Off. A click still toggles it.
-- With a reading, a click flips the tile at once (ctx.state.ccDim) and keeps
-- that until the reading changes, or for DIM_HOLD seconds at most. A changed
-- reading ends the click, so dimming turned back another way shows.
local DIM_HOLD = 10
-- The helper publishes mullion.dimming only when it changes, so its age
-- says nothing. mullion.menubar, from the same provider, goes out at least
-- every 2 minutes: when that is older than DIM_STALE seconds, the helper died
-- without publishing "off", and the dimming reading counts as none. Aging
-- reads os.time(), which Control Center's interval (60 s) already allows for.
local DIM_STALE = 150
local function dimming(ctx): (boolean?, (any) -> ())
    local _, helperGone = vars.read(ctx, "mullion.menubar", DIM_STALE)
    local reading = if helperGone then nil else vars.read(ctx, "mullion.dimming")
    local known: boolean? = if reading and reading.off ~= true then reading.enabled == true else nil
    local on: boolean? = known
    local pending = ctx.state.ccDim
    if pending and (known == nil or pending.from ~= known or os.time() - pending.at >= DIM_HOLD) then
        ctx.state.ccDim = nil
    elseif pending then
        on = pending.on
    end
    local function toggle(next)
        next.state.ccDim = if on == nil then nil else { on = not on, from = known, at = os.time() }
        omniwm.run("toggle-inactive-dimming")
    end
    return on, toggle
end
-- Public for its test (tests/control-center.test.luau).
controlCenter.dimming = dimming

-- OmniWM's Keep Awake (Prevent Sleep): the tile's state, subtitle, click and
-- tooltip. ctx.data.awake.until is the expiry of a timed run, shown as
-- "Until 22:30" in the user's 12- or 24-hour clock; a click turns it on until turned off, or off.
local function keepAwake(ctx)
    local on = ctx.select("awake", "on") == true
    local expiry = if on then ctx.select("awake", "until") else nil
    local subtitle = if not on
        then "Off"
        elseif type(expiry) == "number" then "Until " .. (ctx.format.date(expiry, "jmm") or "")
        else "On"
    return {
        on = on,
        subtitle = subtitle,
        command = if on then "session awake off" else "session awake on",
        help = "Keep Awake: " .. subtitle .. (if on then ". Click to turn off" else ". Click to turn on"),
    }
end
controlCenter.keepAwake = keepAwake
controlCenter.DIM_STALE = DIM_STALE

-- Quick toggles, two rows either way: on Macs with a battery, Dark Mode,
-- Night Shift, Dim Inactive and Keep Awake sit as compact glass circles
-- spread across one row, with the full-width Battery tile below (beside four
-- circles a tile would be 44 pt, too narrow for its badge and text). On
-- desktop Macs they are half-width tiles in two rows, aligned with the
-- columns above: Dark Mode and Night Shift, then Dim Inactive and Keep
-- Awake. Three tiles in one row would cut their titles short.
local function togglesRow(ctx, outerW: number)
    local dimOn, dimToggle = dimming(ctx)
    local dimState = if dimOn == nil then "Unknown" elseif dimOn then "On" else "Off"
    local awake = keepAwake(ctx)
    local isDark = not glass.isLight(ctx)
    local night = ctx.data.nightShift
    local nightAvail = night ~= nil and night.available
    local nightOn = nightAvail and night.enabled
    -- One spec per toggle, drawn as a circle or a half-width tile below.
    -- Tooltips: the state, then what a click does.
    local toggles = {
        {
            key = "dark-mode",
            active = isDark,
            symbol = "circle.lefthalf.filled",
            title = "Dark Mode",
            subtitle = if isDark then "On" else "Off",
            onClick = "appearance toggle",
            help = "Dark Mode: " .. (if isDark then "On. Click to turn off" else "Off. Click to turn on"),
            pulse = glass.bounce(if isDark then "cc-dark" else "cc-light"),
        },
        {
            key = "night-shift",
            active = nightOn,
            disabled = not nightAvail,
            symbol = "sun.horizon.fill",
            title = "Night Shift",
            subtitle = if not nightAvail then "Unavailable" elseif nightOn then "On" else "Off",
            onClick = if not nightAvail then nil elseif nightOn then "night-shift off" else "night-shift on",
            onRightClick = "brightness settings",
            help = if not nightAvail
                then "Night Shift: Unavailable"
                elseif nightOn then "Night Shift: On. Click to turn off"
                else "Night Shift: Off. Click to turn on",
            pulse = if nightAvail then glass.bounce(if nightOn then "cc-night-on" else "cc-night-off") else nil,
        },
        {
            active = dimOn == true,
            symbol = "macwindow.on.rectangle",
            title = "Dim Inactive",
            subtitle = dimState,
            onClick = dimToggle,
            help = "Dim Inactive Windows: " .. dimState .. (if dimOn == nil
                then " (the Mullion helper shows it)"
                else ""),
            pulse = if dimOn == nil then nil else glass.bounce(if dimOn then "cc-dim-on" else "cc-dim-off"),
        },
        {
            key = "keep-awake",
            active = awake.on,
            symbol = "cup.and.saucer.fill",
            title = "Keep Awake",
            subtitle = awake.subtitle,
            onClick = awake.command,
            help = awake.help,
            pulse = glass.bounce(if awake.on then "cc-awake-on" else "cc-awake-off"),
        },
    }

    if ctx.data.battery ~= nil then
        local level = ctx.data.battery
        local charging = ctx.data.charging == true
        local row = { w = outerW, gap = (outerW - PILL_H * #toggles) / (#toggles - 1) }
        for _, spec in toggles do
            spec.size = PILL_H
            table.insert(row, circleToggle(ctx, spec))
        end
        return ui.column {
            w = outerW,
            gap = GAP,
            center = false,
            ui.row(row),
            moduleTile(ctx, {
                key = "cc-battery",
                w = outerW,
                h = PILL_H,
                active = true,
                tint = power.tint(level, charging) or "success",
                symbol = L.batterySymbol(level, charging),
                title = ctx.format.percent(level / 100),
                subtitle = "Battery",
                onClick = "battery settings",
                help = "Open Battery Settings",
            }),
        }
    end

    local halfW = (outerW - GAP) / 2
    local function tile(spec)
        spec.w, spec.h = halfW, PILL_H
        return moduleTile(ctx, spec)
    end
    return ui.column {
        w = outerW,
        gap = GAP,
        center = false,
        ui.row { w = outerW, gap = GAP, tile(toggles[1]), tile(toggles[2]) },
        ui.row { w = outerW, gap = GAP, tile(toggles[3]), tile(toggles[4]) },
    }
end

-- A module's title that opens its detail: the title and a chevron, 22 pt
-- high (>= 20 pt macOS minimum hit target), with press feedback for both
-- pointer and touch. On hover the chevron brightens and steps 2 pt right,
-- the way a disclosure answers on macOS.
local TITLE_H = 22
-- `inset` keeps the chevron that far in from the row's end, in line with
-- the chevrons inside the padded pills below.
local function openingTitle(ctx, title: string, width: number, detail: string, inset: number?)
    local hovered = ctx.state.ccTitleHover == detail
    return ui.row(glass.pressable({
        w = width,
        h = TITLE_H,
        gap = 4,
        radius = glass.RADIUS.chip,
        help = "Show " .. title,
        onHover = function(owner, event)
            if event.phase == "began" then
                owner.state.ccTitleHover = detail
            elseif event.phase == "ended" and owner.state.ccTitleHover == detail then
                owner.state.ccTitleHover = nil
            end
        end,
        onClick = function(owner)
            owner.state.ccTitleHover = nil
            owner.state.overviewDetail = detail
        end,
        L.panelTitle(title, width - 14),
        ui.box { grow = 1 },
        L.glyph {
            key = "cc-open-" .. detail,
            name = "chevron.right",
            w = 10,
            h = 10,
            color = if hovered then "foreground" else "secondaryForeground",
            dx = if hovered then 2 else 0,
            animate = glass.GENTLE,
        },
        ui.box { w = inset or 0, h = 1 },
    }, glass.PRESS_ROW))
end

-- A floating pill with a title over a slider row: 12 pt padding, a 16 pt
-- title that opens `detail`, 4 pt and the 24 pt slider row, held fixed for
-- overviewHeight.
local SLIDER_PILL_H = 12 + TITLE_H + 4 + controls.SLIDER_H + 12
local function sliderPill(ctx, outerW: number, title: string, detail: string, row)
    return ui.column(floatingModule(ctx, {
        w = outerW,
        h = SLIDER_PILL_H,
        radius = glass.RADIUS.card,
        pad = 12,
        gap = 4,
        center = false,
        openingTitle(ctx, title, outerW - 24, detail),
        row,
    }))
end

-- A slider pill's row when there is nothing to set: the title still opens
-- the detail (output devices, Night Shift, Displays Settings).
local function unavailableRow(inner: number)
    return ui.row {
        w = inner,
        h = controls.SLIDER_H,
        L.text { text = "Unavailable", size = 13, color = "secondaryForeground", maxWidth = inner },
    }
end

-- The main display's brightness, or "Unavailable" when none can be set.
-- Leading and trailing slots match soundPill's mute button (22 pt) and
-- trailing value slot (28 pt) so the Display and Sound slider tracks line
-- up vertically.
local function displayPill(ctx, outerW: number)
    local inner = outerW - 24
    local disp = primaryDisplay(ctx)
    if not disp then
        local status = controlCenter.dimmerlyStatus(ctx)
        -- Dimmerly may help: say so, and open Displays, where Connect is.
        local row = if not status
            then unavailableRow(inner)
            else glass.bleed(
                glass.pressable({
                    key = "cc-dimmerly",
                    h = controls.SLIDER_H,
                    pad = glass.ROW_BLEED,
                    radius = glass.RADIUS.row,
                    hover = glass.HOVER,
                    onClick = opener("displays"),
                    help = status.text,
                    L.text { text = status.title, size = 13, color = "secondaryForeground", maxWidth = inner },
                }, glass.PRESS_ROW),
                inner
            )
        return sliderPill(ctx, outerW, "Display", "displays", row)
    end
    local dragKey = controlCenter.brightnessDragKey(disp.id)
    local level = drag.level(ctx.state, dragKey, math.clamp(disp.value / 100, 0, 1))
    local dragging = drag.active(ctx.state, dragKey)
    local hudKey = brightnessHudKey(disp.id)
    -- Scrolling over the slider steps the brightness by 5%, as the bar's
    -- brightness tile did; a step within a second builds on the last one,
    -- which OmniWM may not have reported yet (scroll-hud.luau). It starts
    -- from what the slider shows, so a drag in between is not undone.
    local function scroll(owner, event)
        local steps = util.scrollSteps(owner, "ccBrightnessScroll-" .. disp.id, event, SCROLL_POINTS)
        if steps ~= 0 then
            local shown = drag.level(owner.state, dragKey, math.clamp(disp.value / 100, 0, 1))
            local value = scrollHud.step(
                owner.state,
                hudKey,
                math.round(shown * 100),
                steps * BRIGHTNESS_STEP,
                nil,
                BRIGHTNESS_HOLD
            )
            controlCenter.setBrightness(owner.state, disp, value)
        end
    end
    local state = ctx.state
    local function apply(value: number)
        controlCenter.dragBrightness(state, disp, value)
    end
    return sliderPill(
        ctx,
        outerW,
        "Display",
        "displays",
        ui.row {
            w = inner,
            gap = 8,
            ui.stack { w = 22, h = 22, L.glyph { name = "sun.min", size = 14, color = "secondaryForeground" } },
            ui.row {
                onScroll = scroll,
                controls.slider(ctx, {
                    key = "cc-display-brightness-" .. disp.id,
                    w = inner - 66,
                    h = controls.SLIDER_H,
                    color = "accent",
                    value = level,
                    dragging = dragging,
                    help = "Display brightness",
                    onChange = drag.handler(dragKey, apply),
                }),
            },
            controls.trailingValue(
                ctx,
                { key = "cc-display", symbol = "sun.max", size = 16, level = level, dragging = dragging }
            ),
        }
    )
end

-- The output volume, with a mute button, or "Unavailable".
local function soundPill(ctx, outerW: number)
    local vol = ctx.data.volume
    local inner = outerW - 24
    if vol == nil then
        return sliderPill(ctx, outerW, "Sound", "sound", unavailableRow(inner))
    end
    local muted = ctx.data.muted == true
    return sliderPill(
        ctx,
        outerW,
        "Sound",
        "sound",
        controls.volumeRow(ctx, {
            key = "cc-sound",
            w = inner,
            sliderW = inner - 66,
            muteH = 22,
            muted = muted,
            mute = "volume mute",
            level = math.clamp(vol / 100, 0, 1),
        })
    )
end

local FOOTER_PILL_H = 34

-- A compact glass button in the Overview's footer row, aligned to
-- the two-column grid of heroRow, opening its detail in place.
local function footerPill(ctx, opts)
    local w: number = opts.w
    return ui.row(floatingModule(ctx, {
        key = opts.key,
        w = w,
        h = FOOTER_PILL_H,
        radius = glass.RADIUS.card,
        gap = 6,
        onClick = opts.onClick,
        help = opts.help,
        ui.box { grow = 1, h = 1 },
        L.glyph { name = opts.symbol, size = 13, w = 15, h = 15, color = "secondaryForeground" },
        L.rowTitle { text = opts.title, maxWidth = w - 40 },
        ui.box { grow = 1, h = 1 },
    }))
end

-- System Stats (left) and Extras (right) side by side at the bottom of the
-- Overview, matching the two-column rhythm of heroRow above.
local function footerRow(ctx, outerW: number)
    local halfW = (outerW - GAP) / 2
    return ui.row {
        key = "cc-footer",
        w = outerW,
        h = FOOTER_PILL_H,
        gap = GAP,
        footerPill(ctx, {
            key = "cc-footer-stats",
            w = halfW,
            symbol = "gauge.with.needle",
            title = "System Stats",
            onClick = opener("stats"),
            help = "Show System Stats",
        }),
        footerPill(ctx, {
            key = "cc-footer-extras",
            w = halfW,
            symbol = "puzzlepiece.extension",
            title = "Extras",
            onClick = opener("extras"),
            help = "Show Extras",
        }),
    }
end

-- Now Playing in a module card like Display and Sound (it sat bare between
-- hairlines, its title out of line with theirs): 12 pt padding, a title
-- that opens it with lyrics, 4 pt, and the music widget's own row
-- (media-panel.luau) without lyrics.
local function nowPlayingModule(ctx, outerW: number, nowPlaying)
    local inner = outerW - 24
    local props: { [any]: any } = {
        key = "cc-now-playing",
        w = outerW,
        radius = glass.RADIUS.card,
        pad = 12,
        gap = 4,
        center = false,
        openingTitle(ctx, "Now Playing", inner, "media"),
    }
    for _, row in ipairs(media.rows(ctx, nowPlaying, inner, { lyrics = false, title = false })) do
        props[#props + 1] = row
    end
    return ui.column(floatingModule(ctx, props))
end

-- The Overview's modules, top to bottom: the Now Playing card (above); then the toggles, Display and Sound pills, and
-- System Stats and Extras side by side as compact buttons at the
-- bottom (Extras is here because a Mac without a battery may show no battery
-- tile to reach it from). System Stats opens a detail, not its widget's own
-- popover: with another widget's popover open, a click on the bar's Control
-- Center button would open Control Center again instead of closing it.
local function overviewModules(ctx, outerW: number, nowPlaying)
    local items = {
        heroRow(ctx, outerW),
        nowPlayingModule(ctx, outerW, nowPlaying),
    }
    items[#items + 1] = togglesRow(ctx, outerW)
    items[#items + 1] = displayPill(ctx, outerW)
    items[#items + 1] = soundPill(ctx, outerW)
    items[#items + 1] = footerRow(ctx, outerW)
    return items
end

-- The Overview's height, adapting to whether Now Playing is active so an
-- idle sheet doesn't carry ~100 pt of empty void below Sound (HIG › Popovers:
-- make a popover only big enough to display its contents). Exact sum of the
-- 6 items (hero, the Now Playing card, toggles, Display, Sound, footer row)
-- and the 5 gaps between them. Details keep the same height
-- (deducting their pinned Back header + divider from the scroll viewport) so
-- opening a detail never jumps the sheet.
local IDLE_MEDIA_H = 16
local HEADER_H = 22
local function overviewHeight(hasMedia: boolean): number
    local toggles = PILL_H * 2 + GAP
    local mediaH = if hasMedia then media.ART else IDLE_MEDIA_H
    local nowPlaying = 12 + TITLE_H + 4 + mediaH + 12
    return PILL_H + nowPlaying + toggles + 2 * SLIDER_PILL_H + FOOTER_PILL_H + 5 * GAP
end

-- Whether `node` is a glass.divider hairline box, so detail rows that emit a
-- divider right after their title don't double the pinned header's hairline.
local function isDivider(node: any): boolean
    return type(node) == "table"
        and (node.fill == glass.SEPARATOR or node.fill == glass.LIGHT_SEPARATOR)
        and node.decorative == true
end

-- Splits a detail's rows into its leading Back header and the scrolling body
-- below it, dropping any leading divider that the pinned header replaces.
local function splitPinned(rows: { any }): (any, { any })
    local header = rows[1]
    local start = if isDivider(rows[2]) then 3 else 2
    local body = {}
    for index = start, #rows do
        body[#body + 1] = rows[index]
    end
    return header, body
end

-- The System Stats panel's sections (look.systemStatsPanel), between
-- hairlines. Their feeds are read only here, so OmniWM samples them only
-- while this detail shows.
local STATS_SECTIONS = { "header", "metrics", "network", "battery", "details" }
local function statsRows(ctx, width: number): { any }
    local m = statsModel.read(ctx)
    local rows = {}
    for _, kind in STATS_SECTIONS do
        local section = systemStats.section(ctx, kind, m, width)
        if section then
            if #rows > 0 then
                rows[#rows + 1] = glass.divider(ctx, width)
            end
            rows[#rows + 1] = section
        end
    end
    return rows
end

-- Native macOS 27 Golden Gate Control Center: one smoky Liquid Glass sheet
-- (look.panel, the same as Bluetooth, Wi-Fi and Sound) holding the
-- Overview's module cards, or the detail one of them opened (props.detail)
-- under a pinned Back header. Every view has the Overview's height,
-- top-aligned, and scrolls below the pinned header if taller, so opening a
-- detail never moves the popover.
function controlCenter.panel(ctx, props, panelOpen: number, panelClose: number)
    local outerW: number = props.w or glass.panelOuter(L.panelWidth("control-center"))
    local innerW = outerW - 2 * glass.PANEL_PAD
    local detail: string? = props.detail
    keepAlive(ctx)
    local function sheet(rows, hasMedia: boolean, pinnedHeader: any?)
        local hairline = glass.hairlineFor(ctx)
        local totalH = overviewHeight(hasMedia)
        local content: { [any]: any } = { w = innerW, gap = GAP, center = false }
        for _, row in ipairs(rows) do
            content[#content + 1] = row
        end
        footer.inline(content, hairline, glass.panelSeparator(ctx))
        -- The scrolling body reaches glass.ROW_BLEED into the margin on both
        -- sides, so it doesn't clip a settings row's highlight there.
        local bleed = glass.ROW_BLEED
        local scrollH = if pinnedHeader then totalH - (HEADER_H + GAP + hairline + GAP) else totalH
        local body = {
            key = "cc-body-" .. (detail or "overview"),
            w = innerW + 2 * bleed,
            h = scrollH,
            gap = 0,
            center = false,
            scroll = true,
            ui.row { gap = 0, center = false, ui.box { w = bleed, h = 1 }, ui.column(content) },
        }
        local panelProps: { [any]: any } = {
            w = outerW,
            pad = glass.PANEL_PAD - bleed,
            gap = 0,
            open = panelOpen,
            close = panelClose,
            ui.box { w = 1, h = bleed },
        }
        if pinnedHeader then
            panelProps[#panelProps + 1] = ui.row {
                key = "cc-pinned-header",
                w = innerW + 2 * bleed,
                h = HEADER_H,
                gap = 0,
                center = false,
                ui.box { w = bleed, h = 1 },
                pinnedHeader,
            }
            panelProps[#panelProps + 1] = ui.box { w = 1, h = GAP }
            panelProps[#panelProps + 1] = ui.row {
                key = "cc-pinned-divider",
                w = innerW + 2 * bleed,
                h = hairline,
                gap = 0,
                center = false,
                ui.box { w = bleed, h = 1 },
                glass.divider(ctx, innerW),
            }
            panelProps[#panelProps + 1] = ui.box { w = 1, h = GAP }
        end
        panelProps[#panelProps + 1] = ui.column(body)
        panelProps[#panelProps + 1] = ui.box { w = 1, h = bleed }
        return L.panel(ctx, panelProps)
    end
    if detail == nil then
        local rows = overviewModules(ctx, innerW, props.media)
        return sheet(rows, ctx.state.panelTrack ~= nil)
    end
    local hasMedia = ctx.state.panelTrack ~= nil
    local function back(owner)
        owner.state.overviewDetail = nil
    end
    if detail == "wifi" then
        local header, body = splitPinned(networkPanels.wifiRows(ctx, inlineWifiModel(ctx), innerW, back))
        return sheet(body, hasMedia, header)
    elseif detail == "bluetooth" then
        local header, body = splitPinned(networkPanels.bluetoothRows(ctx, inlineBluetoothModel(ctx), innerW, back))
        return sheet(body, hasMedia, header)
    end
    local header = networkPanels.backHeader("cc-" .. detail .. "-back", back, DETAILS[detail], innerW)
    if detail == "media" then
        local rows = {}
        for _, row in ipairs(media.rows(ctx, props.media, innerW, { title = false })) do
            rows[#rows + 1] = row
        end
        return sheet(rows, ctx.state.panelTrack ~= nil, header)
    end
    if detail == "stats" then
        return sheet(statsRows(ctx, innerW), hasMedia, header)
    end
    local content = props.body
    if
        detail == "sound"
        and type(content) == "table"
        and type(content[1]) == "table"
        and content[1].key == "sound-header"
    then
        -- Lift only audio.content's "Sound" title into the pinned Back header,
        -- keeping soundSliderRow inside the scrolling body.
        table.remove(content[1], 1)
    end
    return sheet({ content }, hasMedia, header)
end

return table.freeze(controlCenter)
