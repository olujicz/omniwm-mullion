--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- The Wi-Fi, Battery & Sound capsule at the bottom of the vertical bar
-- (see look.pill): Wi-Fi, Bluetooth, keyboard layout, batteries, and
-- volume. Settings put each tile in the capsule, behind the
-- More chevron at its start, or nowhere (see PLACES). Transient live states (Now Playing,
-- meeting countdown, CPU/thermal/disk/memory alerts, Keep Awake, Secure Input,
-- window mode) live in the center-lane Live Activity capsule (widgets/mullion-live)
-- so this hardware rail keeps a calm, stable height.
-- Each tile opens its popover directly beside itself; keyboard shortcuts open
-- them with "shell trigger mullion-controls <name>" (see trigger).

-- Timed redraws at most once a minute: see vars.read (lib/mullion/vars.luau).
interval = 60

local look = require("../lib/look")
local glass = require("../lib/mullion/glass")
local gauges = require("../lib/mullion/gauges")
-- OmniWM's own libs, written without types: strict mode would check each
-- use against what their code happens to read.
local audio: any = require("../lib/audio")
local bluetooth: any = require("../lib/bluetooth")
local wifi: any = require("../lib/wifi")
local battery: any = require("../lib/battery")
local menubar = require("../lib/mullion/menubar")
local parts = require("../lib/mullion/parts")
local power = require("../lib/mullion/power")
local scrollHud = require("../lib/mullion/scroll-hud")
local util = require("../lib/mullion/util")
local service = require("../lib/mullion/service")
local demo = require("../lib/mullion/vars").demo
local batteriesPanel = require("../lib/mullion/batteries-panel")
local extras = require("../lib/mullion/extras")

local slot, captioned = util.slot, util.captioned

-- What the volume tile's scroll and right-click do, the end of its tooltip.
local VOLUME_ACTION = "Scroll to change, right-click for outputs"

-- A battery's tooltip: the device, its level, and "charging" when it is.
local function batteryHelp(name: string, level: string, charging: boolean?): string
    return util.fitHelp("", name, " " .. level .. (if charging then ", charging" else ""))
end

-- A volume tile's tooltip: the state (a device's name goes first, cut to
-- fit), then the scroll and right-click action.
local function volumeHelp(state: string, device: string?): string
    local rest = state .. ". " .. VOLUME_ACTION
    if device == nil then
        return rest
    end
    return util.fitHelp("", device, " · " .. rest)
end

-- A tile that opens `panel` (see popout below) next to itself: the click
-- names the panel first, then OmniWM opens this widget's popout anchored at
-- the tile. `settings`, when given, is the command right-click runs (the
-- System Settings pane, as Control Center's tiles do).
local function opens(props: { [any]: any }, panel: string, settings: string?): { [any]: any }
    props.onClick = function(next)
        next.state.panel = panel
    end
    props.popout = true
    props.onRightClick = settings
    return props
end

-- A tile whose right-click opens `panel` as a menu next to itself. The left
-- click only opens the popout, so the right button names the panel as it
-- goes down, before OmniWM opens the popout on its release.
local function menuOnRightClick(props: { [any]: any }, panel: string): { [any]: any }
    props.onRightClick = ui.popout
    props.onPress = function(next, event)
        if event.button == "right" and event.phase == "down" then
            next.state.panel = panel
        end
    end
    return props
end

-- Connectivity (Wi-Fi, Bluetooth) and keyboard layout: top sub-section of
-- the unified System capsule. On a
-- vertical bar each tile is as tall as the battery and volume tiles, so this
-- section's tiles sit as far from the capsule's top as the volume tile does
-- from its bottom.
local function addConnectivityAndInput(ctx: Context, items: { any }, size: number)
    local vertical = look.isVertical(ctx)
    local wifiState = wifi.state(ctx)
    if wifiState and wifiState.ssid and wifiState.help == wifiState.ssid then
        -- The tooltip is the SSID: demo mode's screenshots show a made-up one.
        wifiState = table.clone(wifiState)
        wifiState.help = demo.network(ctx, wifiState.ssid)
    end
    if wifiState then
        items[#items + 1] = slot(
            size,
            look.wifiIcon(ctx, wifiState),
            opens({ key = "wifi", h = size, help = wifiState.help }, "wifi"),
            ctx
        )
    end

    local bluetoothState = bluetooth.state(ctx)
    if bluetoothState then
        items[#items + 1] = slot(
            size,
            look.bluetoothIcon(ctx, bluetoothState),
            opens({ key = "bluetooth", h = size, help = bluetoothState.help }, "bluetooth"),
            ctx
        )
    end

    local layout = ctx.data.inputSource
    if layout and #layout.sources > 1 then
        local short = util.layoutLabels(layout.sources)[layout.id] or layout.short
        -- Calm macOS keycap outline whatever the layout (HIG › Toolbars ›
        -- Actions: avoid heavy filled bezels at rest inside a glass capsule).
        -- A click opens the Input Source menu.
        local chip = look.layoutChip
        local factor = size / chip.base
        local pillH = if vertical then math.round(chip.h * factor) else math.clamp(size - 6, 16, 20)
        -- Never under the 10 pt text floor, the kit's Mini label.
        local scaled = if vertical then math.round(chip.text * factor * 2) / 2 else math.round(pillH * 0.56)
        local fontSize = math.max(10, scaled)
        -- Wide enough for a three-letter layout ("WOR") at that size, up to
        -- the tile's width less 2 pt on the vertical bar.
        local textW = glass.textWidth(ctx, short, fontSize, "semibold") + 6
        local pillW = if vertical
            then math.min(size - 2, math.max(math.round(pillH * 1.24), textW))
            else math.max(24, math.round(pillH * 1.32), textW)
        -- Softer corners and outline, so the keycap weighs no more than the
        -- round symbols beside it.
        local radius = math.min(4, math.round(pillH * 0.28))
        -- On whole pixels at 1x, or its outline smears over two.
        pillW = glass.centred(ctx, pillW, size)
        pillH = glass.centred(ctx, pillH, size)
        -- Never narrower than the round tiles beside it on a horizontal bar.
        local tileW = if vertical then nil else math.max(size, pillW + 4)
        items[#items + 1] = slot(
            size,
            ui.stack {
                w = pillW,
                h = pillH,
                radius = radius,
                border = "foreground/0.28",
                borderWidth = 1,
                -- Optical centring: the font leaves room after the last
                -- letter and capitals sit low in the line, so the label
                -- read left of and below the keycap's centre.
                ui.text {
                    key = "layout-label",
                    fontSmoothing = glass.fontSmoothing(ctx),
                    text = short,
                    size = fontSize,
                    weight = "semibold",
                    style = "rounded",
                    color = glass.idleSymbol(ctx),
                    maxWidth = pillW - 2,
                    dx = 0.5,
                    dy = -0.5,
                },
            },
            opens({ key = "layout", w = tileW, h = size, help = layout.name }, "layout"),
            ctx
        )
    end
end

-- watchOS circular battery complication for the vertical bar: a closed ring
-- filled to the charge around the device's symbol (a bolt while charging), no
-- numeral (the tooltip and the Batteries panel give the level). Keeps resting
-- charge monochrome on Liquid Glass and tints only for charging or low levels.
-- `settings` is the tile's right-click command: Battery settings for the
-- Mac's own battery, none for a peripheral's.
local function batteryGaugeTile(
    ctx: Context,
    size: number,
    opts: {
        key: string,
        level: number,
        charging: boolean?,
        symbol: string,
        help: string,
        settings: string?,
    }
)
    -- A step under the meeting countdown's ring, which holds a number: at
    -- that size it outweighed the symbols beside it.
    -- 4 pt at 1x: there the ring snaps to whole pixels, and 2 pt less snapped
    -- back to the old size.
    local step = if glass.displayScale(ctx) < 2 then 4 else 2
    local ringSize = math.max(20, gauges.compactRingSize(size) - step)
    local tint = power.tint(opts.level, opts.charging)
    local ringColor = tint or glass.idleSymbol(ctx)
    local props = opens({ key = opts.key, h = size, help = opts.help }, "batteries", opts.settings)
    local ring = gauges.closed(ctx, {
        key = opts.key,
        size = ringSize,
        fraction = opts.level / 100,
        color = ringColor,
        center = look.barGlyph(ctx, {
            name = if opts.charging then "bolt.fill" else opts.symbol,
            size = math.max(10, math.round(ringSize * 0.50)),
            color = ringColor,
        }),
    })
    return slot(size, ring, props, ctx)
end

-- A battery tile that opens the Batteries panel: the ring on a vertical bar,
-- the symbol over the level on a horizontal one. `barSymbol` replaces the
-- level's own symbol there (the Mac's shows the plug).
local function batteryTile(
    ctx: Context,
    size: number,
    glyph: number,
    opts: {
        key: string,
        level: number,
        charging: boolean?,
        symbol: string,
        help: string,
        settings: string?,
        barSymbol: string?,
    }
)
    if look.isVertical(ctx) then
        return batteryGaugeTile(ctx, size, opts)
    end
    return captioned(
        ctx,
        size,
        glyph,
        opts.barSymbol or look.batterySymbol(opts.level, opts.charging),
        ctx.format.percent(opts.level / 100),
        power.tint(opts.level, opts.charging),
        opens({ key = opts.key, help = opts.help }, "batteries", opts.settings)
    )
end

-- Batteries: the Mac's own, or the lowest connected device on a Mac without
-- one; low keyboards and mice add an alert tile. Low tiles go in `urgent`.
local function addBatteries(ctx: Context, items: { any }, size: number, glyph: number, urgent: { [string]: boolean })
    local mac = battery.state(ctx)
    local others = power.devices(ctx)
    local shownDevice = nil
    if mac then
        items[#items + 1] = batteryTile(ctx, size, glyph, {
            key = "battery",
            level = mac.level,
            charging = mac.charging,
            symbol = "laptopcomputer",
            help = batteryHelp("Battery", mac.percent, mac.charging),
            settings = "battery settings",
            barSymbol = mac.symbol,
        })
    elseif others[1] then
        shownDevice = others[1]
        items[#items + 1] = batteryTile(ctx, size, glyph, {
            key = "battery",
            level = shownDevice.level,
            charging = shownDevice.charging,
            symbol = shownDevice.symbol,
            help = batteryHelp(
                demo.device(ctx, shownDevice.name),
                ctx.format.percent(shownDevice.level / 100),
                shownDevice.charging
            ),
        })
    end
    local main = mac or shownDevice
    if main and main.level <= power.LOW and not main.charging then
        urgent.battery = true
    end
    -- Tiles are keyed by the device's id when it has one, else by its name,
    -- with a count for a second device of the same name, so two devices
    -- named alike get a tile each.
    local nameCount = {}
    for _, device in others do
        if device ~= shownDevice and device.level <= power.LOW and not device.charging then
            local id = (device :: any).id
            if type(id) ~= "string" then
                nameCount[device.name] = (nameCount[device.name] or 0) + 1
                id = if nameCount[device.name] > 1 then device.name .. "#" .. nameCount[device.name] else device.name
            end
            urgent["battery-low-" .. id] = true
            items[#items + 1] = batteryTile(ctx, size, glyph, {
                key = "battery-low-" .. id,
                level = device.level,
                charging = device.charging,
                symbol = device.symbol,
                help = batteryHelp(
                    demo.device(ctx, device.name),
                    ctx.format.percent(device.level / 100),
                    device.charging
                ),
            })
        end
    end
end

-- Volume: scroll changes it (briefly showing the level as a number in the
-- tile for ~1.2 s so continuous scroll steps read clearly without opening
-- the popover), click opens the sound panel, middle-click mutes or unmutes,
-- right-click opens the Sound menu.
-- Shows the volume only: Bluetooth headphones show their own symbol, and
-- their charge is in Batteries (and a low-battery tile). Every state is one
-- slot under key = "volume", so the tile is never rebuilt; other outputs use
-- the layered vector speaker so waves ripple smoothly across levels.
local function addVolume(ctx: Context, items: { any }, size: number, glyph: number, output: any, volume: any)
    local volumeProps = menuOnRightClick(
        audio.volumeControls({ key = "volume", help = volumeHelp("Volume") }, true, "volumeHud"),
        "outputs"
    )
    if look.isVertical(ctx) then
        volumeProps.h = size
    end
    local volumeGlyph = glass.centred(ctx, glyph * look.volumeGlyph, size)
    local isBluetooth = output ~= nil and output.transport == "bluetooth"
    local outputName = if isBluetooth then demo.device(ctx, output.name) else nil
    local icon
    if scrollHud.active(ctx.state, "volumeHud") and not volume.muted then
        local rounded = math.round(scrollHud.shown(ctx.state, "volumeHud", volume.volume))
        volumeProps.help = volumeHelp("Volume " .. ctx.format.percent(rounded / 100))
        -- Sized so "100" fits the tile (kit floor 10 pt). A hidden "100"
        -- holds the width, so the tile never resizes, and the number is
        -- centred over it: `reserve` alone draws a shorter one from the
        -- left of the reserved width.
        local hudSize = math.max(10, math.min(math.round(size * 0.36), math.floor((size - 2) / 1.8)))
        icon = ui.stack {
            key = "volume-hud",
            decorative = true,
            ui.text { text = "100", size = hudSize, weight = "semibold", style = "rounded", opacity = 0 },
            ui.text {
                text = tostring(rounded),
                fontSmoothing = glass.fontSmoothing(ctx),
                size = hudSize,
                weight = "semibold",
                style = "rounded",
                color = if rounded == 0 then "secondaryForeground" else glass.idleSymbol(ctx),
            },
        }
    elseif volume.muted then
        volumeProps.help = volumeHelp("Muted", outputName)
        look.statusProps(volumeProps, "error", "muted", ctx)
        icon = look.speakerIcon(0, true, volumeGlyph, glass.idleSymbol(ctx), look.statusInk("error", ctx), ctx)
    elseif isBluetooth then
        volumeProps.help = volumeHelp(if volume.percent then ("Volume " .. volume.percent) else "Volume", outputName)
        icon = look.barGlyph(ctx, {
            key = "bt-volume-glyph",
            name = (audio.HEADPHONES :: any)[output.kind] or "headphones",
            size = volumeGlyph,
            color = glass.idleSymbol(ctx),
            pulse = look.mutePulse(false, "bt-volume"),
        })
    else
        volumeProps.help = volumeHelp(if volume.percent then ("Volume " .. volume.percent) else "Volume")
        icon = look.speakerIcon(volume.volume, false, volumeGlyph, glass.idleSymbol(ctx), "secondaryForeground", ctx)
    end
    items[#items + 1] = slot(size, icon, volumeProps, ctx)
end

-- Where each tile group sits (settings.luau): "show" in the capsule,
-- "more" behind the More chevron, "hide" nowhere; each group's default.
-- Batteries are the Mac's tile and the low-device tiles. Bluetooth waits
-- behind More: it is needed less often.
local PLACES: { [string]: string } = table.freeze({
    wifi = "show",
    bluetooth = "more",
    layout = "show",
    batteries = "show",
    volume = "show",
}) :: any

-- Tiles the macOS menu bar can show too (lib/mullion/menubar.luau): on
-- "show" they wait behind More while it does, so no icon shows twice.
local IN_MENU_BAR: { [string]: boolean } = table.freeze({ wifi = true, bluetooth = true }) :: any

local function groupOf(key: any): string?
    if type(key) ~= "string" then
        return nil
    end
    if key == "battery" or string.sub(key, 1, 12) == "battery-low-" then
        return "batteries"
    end
    return key
end

-- Where tiles of `group` sit now: "show", "more" or "hide".
local function place(ctx: Context, group: string): string
    local default = PLACES[group]
    local choice = util.setting(ctx, group, default)
    if choice ~= "show" and choice ~= "more" and choice ~= "hide" then
        choice = default
    end
    if choice == "show" and IN_MENU_BAR[group] and menubar.inMenuBar(ctx, group) then
        return "more"
    end
    return choice
end

-- Whether Wi-Fi is off or not connected while nothing else (Ethernet)
-- connects the Mac: its tile then comes out from behind More.
local function wifiDown(ctx: Context): boolean
    local on = ctx.select("wifi", "power")
    if on == nil or (on and ctx.select("wifi", "connected")) then
        return false
    end
    local link = ctx.select("connection", "kind")
    return link == nil or link == "wifi" or link == "none"
end

-- Takes the tiles of `items` set to "hide" out, and moves those behind the
-- More chevron into `hidden`, unless `urgent` names them: a tile that
-- needs attention comes out. Returns how many tiles are left.
local function sortMore(ctx: Context, items: { any }, hidden: { any }, urgent: { [string]: boolean }): number
    local kept = 0
    -- Only the tiles: the list's own fields (gap, center) are no tiles.
    for _, item in ipairs(table.clone(items)) do
        local key = type(item) == "table" and item.key
        local group = groupOf(key)
        local where = if group and PLACES[group] then place(ctx, group) else "show"
        if where == "more" and urgent[key :: any] then
            where = "show"
        end
        if where == "more" then
            hidden[#hidden + 1] = item
        end
        if where ~= "show" then
            table.remove(items, kept + 1)
            continue
        end
        kept += 1
    end
    return kept
end

-- What the More chevron's tooltip names for each group behind it.
local NAMES: { [string]: string } = table.freeze({
    wifi = "Wi-Fi",
    bluetooth = "Bluetooth",
    layout = "keyboard layout",
    batteries = "batteries",
    volume = "volume",
}) :: any

-- "Wi-Fi", "Wi-Fi and volume", "Wi-Fi, Bluetooth and volume": the groups of
-- the tiles in `hidden`, once each, in the capsule's order.
local function hiddenNames(hidden: { any }): string
    local names, seen = {}, {}
    for _, item in hidden do
        local group = groupOf(item.key)
        if group and not seen[group] then
            seen[group] = true
            names[#names + 1] = NAMES[group] or group
        end
    end
    if #names == 1 then
        return names[1]
    end
    return table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names]
end

-- Showing or hiding the tiles behind More: they grow in and fade out, and
-- the glass and the other tiles spring to the new layout. OmniWM keeps a
-- resizing widget anchored in its slot (52bd16da0), so the capsule's far
-- end stays put.
local function presence(hidden: { any })
    for _, item in hidden do
        glass.presence(item)
    end
end

-- The More chevron: a short tile that shows or hides the tiles behind it.
-- The capsule sits at the bar's far end and grows towards its start, and
-- the chevron never moves: the tiles open beyond it, so it stays under the
-- pointer and parts them from the rest like a divider. It points the way
-- they open (up, left on a horizontal bar) while hidden, and the way they
-- fold back (down, right) while shown.
-- Light glass washes a fainter ink out next to the other glyphs.
local MORE_INK = table.freeze({ light = "foreground/0.72", dark = "foreground/0.62" })

-- After a click on More, OmniWM hit-tests the pointer where it was in the
-- capsule's old layout until the mouse moves. It ends the chevron's hover and
-- starts one on the tile now at that place, though the pointer is still on the
-- chevron. state.moreHeld follows this:
--   true     clicked, no hover event yet
--   "stale"  the chevron's hover ended; nothing else is hovered
--   "other"  another tile got the hover
--   "moved"  the mouse moved on the chevron, so its next end is real
-- OmniWM sends that end and the tile's start together: a start within TOGETHER
-- of the end leaves the pointer on the chevron. Any other start sooner than
-- SETTLE after the click may be a real move or the capsule still resizing, so
-- the timer lets go unless the chevron is hovered again first.
local SETTLE = 0.5
local TOGETHER = 0.05

local function letGo(state: any)
    state.moreHover = nil
    state.moreHeld = nil
end

-- With nothing hovered, no event tells when the pointer leaves: let go soon.
local function letGoSoon(state: any)
    state.moreHeld = "stale"
    service.rearm(state, "moreTimer", SETTLE, function()
        if state.moreHeld == "stale" then
            letGo(state)
        end
    end)
end

-- Another tile's hover while the chevron holds its own.
local function otherHover(next: any, event: any)
    local state = next.state
    local held = state.moreHeld
    if event.phase == "began" and (held == true or held == "stale") then
        if os.clock() - (state.moreClicked or 0) > SETTLE then
            letGo(state)
        elseif held == true or os.clock() - (state.moreEnded or 0) < TOGETHER then
            state.moreHeld = "other"
        end
    elseif event.phase == "ended" and held == "other" then
        letGoSoon(state)
    end
end

local function moreTile(ctx: Context, size: number, glyph: number, expanded: boolean, hidden: { any }, alone: boolean)
    local vertical = look.isVertical(ctx)
    local name = if vertical
        then (if expanded then "chevron.compact.down" else "chevron.compact.up")
        else (if expanded then "chevron.compact.right" else "chevron.compact.left")
    -- At least macOS's 20 pt minimum hit target.
    local short = math.max(20, math.round(size * 0.6))
    -- Closed at a vertical capsule's rounded end, the glyph sits 2 pt lower,
    -- in from the curve (a lone round orb stays centred). Its quieter ink says
    -- chrome, not a control of its own. A plate outweighed so small a glyph,
    -- open or on hover: on hover the chevron brightens and steps 1 pt the way it points,
    -- as Control Center's disclosures do.
    local hovered = ctx.state.moreHover == true
    local step = if hovered then (if expanded then 1 else -1) else 0
    local nudge = (if expanded or alone then 0 else 2) + step
    local ink = if hovered then "foreground" elseif glass.isLight(ctx) then MORE_INK.light else MORE_INK.dark
    return slot(
        size,
        look.barGlyph(ctx, {
            name = name,
            size = glass.centred(ctx, glyph * 0.8, size),
            color = ink,
            animate = glass.GENTLE,
            dx = if not vertical and step ~= 0 then step else nil,
            dy = if vertical and nudge ~= 0 then nudge else nil,
        }),
        {
            key = "more",
            hover = false,
            onHover = function(next: any, event: any)
                -- The first end after a click is OmniWM's own (see moreHeld).
                if event.phase == "began" then
                    next.state.moreHover = true
                    if next.state.moreHeld then
                        next.state.moreHeld = "moved"
                    end
                elseif event.phase == "ended" then
                    if next.state.moreHeld == true then
                        next.state.moreEnded = os.clock()
                        letGoSoon(next.state)
                    else
                        letGo(next.state)
                    end
                end
            end,
            w = if vertical then nil else short,
            h = if vertical then short else nil,
            help = (if expanded then "Hide " else "Show ") .. hiddenNames(hidden),
            onClick = function(next: any)
                next.state.more = not next.state.more
                next.state.moreMoved = true
                next.state.moreHeld = true
                next.state.moreClicked = os.clock()
            end,
        },
        ctx
    )
end

function render(ctx: Context)
    local size = look.pillWidth(ctx)
    local glyph = look.controlGlyph * look.scale(ctx)
    local expanded = ctx.state.more == true
    -- On a vertical bar the tiles are full circles that touch: only one lights
    -- up at a time, and a gap would spread the symbols out.
    local items = { gap = if look.isVertical(ctx) then 0 else 2, center = true }
    local hidden = {}
    local urgent: { [string]: boolean } = { wifi = wifiDown(ctx) }

    addConnectivityAndInput(ctx, items, size)
    local topCount = sortMore(ctx, items, hidden, urgent)

    local bottom = {}
    local output = util.defaultOutput(ctx)
    local volume = audio.state(ctx)
    addBatteries(ctx, bottom, size, glyph, urgent)
    addVolume(ctx, bottom, size, glyph, output, volume)
    sortMore(ctx, bottom, hidden, urgent)
    table.move(bottom, 1, #bottom, #items + 1, items)

    util.insertDivider(ctx, items, topCount, size, "controls-divider")
    -- Nothing behind the chevron: it forgets it was open, so a tile that
    -- goes back behind it later stays tucked away.
    if #hidden == 0 and ctx.state.more then
        ctx.state.more = nil
        expanded = false
    end
    local alone = #items == 0
    local moved = ctx.state.moreMoved == true
    if moved then
        ctx.state.moreMoved = nil
    end

    -- Behind the chevron, the tiles open before it (above, on a vertical
    -- bar), so it keeps its place.
    if #hidden > 0 then
        table.insert(items, 1, moreTile(ctx, size, glyph, expanded, hidden, alone))
        if expanded then
            table.move(items, 1, #items, #hidden + 1)
            table.move(hidden, 1, #hidden, 1, items)
        end
    end
    -- The chevron alone: a round orb, not a sliver, open or closed, so it
    -- keeps its size under the pointer.
    if alone and #hidden > 0 then
        local chevron = items[if expanded then #hidden + 1 else 1]
        chevron.w, chevron.h, chevron.radius = size, size, size / 2
    end
    if #items == 0 then
        return ui.box { w = 0, h = 0 }
    end
    if moved then
        presence(hidden)
    end
    -- The tile that took the chevron's place would light up under a pointer
    -- still on the chevron (see moreHeld), so the others go without hover
    -- until the pointer has left it.
    if ctx.state.moreHeld then
        for _, item in ipairs(items) do
            -- Only the tiles with a hover: OmniWM refuses a handler on the
            -- decorative divider, and the whole widget with it.
            if type(item) == "table" and item.key ~= "more" and item.hover then
                item.hover = nil
                item.onHover = otherHover
            end
        end
    end
    return util.pill(items, size, ctx)
end

-- Clicking the keyboard layout keycap opens a macOS 27 Input Source
-- menu (parts.menu) with solid keycap badges and a checkmark on the active
-- layout.
local function layoutMenu(ctx: Context): Element?
    local layout = ctx.data.inputSource
    if not layout or #layout.sources == 0 then
        return nil
    end
    local light = glass.isLight(ctx)
    local keyFill = if light then "foreground" else "#FFFFFFFF"
    local keyInk = if light then "background" else "#000000E6"
    local labels = util.layoutLabels(layout.sources)
    local items = {}
    for _, entry in layout.sources do
        local hovered = ctx.state.menuHover == entry.id
        items[#items + 1] = {
            key = entry.id,
            title = entry.name,
            checked = entry.id == layout.id,
            onClick = "input-source select " .. entry.id,
            iconW = 28,
            icon = ui.stack {
                w = 28,
                h = 16,
                radius = 4,
                fill = if hovered then "#FFFFFFFF" else keyFill,
                ui.text {
                    text = labels[entry.id],
                    size = 10,
                    weight = "bold",
                    maxWidth = 26,
                    color = if hovered and light then "accent" elseif hovered then "#000000E6" else keyInk,
                },
            },
        }
    end
    return parts.menu(ctx, items)
end

-- Right-clicking the volume tile opens the Sound menu, as the macOS menu
-- bar's: the outputs with a checkmark on the current one, then Sound
-- Settings.
local function outputMenu(ctx: Context): Element?
    local m = audio.model(ctx)
    if #m.outputs == 0 then
        return nil
    end
    local items: { any } = {}
    for _, output in m.outputs do
        items[#items + 1] = {
            key = "output:" .. output.select,
            title = output.name,
            checked = output.default,
            symbol = output.symbol,
            onClick = output.select,
        }
    end
    items[#items + 1] = "separator"
    items[#items + 1] = {
        key = "sound-settings",
        title = "Sound Settings…",
        checked = false,
        onClick = audio.openSoundSettings,
    }
    return parts.menu(ctx, items)
end

local panelDrew, togglePanel = util.panelToggle("controls-panel", "shell toggle mullion-controls")

-- The panel the last tile clicked asked for, anchored directly next to it.
-- A bare "shell toggle mullion-controls" (no tile clicked yet) opens Sound, and so
-- do the Outputs and Input Source menus while they have no entries: a nil
-- popout fails the whole widget, and OmniWM then draws a warning beside the
-- capsule that pushes it off the bar.
local function soundPanel(ctx: Context)
    return look.panel(ctx, { w = look.panelOuter(look.width), audio.content(ctx, nil, audio.model(ctx)) })
end

function popout(ctx: Context)
    local panel = ctx.state.panel or "volume"
    panelDrew(panel)
    if panel == "wifi" then
        return wifi.popout(ctx)
    elseif panel == "bluetooth" then
        return bluetooth.popout(ctx)
    elseif panel == "batteries" then
        return batteriesPanel.panel(ctx)
    elseif panel == "extras" then
        return extras.panel(ctx)
    elseif panel == "layout" then
        return layoutMenu(ctx) or soundPanel(ctx)
    elseif panel == "outputs" then
        return outputMenu(ctx) or soundPanel(ctx)
    end
    return soundPanel(ctx)
end

-- "omniwmctl shell trigger mullion-controls <name>" (styles/mullion/README.md).
local TRIGGER_PANELS: { [string]: boolean } = table.freeze({
    wifi = true,
    bluetooth = true,
    batteries = true,
    volume = true,
    extras = true,
}) :: any

function trigger(ctx: Context, event: any)
    if event.source == "host" then
        return
    end
    if event.name == "mic-mute" then
        if util.once("mic-mute", 0.5) then
            omniwm.run("microphone mute")
        end
    elseif event.name == "more" then
        ctx.state.more = not ctx.state.more
        ctx.state.moreMoved = true
    elseif TRIGGER_PANELS[event.name] then
        togglePanel(ctx, event.name, event.name)
    end
end
