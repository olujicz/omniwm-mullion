-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
-- Copyright (C) 2026 olujicz
--
-- Modified by olujicz: 2026-12-15 to 2026-12-17.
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
local glass = require("../lib/mullion/glass")
local actions = require("../lib/actions")
local audio = require("../lib/audio")
local media = require("../lib/media")
local controlCenter = require("../lib/mullion/control-center")
local extras = require("../lib/mullion/extras")
local sliderDrag = require("../lib/mullion/slider-drag")

local CONTENT = look.panelWidth("control-center")

-- Each display's slider holds its own drag and released level
-- (lib/mullion/slider-drag.luau), so the thumb stays where it was let go
-- until OmniWM (or Dimmerly) reports the new brightness.
local function brightnessSlider(ctx, display)
    local id = display.id
    local dragKey = controlCenter.brightnessDragKey(id)
    local level = sliderDrag.level(ctx.state, dragKey, display.value / 100)
    local state = ctx.state
    local function apply(value: number)
        controlCenter.setBrightness(state, display, value * 100)
    end
    return ui.row {
        w = CONTENT,
        gap = 8,
        look.glyph { name = "sun.max", w = 18, h = 18, color = "secondaryForeground" },
        look.slider(ctx, {
            key = "display-brightness-" .. id,
            value = level,
            w = CONTENT - 76,
            h = 28,
            dragging = sliderDrag.active(state, dragKey),
            help = display.name .. " brightness",
            onChange = sliderDrag.handler(dragKey, apply),
        }),
        -- Monospaced, so dragging never shifts the row.
        look.text {
            text = ctx.format.percent(level),
            size = 12,
            w = 42,
            reserve = ctx.format.percent(1),
            style = "mono",
            color = "secondaryForeground",
        },
    }
end

local function brightnessSection(ctx, unavailable: string)
    -- OmniWM's displays, plus those Dimmerly sets once connected.
    local displays = controlCenter.brightnessDisplays(ctx)
    local rows = { w = CONTENT, gap = 8, center = false }
    for _, display in displays do
        local control = if display.available
            then brightnessSlider(ctx, display)
            else look.text { text = unavailable, size = 13, color = "secondaryForeground" }
        rows[#rows + 1] = ui.column {
            w = CONTENT,
            gap = 4,
            center = false,
            look.rowTitle { text = display.name, maxWidth = CONTENT },
            control,
        }
    end
    if #displays == 0 then
        rows[#rows + 1] = look.text { text = unavailable, size = 13, color = "secondaryForeground" }
    elseif #displays > 5 then
        rows.h = 240
        rows.scroll = true
    end
    return ui.column { w = CONTENT, gap = 6, center = false, look.sectionLabel("Brightness", CONTENT), ui.column(rows) }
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
    local textW = CONTENT - 48
    sections[#sections + 1] = look.divider(ctx, CONTENT)
    sections[#sections + 1] = ui.column(look.pressable({
        key = "dimmerly-status",
        w = CONTENT,
        pad = 4,
        radius = glass.RADIUS.row,
        center = false,
        hover = if connect then look.hover else nil,
        onClick = connect,
        ui.row {
            w = CONTENT - 8,
            gap = 8,
            look.glyph { name = "sun.max", w = 22, h = 16, color = "secondaryForeground" },
            ui.column {
                grow = 1,
                gap = 2,
                center = false,
                look.rowTitle { text = status.title, maxWidth = textW },
                look.text {
                    text = status.text,
                    size = 11,
                    lines = 3,
                    color = "secondaryForeground",
                    maxWidth = textW,
                },
            },
            if connect
                then look.glyph { name = "chevron.right", w = 10, h = 10, color = "secondaryForeground" }
                else ui.box { w = 10, h = 10 },
        },
    }, 0.98))
    if status.permission then
        sections[#sections + 1] = ui.row(look.pressable({
            key = "dimmerly-permission",
            w = CONTENT,
            pad = 4,
            radius = glass.RADIUS.row,
            gap = 8,
            hover = look.hover,
            onClick = "open-settings",
            look.glyph { name = "gearshape", w = 22, h = 16, color = "secondaryForeground" },
            look.rowTitle { text = "OmniWM Settings…", grow = 1 },
            look.glyph { name = "chevron.right", w = 10, h = 10, color = "secondaryForeground" },
        }, 0.98))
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
    local sections = { w = CONTENT, gap = 8, center = false, brightnessSection(ctx, unavailable) }
    addDimmerly(ctx, sections)
    sections[#sections + 1] = look.divider(ctx, CONTENT)
    sections[#sections + 1] = ui.column(look.pressable({
        key = "displays-night-shift",
        w = CONTENT,
        pad = 4,
        radius = glass.RADIUS.row,
        center = false,
        hover = if available then look.hover else nil,
        help = nightShiftHelp,
        onClick = if not available then nil elseif enabled then "night-shift off" else "night-shift on",
        ui.row {
            w = CONTENT - 8,
            gap = 8,
            look.badge(ctx, if enabled then "sun.horizon.fill" else "sun.horizon", enabled == true),
            look.rowTitle { text = "Night Shift", grow = 1 },
            if available
                then look.toggle(ctx, enabled == true)
                else look.text { text = unavailable, size = 13, color = "secondaryForeground" },
        },
    }, 0.98))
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
        w = CONTENT + 28,
        detail = detail,
        body = if draw then draw(ctx) else nil,
        -- The music widget's model, for Now Playing.
        media = media.model(ctx),
    })
end
