-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Microphone and camera (see component.manifest.luau): one pill in the center
-- lane while an app uses either, so a call shows as one group.
-- Camera: a green camera, like macOS. Microphone: orange when live, red
-- slashed when muted; click toggles the mute of the default input device
-- through OmniWM's own microphone control.

local look = require("../lib/look")
local util = require("../lib/mullion/util")

return {
    views = {
        bar = function(ctx)
            local micOn = ctx.select("privacy", "microphone") == true
            -- Setting (component.manifest.luau): camera.
            local options = (ctx.instance and ctx.instance.options) or {}
            local cameraOn = options.camera ~= false and ctx.select("privacy", "camera") == true
            if not ctx.select("bar", "style", "vertical") or not (micOn or cameraOn) then
                return ui.box{ w = 0, h = 0 }
            end
            local size = look.pillWidth(ctx) -- same inner width as the controls pill
            local glyph = look.controlGlyph * look.scale(ctx)
            local items = { gap = 2, center = true }

            if cameraOn then
                items[#items + 1] = look.tile(size,
                    look.barGlyph(ctx, { name = "video.fill", size = glyph * 0.85, color = "success" }),
                    look.presence({ key = "camera", h = size, fill = look.statusFill("success", "privacy"), help = omniwm.l10n("Camera in use") }))
            end

            if micOn then
                local muted = ctx.select("microphone", "muted")
                -- nil: the default input has no mute control, so there is nothing to click.
                local canMute = muted ~= nil
                local help = if not canMute then omniwm.l10n("Microphone in use; it has no mute control")
                    elseif muted then omniwm.l10n("Microphone muted (click to unmute)")
                    else omniwm.l10n("Microphone in use (click to mute)")
                items[#items + 1] = look.tile(size,
                    look.barGlyph(ctx, { name = if muted then "mic.slash.fill" else "mic.fill", size = glyph,
                        color = if muted then "error" else "warning",
                        pulse = look.mutePulse(muted == true, "mic") }),
                    look.presence({ key = "mic", h = size, fill = if muted then look.statusFill("error", "muted") else look.statusFill("warning", "privacy"),
                        help = help, onClick = if canMute then "microphone mute" else nil }))
            end

            -- A lone privacy indicator (camera or mic alone) renders as a
            -- round orb.
            util.loneOrb(items, size)

            return look.pill(items, ctx)
        end,
    },
}
