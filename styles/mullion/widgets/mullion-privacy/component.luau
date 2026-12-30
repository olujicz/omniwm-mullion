--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- The privacy indicators (see component.manifest.luau): one tile in the center
-- lane while an app uses any of them. It shows the microphone, or else the
-- first one in use, and a colored dot under it for the others: a call with
-- camera and recording takes the room of one symbol. The option `separate`
-- gives each its own tile instead, in one pill.
-- Camera: a green camera, like macOS. Microphone: orange when live, red
-- slashed when muted; click toggles the mute of the default input device
-- through OmniWM's own microphone control; right-click opens the Input tab
-- of Sound settings. Screen and system audio recording are purple, location
-- is blue. The tooltips name the apps.
--
-- OmniWM 0.9.7 reports only the microphone and the camera, without apps. Later
-- builds add the rest, and `recent`: a use shorter than two seconds, which
-- stays there until those are over.

local look = require("../lib/look")
local util = require("../lib/mullion/util")
local audio = require("../lib/audio")
local glass = require("../lib/mullion/glass")

-- macOS's purple and blue, darker in Light Mode for the white symbol on them.
local PURPLE = table.freeze({ light = "#8944AB", dark = "#BF5AF2" })
local BLUE = table.freeze({ light = "#0040DD", dark = "#409CFF" })

-- The indicators that only show, after the camera and the microphone.
local OTHERS = table.freeze({
    table.freeze({
        key = "screenRecording",
        name = "Screen recording",
        symbol = "rectangle.inset.filled.badge.record",
        color = PURPLE,
    }),
    table.freeze({ key = "systemAudio", name = "System audio recording", symbol = "waveform", color = PURPLE }),
    table.freeze({ key = "location", name = "Location", symbol = "location.fill", color = BLUE }),
})

-- Whether the indicator `key` is on or was a moment ago, and its tooltip:
-- "Camera in use: Zoom".
local function usage(ctx: Context, key: string, name: string): (boolean, string)
    local on = ctx.select("privacy", key) == true
    local recent = ctx.select("privacy", "recent", key)
    local apps = if on then ctx.select("privacy", "apps", key) else recent
    local help = name .. (if on then " in use" else " just used")
    if apps and #apps > 0 then
        help ..= ": " .. table.concat(apps, ", ")
    end
    return on or recent ~= nil, help
end

-- The dots under the combined tile's symbol, before the bar scale.
local DOT, DOT_GAP = 4, 2

type Indicator = {
    key: string,
    symbol: string,
    glyph: number,
    -- A role or "#RRGGBB", and the kind of its fill (look.statusFill).
    color: string,
    kind: string,
    help: string,
    muted: boolean?,
    canMute: boolean?,
}

-- One dot per color among `others`: screen and system audio recording share
-- purple, as in macOS. White rims part them from Light Mode's solid discs.
local function dots(ctx: Context, others: { Indicator })
    local scale = look.scale(ctx)
    local row: { [any]: any } = { key = "dots", gap = DOT_GAP * scale, center = true, decorative = true }
    local seen = {}
    for _, other in others do
        if not seen[other.color] then
            seen[other.color] = true
            row[#row + 1] = ui.box {
                key = other.key,
                w = DOT * scale,
                h = DOT * scale,
                radius = DOT * scale / 2,
                fill = other.color,
                border = if glass.isLight(ctx) then "#FFFFFF" else nil,
                borderWidth = if glass.isLight(ctx) then 1 else nil,
            }
        end
    end
    return ui.row(row)
end

-- The tile of `shown`, with the dots of `others`. Only the microphone's
-- answers clicks.
local function tile(ctx: Context, size: number, shown: Indicator, others: { Indicator })
    local help = shown.help
    for _, other in others do
        help ..= "\n" .. other.help
    end
    local props: { [any]: any } = { key = shown.key, h = size, help = help }
    if shown.key == "mic" then
        props = {
            key = "mic",
            h = size,
            help = help,
            onClick = if shown.canMute then "microphone mute" else nil,
            onRightClick = audio.openInputSettings,
        }
    end
    if shown.canMute then
        look.statusProps(props, shown.color, shown.kind, ctx)
    else
        props.fill = look.statusFill(shown.color, shown.kind, ctx)
    end
    local symbol = look.barGlyph(ctx, {
        name = shown.symbol,
        size = look.controlGlyph * look.scale(ctx) * shown.glyph * (if #others > 0 then 0.9 else 1),
        color = look.statusInk(shown.color, ctx),
        pulse = if shown.key == "mic" then look.mutePulse(shown.muted == true, "mic") else nil,
    })
    local child = if #others > 0
        then ui.column { gap = DOT_GAP * look.scale(ctx) / 2, center = true, symbol, dots(ctx, others) }
        else symbol
    return look.tile(size, child, look.presence(props), ctx)
end

-- The microphone, or nil when none is in use. An app can hold audio input
-- open with no input device (Spotifast does). OmniWM then sends neither a
-- volume nor a mute; a device with neither control looks the same and is left
-- out too.
local function microphone(ctx: Context): Indicator?
    local muted = ctx.select("microphone", "muted")
    local used, help = usage(ctx, "microphone", "Microphone")
    if not used or (muted == nil and ctx.select("microphone", "volume") == nil) then
        return nil
    end
    -- nil: the default input has no mute control, so there is nothing to click.
    local canMute = muted ~= nil
    return {
        key = "mic",
        symbol = if muted then "mic.slash.fill" else "mic.fill",
        glyph = 1,
        color = if muted then "error" else "warning",
        kind = if muted then "muted" else "privacy",
        help = if not canMute
            then help .. "; it has no mute control"
            elseif muted then "Microphone muted (click to unmute)"
            else help .. " (click to mute)",
        muted = muted == true,
        canMute = canMute,
    }
end

return {
    views = {
        bar = function(ctx)
            local size = look.pillWidth(ctx) -- same cross-axis size as the controls pill
            local shown: { Indicator } = {}
            local function add(key: string, name: string, symbol: string, color: string)
                local on, help = usage(ctx, key, name)
                if on then
                    shown[#shown + 1] =
                        { key = key, symbol = symbol, glyph = 0.85, color = color, kind = "privacy", help = help }
                end
            end
            add("camera", "Camera", "video.fill", "success")
            local mic = microphone(ctx)
            local separate = ctx.instance ~= nil and ctx.instance.options.separate == true
            if mic then
                -- The one with a click leads the combined tile.
                table.insert(shown, if separate then #shown + 1 else 1, mic)
            end
            for _, other in OTHERS do
                local color = if glass.isLight(ctx) then other.color.light else other.color.dark
                add(other.key, other.name, other.symbol, color)
            end

            local items = { gap = 2, center = true }
            if separate then
                for _, indicator in shown do
                    items[#items + 1] = tile(ctx, size, indicator, {})
                end
            elseif shown[1] then
                items[1] = tile(ctx, size, shown[1], table.move(shown, 2, #shown, 1, {}))
            end
            -- A lone indicator renders as a round orb, none as nothing.
            return util.pill(items, size, ctx)
        end,
    },
}
