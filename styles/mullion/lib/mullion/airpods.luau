-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- AirPods pill, drawn by the helper component (widgets/helper) above the
-- controls pill while AirPods are connected: the AirPods themselves
-- (battery, volume) with their noise-control modes below. The helper's
-- provider runs pods-control for the modes (see its airpods-* actions), so
-- the pill and the menu bar and battery readers share one approval.
-- pods-control is optional: without it the pill shows the AirPods without
-- their modes.
--
--   AirPods icon: scroll = volume, middle click = mute, click = sound panel,
--                 right click = show or hide the modes. When the AirPods are
--                 not the sound output, click switches the sound to them.
--   Mode icon:    click = show or hide the modes; click another mode to switch.
--
-- Options (widgets/helper/component.manifest.luau): airpods, airpodsPercent,
-- noiseControl.

local look = require("../look")
local audio = require("../audio")
local devices = require("./devices")
local power = require("./power")

local airpods = {}

local MODES = {
    { id = "noise-cancellation", name = omniwm.l10n("Noise Cancellation"), symbol = "person.and.background.dotted" },
    { id = "adaptive", name = omniwm.l10n("Adaptive"), symbol = "sparkles" },
    { id = "transparency", name = omniwm.l10n("Transparency"), symbol = "person.wave.2.fill" },
    { id = "off", name = omniwm.l10n("Off"), symbol = "person.fill" },
}

-- Sends a provider action for one pair of AirPods; the provider remembers the
-- name, which picks the right pair when more than one is connected. A
-- request OmniShell refuses at once (admission) and one that fails later
-- both leave their error in instance.state.failed, shown under the modes.
local function send(instance, name: string, args)
    instance.state.pending = args.mode
    instance.state.failed = nil
    local handle, err = omniwm.provider.send(name, args, nil, function(result)
        instance.state.pending = nil
        instance.state.failed = if result.ok then nil else result.error
    end)
    if not handle then
        instance.state.pending = nil
        instance.state.failed = err or "refused"
    end
end

-- The AirPods audio device, if connected (default output or not).
local function airpodsOutput(ctx)
    for _, device in ctx.data.outputs or {} do
        if devices.isAirPods(device) then
            return device
        end
    end
    return nil
end

-- Whether the modes are open is kept per display in ctx.state (OmniShell
-- redraws after a callback that changes it), so right-clicking on one
-- display does not open them on every other display too. Callbacks get the
-- current context as their first argument.
local function toggleModes(next)
    next.state.airpodsOpen = not next.state.airpodsOpen
end

-- Asks the helper to read the modes once each time a pair connects or
-- becomes the sound output, so the helper can poll slowly while none is
-- connected. Kept per instance, so one display's render asks for all.
local function refreshOnChange(instance, output)
    local seen = output.id .. (if output.default then ":default" else "")
    if instance.state.seenOutput == seen then
        return
    end
    instance.state.seenOutput = seen
    send(instance, "airpods-refresh", { device = output.name })
end

local function warning(ctx, size: number, glyph: number, help: string)
    return look.tile(size, look.barGlyph(ctx, { name = "exclamationmark.triangle", size = glyph, color = "warning" }),
        { help = help })
end

-- The pill, or an empty box while no AirPods are connected (or the pill is
-- off in the options).
function airpods.pill(ctx)
    local style = ctx.data.bar.style
    local options = (ctx.instance and ctx.instance.options) or {}
    if not style.vertical or options.airpods == false then
        return ui.box{ w = 0, h = 0 }
    end
    local instance = assert(ctx.instance)
    local provider = instance.provider
    local size = look.pillWidth(ctx) -- same inner width as the controls pill
    local glyph = look.controlGlyph * look.scale(ctx)

    local showNoise = options.noiseControl ~= false
    local state = if showNoise then provider.state.mode else nil
    local hasModes = provider.status == "running" and state ~= nil
        and type(state.error) ~= "string" and type(state.mode) == "string"
    -- The whole pill follows the AirPods audio device, so it appears and
    -- disappears with them.
    local output = airpodsOutput(ctx)
    if not output then
        instance.state.seenOutput = nil
        return ui.box{ w = 0, h = 0 }
    end
    if showNoise and provider.status == "running" then
        refreshOnChange(instance, output)
    end
    -- Modes unread although the provider runs (for example with two
    -- pairs connected): right-click asks again for this pair.
    local canRetry = showNoise and provider.status == "running" and not hasModes
        and not (state and (state.error == "not-installed" or state.error == "no-device"))
    -- pods-control is optional: without it the pill keeps battery and
    -- volume, and only its tooltip says how to add noise control.
    local missingTool = state ~= nil and state.error == "not-installed"
    local items = { gap = 4, center = true }

    -- The AirPods: symbol with battery underneath.
    do
        local volume = audio.state(ctx)
        local level = devices.battery(ctx, output)
        local active = output.default
        local muted = active and volume.muted
        local color = if muted then "secondaryForeground/0.55" elseif level then power.tint(level) else nil
        local props = { key = "airpods", opacity = if active then 1 else 0.55,
            onRightClick = function(next)
                if hasModes then
                    toggleModes(next)
                elseif canRetry then
                    send(instance, "airpods-refresh", { device = output.name })
                end
            end }
        local percent = if level then ctx.format.percent(level / 100) else nil
        local caption = if options.airpodsPercent ~= false then percent else nil
        local name = output.name .. (if percent then " " .. percent else "")
        if active then
            props.help = if hasModes then omniwm.l10n("%@ (right-click for noise control)", name)
                elseif canRetry then omniwm.l10n("%@ (right-click to read noise control)", name)
                elseif missingTool then omniwm.l10n("%@ (noise control needs pods-control: brew install raulgg/tap/pods-control)", name)
                else name
            devices.volumeControls(props)
        else
            props.help = omniwm.l10n("%@ (click to play sound through them)", name)
            props.onClick = "volume output " .. output.id
        end
        items[#items + 1] = look.captionedTile(ctx, size, glyph,
            if muted then "speaker.slash.fill" else devices.HEADPHONES[output.kind], caption, color, props)
    end

    -- Noise control: the current mode, or all modes while open.
    if not showNoise then
        -- Noise control turned off in Settings: battery and volume only.
    elseif provider.status == "not_approved" then
        items[#items + 1] = warning(ctx, size, glyph,
            omniwm.l10n("Approve the Mullion helper in OmniWM Settings > Network & Permissions > Programs"))
    elseif provider.status == "failed" or provider.status == "exited" then
        -- OmniShell does not restart a provider that stopped on its own.
        local help = omniwm.l10n("The Mullion helper stopped: turn it off and on again in Settings > Styles & Widgets")
        local reason = provider.error or (if provider.exitCode then tostring(provider.exitCode) else nil)
        if reason then
            help ..= " (" .. reason .. ")"
        end
        items[#items + 1] = warning(ctx, size, glyph, help)
    elseif hasModes then
        local supported = {}
        for _, id in state.modes or {} do
            supported[id] = true
        end
        local open = ctx.state.airpodsOpen == true
        for _, mode in MODES do
            local current = state.mode == mode.id
            local pending = instance.state.pending == mode.id
            if supported[mode.id] and (current or open) then
                local selected = open and current
                local activePill = not open and current and mode.id ~= "off"
                local fill = if selected then look.selectionFill(ctx) elseif activePill then "accent/0.16" else nil
                local hover = if selected then "accent/0.75" elseif activePill then "accent/0.24" else nil
                local glyphColor = if selected then "accentForeground"
                    elseif activePill or pending then "accent"
                    elseif current then look.controlTint else "secondaryForeground"
                items[#items + 1] = look.tile(size,
                    look.barGlyph(ctx, { name = mode.symbol, size = glyph, color = glyphColor,
                        pulse = if current and not open then look.bounce(state.mode) else nil }),
                    look.presence({ key = mode.id,
                        fill = fill,
                        hover = hover,
                        opacity = if pending then 0.55 else nil,
                        help = if current and not open then omniwm.l10n("%@ (click to change)", mode.name) else mode.name,
                        onClick = function(next)
                            if next.state.airpodsOpen and not current then
                                send(instance, "airpods-set", { mode = mode.id, device = output.name })
                            end
                            toggleModes(next)
                        end }))
            end
        end
    end
    if showNoise and instance.state.failed then
        items[#items + 1] = look.tile(size,
            look.barGlyph(ctx, { name = "exclamationmark.triangle", size = glyph * 0.8, color = "warning" }),
            look.presence({ key = "airpods-error", h = math.max(20, math.round(size * 0.65)),
                help = omniwm.l10n("Could not change the mode: %@ (click to retry)", tostring(instance.state.failed)),
                onClick = function()
                    instance.state.failed = nil
                    send(instance, "airpods-refresh", { device = output.name })
                end }))
    end
    return look.pill(items, ctx)
end

return table.freeze(airpods)
