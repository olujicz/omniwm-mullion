-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- macOS 27 Golden Gate controls for Mullion's popovers:
-- * Liquid Glass linear slider (slim accent track + horizontal lozenge thumb
--   that morphs into a Liquid Glass lens while dragged);
-- * Liquid Glass capsule toggle switch (for interactive On/Off controls such
--   as Dark Mode and Night Shift in Control Center);
-- * thumbless Now Playing scrub bar;
-- * the output volume row (mute button, slider, max-volume glyph).
-- Used by media-panel.luau, control-center.luau and lib/audio.luau (through
-- look.slider).

local glass = require("./glass")
-- The finished look (glass.look): lib/look.luau requires this file, so
-- it cannot be required back.
local L = glass.look
local drag = require("./slider-drag")

-- Critically damped spring for external/stepped slider changes (retargets
-- cleanly mid-flight across rapid volume-key or scroll steps without stutter),
-- and a taut bouncy spring for the thumb's Liquid Glass morph on grab/release.
local SLIDER_MOTION = table.freeze({ response = 0.18, bounce = 0 })
local THUMB_MORPH = table.freeze({ response = 0.22, bounce = 0.16 })
local controls = {}

-- The height of a panel's slider row (the Sound and Display sliders): 28 pt
-- matches macOS's default control hit target (and enlarges touch reach without
-- growing the 4/6 pt track or 20x16 thumb).
controls.SLIDER_H = 28

local emptyTrack = glass.emptyTrack

-- macOS 27 Golden Gate Liquid Glass linear slider: slim accent-filled track
-- with a horizontal lozenge thumb that expands and morphs into a translucent
-- Liquid Glass lens while actively dragged (HIG › Materials & Sliders › macOS).
-- The position carrier tracks the pointer 1:1 while dragging (no lag) and
-- springs on external updates, while the visual thumb inside it always springs
-- smoothly between solid white and the inflated Liquid Glass lens.
-- Enlarges only the invisible hit target (touch-on-mac.md).
-- Sizes from the macOS 27 UI Kit (track 4 pt; knob Regular 20x16, Small
-- 18x14, Mini 16x12), and its soft knob shadow: black 12%, blur 6.
function controls.slider(ctx, opts)
    local width: number = opts.w
    local trackH: number = opts.trackH or 4
    -- macOS 27 Over-glass slider: 6 pt unfilled pill track housing a 4 pt
    -- filled accent track nested inside (1 pt rim top, bottom, and leading).
    local unfilledH: number = opts.unfilledH or (trackH + 2)
    local thumbW: number = opts.thumbW or 20
    local thumbH: number = opts.thumbH or 16
    local hitH: number = opts.h or math.max(26, thumbH + 10)
    local level = math.clamp(opts.value or 0, 0, 1)
    local dragging = opts.dragging == true
    local muted = opts.muted == true
    local light = glass.isLight(ctx)
    local hairline = glass.hairlineFor(ctx)
    local keyPrefix = opts.key or "slider"
    local growW = 6
    local activeW = thumbW + growW
    local activeH = thumbH + 5
    local travel = math.max(0, width - thumbW)
    local restX = math.round(travel * level)
    local fillInset = math.max(0, (unfilledH - trackH) / 2)
    local fillW = math.max(trackH, math.round(restX + thumbW / 2) - fillInset)
    local trackAnimate = if dragging then nil else SLIDER_MOTION
    -- Carrier stays centered over restX + thumbW/2 even at 0% and 100%, so
    -- inflating the lens never jumps asymmetrically at the track ends.
    local carrier = ui.stack {
        key = keyPrefix .. ":carrier",
        align = "leading",
        dx = restX - growW / 2,
        w = activeW,
        h = hitH,
        animate = trackAnimate,
        decorative = true,
        -- Solid white lozenge: expands and fades to a soft core while held.
        ui.box {
            key = keyPrefix .. ":thumb-solid",
            w = if dragging then activeW else thumbW,
            h = if dragging then activeH else thumbH,
            radius = (if dragging then activeH else thumbH) / 2,
            fill = if muted then (if light then "#F2F2F2FF" else "#D4D4D4FF") else glass.THUMB,
            border = if light and not dragging then "foreground/0.10" else nil,
            borderWidth = if light and not dragging then hairline else nil,
            opacity = if dragging then 0.16 else 1,
            shadow = if light then "shadow/0.16" else "shadow/0.12",
            shadowRadius = 3,
            shadowOffset = { x = 0, y = 0.5 },
            animate = THUMB_MORPH,
            decorative = true,
        },
        -- Liquid Glass lens: always mounted so material never swaps class;
        -- blooms up from inside the solid thumb on grab and collapses on release.
        -- No manual border: NSGlassEffectView renders its own specular rim.
        ui.box {
            key = keyPrefix .. ":thumb-glass",
            w = activeW,
            h = activeH,
            radius = activeH / 2,
            material = "glass",
            fill = if light then "#FFFFFF32" else "#FFFFFF20",
            shadow = "shadow/0.16",
            shadowRadius = 4,
            opacity = if dragging then 1 else 0,
            scale = if dragging then 1 else 0.78,
            animate = THUMB_MORPH,
            decorative = true,
        },
    }
    return ui.stack {
        key = keyPrefix .. ":root",
        w = width,
        h = hitH,
        ui.box {
            key = keyPrefix .. ":track",
            w = width,
            h = unfilledH,
            radius = unfilledH / 2,
            fill = emptyTrack(ctx),
            decorative = true,
        },
        ui.box {
            key = keyPrefix .. ":fill",
            align = "leading",
            dx = fillInset,
            w = fillW,
            h = trackH,
            radius = trackH / 2,
            fill = if muted then "mutedForeground" else (opts.color or "accent"),
            opacity = if level <= 0.001 then 0 else 1,
            animate = trackAnimate,
            decorative = true,
        },
        carrier,
        ui.slider {
            key = opts.key,
            value = level,
            w = width,
            h = hitH,
            opacity = 0.001,
            help = opts.help,
            onChange = opts.onChange,
        },
    }
end

-- macOS 27 capsule toggle switch, the UI Kit's Small "Over-glass" switch:
-- 44x20 pt track with a 26x16 white knob 2 pt in (Mini 36x16 / 21x13,
-- Regular 54x24 / 32x20: the knob is about 59% of the track). No knob border;
-- the kit's knob shadow is a faint black 5% at blur 36. Used only on controls
-- that actually toggle when clicked.
function controls.toggle(ctx, on: boolean, opts)
    local w: number = (opts and opts.w) or 44
    local h: number = (opts and opts.h) or 20
    local thumbW: number = math.round(w * 0.59)
    local pad: number = if h <= 16 then 1.5 else 2
    local thumbH: number = h - pad * 2
    local dx = if on then (w - thumbW - pad) else pad
    local light = glass.isLight(ctx)
    local hairline = glass.hairlineFor(ctx)
    local trackColor = if on then ((opts and opts.color) or "accent") else emptyTrack(ctx)
    return ui.stack {
        w = w,
        h = h,
        radius = h / 2,
        fill = trackColor,
        animate = glass.GENTLE,
        decorative = true,
        ui.box {
            align = "leading",
            dx = dx,
            w = thumbW,
            h = thumbH,
            radius = thumbH / 2,
            fill = glass.THUMB,
            border = if light then "foreground/0.08" else nil,
            borderWidth = if light then hairline else nil,
            shadow = if light then "shadow/0.08" else "shadow/0.05",
            shadowRadius = 6,
            shadowOffset = { x = 0, y = 3 },
            animate = glass.SPRING,
            decorative = true,
        },
    }
end

-- Thumbless-at-rest macOS 27 Now Playing scrub bar: slim accent-filled track
-- matching native Music/Now Playing; reveals a Liquid Glass handle while dragged.
function controls.scrubBar(ctx, opts)
    local width: number = opts.w
    local trackH: number = opts.trackH or 4
    local hitH: number = opts.h or 20
    local level = math.clamp(opts.value or 0, 0, 1)
    local dragging = opts.dragging == true
    local light = glass.isLight(ctx)
    local keyPrefix = opts.key or "scrub"
    local barH = if dragging then trackH + 1.5 else trackH
    local fillW = math.max(barH, math.round(width * level))
    local animate = if dragging then nil else SLIDER_MOTION
    local knobW, knobH = 16, 11
    local knobX = math.clamp(math.round(width * level - knobW / 2), 0, math.max(0, width - knobW))
    return ui.stack {
        key = keyPrefix .. ":root",
        w = width,
        h = hitH,
        ui.box {
            key = keyPrefix .. ":track",
            w = width,
            h = barH,
            radius = barH / 2,
            fill = emptyTrack(ctx),
            animate = THUMB_MORPH,
            decorative = true,
        },
        ui.box {
            key = keyPrefix .. ":fill",
            align = "leading",
            w = fillW,
            h = barH,
            radius = barH / 2,
            fill = opts.color or "accent",
            opacity = if level <= 0 then 0 else 1,
            animate = animate,
            decorative = true,
        },
        ui.stack {
            key = keyPrefix .. ":carrier",
            align = "leading",
            dx = knobX,
            w = knobW,
            h = knobH,
            animate = animate,
            decorative = true,
            ui.box {
                key = keyPrefix .. ":knob",
                w = knobW,
                h = knobH,
                radius = knobH / 2,
                material = "glass",
                fill = if light then "#FFFFFF40" else "#FFFFFF28",
                shadow = "shadow/0.16",
                shadowRadius = 3,
                opacity = if dragging then 1 else 0,
                scale = if dragging then 1 else 0.72,
                animate = THUMB_MORPH,
                decorative = true,
            },
        },
        ui.slider {
            key = opts.key,
            value = level,
            w = width,
            h = hitH,
            opacity = 0.001,
            help = opts.help,
            onChange = opts.onChange,
        },
    }
end

-- The max-volume glyph dims to this while muted, and bounces once the level
-- reaches FULL_VOLUME.
local MUTED_GLYPH = 0.38
local FULL_VOLUME = 0.995
-- Trailing slot width shared by Sound and Display slider rows: holds the
-- resting max glyph and crossfades in place to a live mono % while dragging.
local TRAILING_W = 28

-- The slider-drag key of the output volume, shared by every volume row so
-- the Sound panel and Control Center follow the same drag.
local VOLUME_DRAG = "volumeDrag"

-- Trailing slot for a slider row: shows the resting max glyph (`symbol`) at
-- rest, and crossfades smoothly in place to a tabular mono percentage while
-- `dragging` is true so precision dragging never shifts the track.
function controls.trailingValue(ctx, opts)
    local key: string = opts.key
    local level = math.clamp(opts.level or 0, 0, 1)
    local dragging = opts.dragging == true
    local muted = opts.muted == true
    local w: number = opts.w or TRAILING_W
    return ui.stack {
        key = key .. "-trail",
        w = w,
        h = 20,
        decorative = true,
        L.glyph {
            key = key .. "-max",
            name = opts.symbol,
            size = opts.size or 13,
            w = 20,
            h = 18,
            color = "secondaryForeground",
            opacity = if dragging then 0 elseif muted then MUTED_GLYPH else 1,
            scale = if dragging then 0.78 else 1,
            animate = glass.GENTLE,
            pulse = if not muted and not dragging and level >= FULL_VOLUME then glass.bounce(key .. "-max") else nil,
        },
        L.text {
            key = key .. "-pct",
            align = "trailing",
            text = ctx.format.percent(level),
            size = 10,
            weight = "semibold",
            style = "mono",
            color = "foreground",
            opacity = if dragging then 1 else 0,
            scale = if dragging then 1 else 0.82,
            animate = glass.GENTLE,
            decorative = true,
        },
    }
end

-- The leading slot of a slider row: a mute button, or a glyph.
controls.LEAD_W = 22
local ROW_GAP = 8

function controls.leadGlyph(symbol: string)
    return ui.stack {
        w = controls.LEAD_W,
        h = controls.LEAD_W,
        L.glyph { name = symbol, size = 14, color = "secondaryForeground" },
    }
end

-- One slider row, for every level in a panel (volume, microphone, display
-- brightness): `lead` in a 22 pt slot, the track, and the max glyph that turns
-- into the live percentage while dragging. slider: controls.slider's props
-- without its width and height; symbol, symbolSize: the max glyph; onScroll:
-- over the track only, so scrolling the panel beside it changes nothing.
function controls.sliderRow(ctx, opts)
    local slider = opts.slider
    slider.w = math.max(60, opts.w - controls.LEAD_W - TRAILING_W - 2 * ROW_GAP)
    slider.h = controls.SLIDER_H
    return ui.row {
        w = opts.w,
        gap = ROW_GAP,
        opts.lead,
        if opts.onScroll
            then ui.row { onScroll = opts.onScroll, controls.slider(ctx, slider) }
            else controls.slider(ctx, slider),
        controls.trailingValue(ctx, {
            key = opts.key,
            symbol = opts.symbol,
            size = opts.symbolSize,
            level = slider.value,
            muted = slider.muted,
            dragging = slider.dragging,
        }),
    }
end

-- The output volume row of the Sound panel and Control Center: a mute button,
-- the live volume slider and a trailing max-volume glyph that dims while muted
-- and bounces at full volume.
function controls.volumeRow(ctx, opts)
    local key: string = opts.key
    local dragKey: string = opts.dragKey or VOLUME_DRAG
    local muted = opts.muted == true
    return controls.sliderRow(ctx, {
        key = key,
        w = opts.w,
        lead = L.muteButton(ctx, muted, opts.mute, glass.circle(controls.LEAD_W, { key = key .. "-mute", size = 13 })),
        symbol = "speaker.wave.3.fill",
        slider = {
            key = key .. "-volume",
            value = drag.level(ctx.state, dragKey, opts.level or 0),
            muted = muted,
            dragging = drag.active(ctx.state, dragKey),
            help = "Output volume",
            onChange = drag.handler(dragKey, drag.setPercent("volume"), true),
        },
    })
end

return table.freeze(controls)
