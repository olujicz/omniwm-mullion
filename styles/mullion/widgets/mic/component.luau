--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- The privacy indicators (see component.manifest.luau): one pill in the center
-- lane while an app uses any of them, so a call shows as one group.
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

-- A tile that only shows: nothing to click.
local function indicator(
    ctx: Context,
    size: number,
    key: string,
    symbol: string,
    glyph: number,
    color: string,
    help: string
)
    return look.tile(
        size,
        look.barGlyph(ctx, { name = symbol, size = glyph, color = look.statusInk(color, ctx) }),
        look.presence({
            key = key,
            h = size,
            fill = look.statusFill(color, "privacy", ctx),
            help = help,
        }),
        ctx
    )
end

return {
    views = {
        bar = function(ctx)
            -- An app can hold audio input open with no input device (Spotifast
            -- does). OmniWM then sends neither a volume nor a mute; a device
            -- with neither control looks the same and is left out too.
            local hasMic = ctx.select("microphone", "volume") ~= nil or ctx.select("microphone", "muted") ~= nil
            local micUsed, micHelp = usage(ctx, "microphone", "Microphone")
            local micOn = hasMic and micUsed
            local cameraOn, cameraHelp = usage(ctx, "camera", "Camera")
            local size = look.pillWidth(ctx) -- same cross-axis size as the controls pill
            local glyph = look.controlGlyph * look.scale(ctx)
            local items = { gap = 2, center = true }

            if cameraOn then
                items[#items + 1] = indicator(ctx, size, "camera", "video.fill", glyph * 0.85, "success", cameraHelp)
            end

            if micOn then
                local muted = ctx.select("microphone", "muted")
                -- nil: the default input has no mute control, so there is nothing to click.
                local canMute = muted ~= nil
                local statusColor = if muted then "error" else "warning"
                local statusKind = if muted then "muted" else "privacy"
                local help = if not canMute
                    then micHelp .. "; it has no mute control"
                    elseif muted then "Microphone muted (click to unmute)"
                    else micHelp .. " (click to mute)"
                local props = look.statusProps({
                    key = "mic",
                    h = size,
                    help = help,
                    onClick = if canMute then "microphone mute" else nil,
                    onRightClick = audio.openInputSettings,
                }, statusColor, statusKind, ctx)
                if not canMute then
                    props.hover, props.pressFill = nil, nil
                end
                items[#items + 1] = look.tile(
                    size,
                    look.barGlyph(ctx, {
                        name = if muted then "mic.slash.fill" else "mic.fill",
                        size = glyph,
                        color = look.statusInk(statusColor, ctx),
                        pulse = look.mutePulse(muted == true, "mic"),
                    }),
                    look.presence(props),
                    ctx
                )
            end

            for _, other in OTHERS do
                local shown, help = usage(ctx, other.key, other.name)
                if shown then
                    local color = if glass.isLight(ctx) then other.color.light else other.color.dark
                    items[#items + 1] = indicator(ctx, size, other.key, other.symbol, glyph * 0.85, color, help)
                end
            end

            -- A lone indicator renders as a round orb, none as nothing.
            return util.pill(items, size, ctx)
        end,
    },
}
