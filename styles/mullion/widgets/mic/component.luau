-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Microphone button (see component.manifest.luau): a pill above the controls
-- pill while an app uses the microphone. Orange mic when live, red slashed
-- mic when muted; click toggles the mute of the default input device through
-- OmniWM's own microphone control.

local look = require("../lib/look")

return {
    views = {
        bar = function(ctx)
            local style = ctx.data.bar.style
            if not style.vertical or ctx.select("privacy", "microphone") ~= true then
                return ui.box{ w = 0, h = 0 }
            end
            local size = look.pillWidth(ctx) -- same inner width as the controls pill
            local glyph = look.controlGlyph * look.scale(ctx)
            local muted = ctx.select("microphone", "muted")
            -- nil: the default input has no mute control, so there is nothing to click.
            local canMute = muted ~= nil
            local help = if not canMute then omniwm.l10n("Microphone in use; it has no mute control")
                elseif muted then omniwm.l10n("Microphone muted · click to unmute")
                else omniwm.l10n("Microphone in use · click to mute")
            return look.pill({ gap = 4, center = true,
                ui.stack{ key = "mic", w = size, h = math.round(size * 0.8), radius = look.tileRadius,
                    hover = if canMute then look.controlHover else nil, animate = 0.15, help = help,
                    onClick = if canMute then "microphone mute" else nil,
                    look.barGlyph(ctx, { name = if muted then "mic.slash.fill" else "mic.fill", size = glyph,
                        color = if muted then "red" else "orange" }) } }, ctx)
        end,
    },
}
