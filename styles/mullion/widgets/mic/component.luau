-- Microphone button (see component.manifest.luau): a pill above the controls
-- pill while an app uses the microphone. Orange mic when live, red slashed
-- mic when muted; click toggles the mute of the default input device.
-- The provider (provider.zsh) does the muting through CoreAudio.

local look = require("../lib/look")

return {
    views = {
        bar = function(ctx)
            local style = ctx.data.bar.style
            local privacy = ctx.data.privacy
            if not style.vertical or not (privacy and privacy.microphone) then
                return ui.box{ w = 0, h = 0 }
            end
            local instance = assert(ctx.instance)
            local provider = instance.provider
            local size = look.pillWidth(ctx) -- same inner width as the controls pill
            local glyph = look.controlGlyph * look.scale(ctx)
            local mic = provider.state.mic
            local muted = type(mic) == "table" and mic.muted == true
            local device = if type(mic) == "table" and type(mic.device) == "string" then mic.device else omniwm.l10n("Microphone")
            local failed = type(mic) == "table" and type(mic.error) == "string"
            local symbol = if muted then "mic.slash.fill" else "mic.fill"
            local help = if provider.status == "not_approved"
                then omniwm.l10n("Approve the microphone helper in OmniWM Settings > Network & Permissions > Programs")
                elseif failed then omniwm.l10n("%@: mute not available (%@)", device, mic.error)
                elseif muted then omniwm.l10n("%@ muted · click to unmute", device)
                else omniwm.l10n("%@ in use · click to mute", device)
            return look.pill({ gap = 4, center = true,
                ui.stack{ key = "mic", w = size, h = math.round(size * 0.8), radius = look.tileRadius,
                    hover = look.controlHover, animate = 0.15, help = help,
                    onClick = function()
                        omniwm.provider.send("toggle", {})
                    end,
                    look.barGlyph(ctx, { name = symbol, size = glyph,
                        color = if muted then "red" elseif failed then "mutedForeground" else "orange" }) } }, ctx)
        end,
    },
}
