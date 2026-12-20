--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Microphone and camera (see component.manifest.luau): one pill in the center
-- lane while an app uses either, so a call shows as one group.
-- Camera: a green camera, like macOS. Microphone: orange when live, red
-- slashed when muted; click toggles the mute of the default input device
-- through OmniWM's own microphone control; right-click opens the Input tab
-- of Sound settings.

local look = require("../lib/look")
local util = require("../lib/mullion/util")
local audio = require("../lib/audio")

return {
    views = {
        bar = function(ctx)
            -- An app can hold audio input open with no input device (Spotifast
            -- does). OmniWM then sends neither a volume nor a mute; a device
            -- with neither control looks the same and is left out too.
            local hasMic = ctx.select("microphone", "volume") ~= nil or ctx.select("microphone", "muted") ~= nil
            local micOn = hasMic and ctx.select("privacy", "microphone") == true
            local cameraOn = ctx.select("privacy", "camera") == true
            if not (micOn or cameraOn) then
                return ui.box { w = 0, h = 0 }
            end
            local size = look.pillWidth(ctx) -- same cross-axis size as the controls pill
            local glyph = look.controlGlyph * look.scale(ctx)
            local items = { gap = 2, center = true }

            if cameraOn then
                items[#items + 1] = look.tile(
                    size,
                    look.barGlyph(
                        ctx,
                        { name = "video.fill", size = glyph * 0.85, color = look.statusInk("success", ctx) }
                    ),
                    look.presence({
                        key = "camera",
                        h = size,
                        fill = look.statusFill("success", "privacy", ctx),
                        help = "Camera in use",
                    }),
                    ctx
                )
            end

            if micOn then
                local muted = ctx.select("microphone", "muted")
                -- nil: the default input has no mute control, so there is nothing to click.
                local canMute = muted ~= nil
                local statusColor = if muted then "error" else "warning"
                local statusKind = if muted then "muted" else "privacy"
                local help = if not canMute
                    then "Microphone in use; it has no mute control"
                    elseif muted then "Microphone muted (click to unmute)"
                    else "Microphone in use (click to mute)"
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

            -- A lone privacy indicator (camera or mic alone) renders as a
            -- round orb.
            return util.pill(items, size, ctx)
        end,
    },
}
