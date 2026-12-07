-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Microphone and camera (see component.manifest.luau): one pill above the
-- controls pill while an app uses either, so a call shows as one group.
-- Camera: a green camera, like macOS. Microphone: orange when live, red
-- slashed when muted; click toggles the mute of the default input device
-- through OmniWM's own microphone control.

local look = require("../lib/look")

return {
    views = {
        bar = function(ctx)
            local style = ctx.data.bar.style
            local micOn = ctx.select("privacy", "microphone") == true
            -- Setting (component.manifest.luau): camera.
            local options = (ctx.instance and ctx.instance.options) or {}
            local cameraOn = options.camera ~= false and ctx.select("privacy", "camera") == true
            if not style.vertical or not (micOn or cameraOn) then
                return ui.box{ w = 0, h = 0 }
            end
            local size = look.pillWidth(ctx) -- same inner width as the controls pill
            local glyph = look.controlGlyph * look.scale(ctx)
            local items = { gap = 4, center = true }

            if cameraOn then
                items[#items + 1] = ui.stack{ key = "camera", w = size, h = math.round(size * 0.8),
                    radius = look.tileRadius, help = omniwm.l10n("Camera in use"),
                    look.barGlyph(ctx, { name = "video.fill", size = glyph * 0.85, color = "green" }) }
            end

            if micOn then
                local muted = ctx.select("microphone", "muted")
                -- nil: the default input has no mute control, so there is nothing to click.
                local canMute = muted ~= nil
                local help = if not canMute then omniwm.l10n("Microphone in use; it has no mute control")
                    elseif muted then omniwm.l10n("Microphone muted · click to unmute")
                    else omniwm.l10n("Microphone in use · click to mute")
                items[#items + 1] = ui.stack{ key = "mic", w = size, h = math.round(size * 0.8),
                    radius = look.tileRadius, hover = if canMute then look.controlHover else nil,
                    animate = 0.15, pressScale = 0.92, pressAnimate = look.spring, help = help, onClick = if canMute then "microphone mute" else nil,
                    look.barGlyph(ctx, { name = if muted then "mic.slash.fill" else "mic.fill", size = glyph,
                        color = if muted then "red" else "orange" }) }
            end

            return look.pill(items, ctx)
        end,
    },
}
