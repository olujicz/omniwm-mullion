-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
-- Copyright (C) 2026 olujicz
--
-- Modified by olujicz: 2026-12-15 to 2026-12-26.
-- OmniWM's Default Control Center widget as one page without tabs, as on
-- macOS: the Overview, from which Sound, Now Playing, Displays, Wi-Fi,
-- Bluetooth, System Stats and Extras open in place with a Back button
-- (ctx.state.overviewDetail, lib/mullion/control-center.luau). Displays
-- lists every display's brightness: OmniWM's own, and external monitors
-- through Dimmerly's Local Control once the user connects it there
-- (lib/mullion/dimmerly.luau). The helper's Control Center tile choice
-- decides whether it shows (lib/mullion/menubar.luau).

-- Timed redraws at most once a minute: see vars.read (lib/mullion/vars.luau).
-- The open sheet redraws every second anyway (keepAlive in control-center.luau).
interval = 60

local look = require("../lib/look")
local actions = require("../lib/actions")
local audio = require("../lib/audio")
local glass = require("../lib/mullion/glass")
local media = require("../lib/media")
local controlCenter = require("../lib/mullion/control-center")
local extras = require("../lib/mullion/extras")
local sliderDrag = require("../lib/mullion/slider-drag")

local CONTENT = look.panelWidth("control-center")
-- What a row's chevron and the gap before it take from its name.
local CHEVRON_ROOM = 22

-- Each display's slider holds its own drag and released level
-- (lib/mullion/slider-drag.luau), so the thumb stays where it was let go
-- until OmniWM (or Dimmerly) reports the new brightness.
local function brightnessSlider(ctx, display)
    local id = display.id
    local dragKey = controlCenter.brightnessDragKey(id)
    local level = sliderDrag.level(ctx.state, dragKey, display.value / 100)
    local state = ctx.state
    local function apply(value: number)
        controlCenter.dragBrightness(state, display, value)
    end
    return look.sliderRow(ctx, {
        key = "display-" .. id,
        w = CONTENT,
        lead = look.leadGlyph("sun.min"),
        symbol = "sun.max",
        slider = {
            key = "display-brightness-" .. id,
            value = level,
            dragging = sliderDrag.active(state, dragKey),
            help = display.name .. " brightness",
            onChange = sliderDrag.handler(dragKey, apply),
        },
    })
end

local function brightnessSection(ctx, unavailable: string)
    -- OmniWM's displays, plus those Dimmerly sets once connected.
    local displays = controlCenter.brightnessDisplays(ctx)
    local rows = { w = CONTENT, gap = glass.PANEL_GAP, center = false }
    for _, display in displays do
        local control = if display.available then brightnessSlider(ctx, display) else look.note(unavailable, CONTENT)
        rows[#rows + 1] = ui.column {
            w = CONTENT,
            gap = glass.CONTROL_GAP,
            center = false,
            look.rowTitle { text = display.name, maxWidth = CONTENT },
            control,
        }
    end
    if #displays == 0 then
        rows[#rows + 1] = look.note(unavailable, CONTENT)
    elseif #displays > 5 then
        rows.h = 240
        rows.scroll = true
    end
    return ui.column {
        w = CONTENT,
        gap = glass.CONTROL_GAP,
        center = false,
        look.sectionLabel("Brightness", CONTENT),
        ui.column(rows),
    }
end

-- Adds Dimmerly connection rows to `sections`: what is going on, and a
-- click that asks Dimmerly for approval when that is what is missing. While
-- OmniWM doesn't let Control Center connect to 127.0.0.1, one more row
-- opens its Settings. Nothing when every display can be set.
local function addDimmerly(ctx, sections)
    local status = controlCenter.dimmerlyStatus(ctx)
    if not status then
        return
    end
    local connect = if status.connect then controlCenter.connectDimmerly else nil
    sections[#sections + 1] = look.divider(ctx, CONTENT)
    sections[#sections + 1] = look.listRow(ctx, {
        key = "dimmerly-status",
        w = CONTENT,
        badge = look.badge(ctx, "sun.max", false),
        title = status.title,
        subtitle = status.text,
        subtitleLines = 3,
        onClick = connect,
        trailing = if connect then { look.chevron() } else nil,
        reserve = if connect then CHEVRON_ROOM else 0,
    })
    if status.permission then
        sections[#sections + 1] = look.listRow(ctx, {
            key = "dimmerly-permission",
            w = CONTENT,
            badge = look.badge(ctx, "gearshape", false),
            title = "OmniWM Settings…",
            onClick = "open-settings",
            trailing = { look.chevron() },
            reserve = CHEVRON_ROOM,
        })
    end
end

-- Unified hairline-divided Displays detail matching Sound, Wi-Fi and Bluetooth.
local function displays(ctx)
    local unavailable = "Unavailable"
    local nightShift = ctx.data.nightShift
    local available = nightShift and nightShift.available
    local enabled = available and nightShift.enabled
    local nightShiftHelp = if not available
        then "Night Shift: Unavailable"
        elseif enabled then "Turn off Night Shift"
        else "Turn on Night Shift"
    local sections = { w = CONTENT, gap = glass.PANEL_GAP, center = false, brightnessSection(ctx, unavailable) }
    addDimmerly(ctx, sections)
    sections[#sections + 1] = look.divider(ctx, CONTENT)
    sections[#sections + 1] = look.listRow(ctx, {
        key = "displays-night-shift",
        w = CONTENT,
        badge = look.badge(ctx, if enabled then "sun.horizon.fill" else "sun.horizon", enabled == true),
        title = "Night Shift",
        help = nightShiftHelp,
        onClick = if not available then nil elseif enabled then "night-shift off" else "night-shift on",
        trailing = { if available then look.toggle(ctx, enabled == true) else look.note(unavailable) },
        reserve = 84,
    })
    sections[#sections + 1] = actions.row("display", "Displays Settings…", "brightness settings", CONTENT)
    return ui.column(sections)
end

-- The details drawn here. The glass sheet draws the Overview, Wi-Fi,
-- Bluetooth, Now Playing and System Stats itself
-- (lib/mullion/control-center.luau) from its own models.
local DETAILS = {
    sound = function(ctx)
        return audio.content(ctx, CONTENT)
    end,
    displays = displays,
    extras = function(ctx)
        return extras.content(ctx, CONTENT, controlCenter.brightnessDisplays(ctx))
    end,
}

function render(ctx: Context)
    -- OmniWM keeps networkHistory only while a widget reads it, so System
    -- Stats' network graph would start empty each time it opens. Reading a
    -- path that is never there keeps the history running (at the shell's
    -- sampling rate) without redrawing the button when it changes.
    ctx.select("networkHistory", "kept")
    local button = look.controlCenterBar(ctx, { symbol = "switch.2" })
    button.onClick = ui.popout
    button.onPress = controlCenter.reset
    button.help = "Open Control Center"
    return button
end

function popout(ctx: Context)
    local detail = controlCenter.detail(ctx.state)
    local draw = if detail then DETAILS[detail] else nil
    return look.controlCenterPanel(ctx, {
        w = look.panelOuter(CONTENT),
        detail = detail,
        body = if draw then draw(ctx) else nil,
        -- The music widget's model, for Now Playing.
        media = media.model(ctx),
    })
end
