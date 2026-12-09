-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Compact AirPods Noise Control orb drawn by the helper component
-- (widgets/helper) while AirPods are the active audio output and pods-control
-- reports supported listening modes. Volume and AirPods battery live in the
-- unified Volume tile of widgets/controls; this orb handles ANC switching
-- directly through the helper's provider (one approval).
--
--   Collapsed: single circular glass orb showing the active mode; click to
--              expand all supported modes.
--   Expanded:  click another mode to switch (or the active mode to close).
--
-- Options (widgets/helper/component.manifest.luau): noiseControl.

local look = require("../look")
local glass = require("./glass")
local power = require("./power")
local util = require("./util")

local airpods = {}

local MODES = {
    { id = "noise-cancellation", name = omniwm.l10n("Noise Cancellation"), symbol = "person.and.background.dotted" },
    { id = "adaptive", name = omniwm.l10n("Adaptive"), symbol = "sparkles" },
    { id = "transparency", name = omniwm.l10n("Transparency"), symbol = "person.wave.2.fill" },
    { id = "off", name = omniwm.l10n("Off"), symbol = "person.fill" },
}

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

local function toggleModes(next)
    next.state.airpodsOpen = not next.state.airpodsOpen
end

-- Compact Noise Control orb, shown only while AirPods are the default audio
-- output and pods-control reports supported listening modes.
function airpods.ancPill(ctx)
    local options = (ctx.instance and ctx.instance.options) or {}
    if not ctx.select("bar", "style", "vertical") or options.noiseControl == false then
        return ui.box{ w = 0, h = 0 }
    end
    local instance = assert(ctx.instance)
    local provider = instance.provider
    local output = util.defaultOutput(ctx)
    if not power.isAirPodsOutput(output) then
        instance.state.seenOutput = nil
        ctx.state.airpodsOpen = false
        return ui.box{ w = 0, h = 0 }
    end
    if provider.status == "running" then
        local seen = output.id .. ":default"
        if instance.state.seenOutput ~= seen then
            instance.state.seenOutput = seen
            send(instance, "airpods-refresh", { device = output.name })
        end
    end

    local state = provider.state.mode
    local hasModes = provider.status == "running" and type(state) == "table"
        and type(state.error) ~= "string" and type(state.mode) == "string"
    if not hasModes then
        return ui.box{ w = 0, h = 0 }
    end

    local supported: { [string]: boolean } = {}
    for _, id in state.modes or {} do
        supported[id] = true
    end
    local size = look.pillWidth(ctx)
    local glyph = look.controlGlyph * look.scale(ctx)
    local open = ctx.state.airpodsOpen == true
    local iconSize = glyph * (if open then 1.05 else 1.15)
    local items = { gap = 2, center = true }

    for _, mode in MODES do
        local current = state.mode == mode.id
        local pending = instance.state.pending == mode.id
        if supported[mode.id] and (current or open) then
            local selected = open and current
            local activePill = not open and current and mode.id ~= "off"
            local fill = if selected then look.selectionFill(ctx)
                elseif activePill then glass.sidebarSelectionFill(ctx) else nil
            local border = if activePill then glass.sidebarSelectionRim(ctx) else nil
            local hover = if selected then "accent/0.75" elseif activePill then "accent/0.30" else nil
            local glyphColor = if selected then "accentForeground"
                elseif activePill then glass.sidebarActiveSymbol(ctx)
                elseif pending then "accent"
                elseif current then look.controlTint else "secondaryForeground"
            items[#items + 1] = look.tile(size,
                look.barGlyph(ctx, { name = mode.symbol, size = iconSize, color = glyphColor,
                    pulse = if current and not open then look.bounce(state.mode) else nil }),
                look.presence({ key = mode.id,
                    h = size,
                    fill = fill,
                    border = border,
                    borderWidth = if border then glass.hairlineFor(ctx) else nil,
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

    if instance.state.failed then
        items[#items + 1] = look.tile(size,
            look.barGlyph(ctx, { name = "exclamationmark.triangle", size = glyph * 0.8, color = "warning" }),
            look.presence({ key = "airpods-error", h = math.max(20, math.round(size * 0.65)),
                help = omniwm.l10n("Could not change the mode: %@ (click to retry)", tostring(instance.state.failed)),
                onClick = function()
                    instance.state.failed = nil
                    send(instance, "airpods-refresh", { device = output.name })
                end }))
    end

    if #items == 0 then
        return ui.box{ w = 0, h = 0 }
    end
    util.loneOrb(items, size)
    return look.pill(items, ctx)
end

return table.freeze(airpods)
