-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Compact AirPods Noise Control orb drawn by the helper component
-- (widgets/mullion-helper) while AirPods are the active audio output and pods-control
-- reports supported listening modes. Volume and AirPods battery live in the
-- unified Volume tile of widgets/mullion-controls; this orb handles ANC switching
-- directly through the helper's provider (one approval).
--
--   Collapsed: single circular glass orb showing the active mode; click to
--              expand all supported modes.
--   Expanded:  click another mode to switch (or the active mode to close).
--
-- Options (widgets/mullion-helper/component.manifest.luau): noiseControl. Once the
-- mullion-airpods Flex commands load, noise control moves to the sound
-- panel (noise-control.luau) and the orb leaves the bar.

local look = require("../look")
local glass = require("./glass")
local power = require("./power")
local util = require("./util")
local listening = require("./listening")

local airpods = {}

-- The listening modes, strongest first.
local MODES = {}
for i = #listening.MODES, 1, -1 do
    MODES[#MODES + 1] = listening.MODES[i]
end

-- Each request takes a number, and only the latest one's answer clears or
-- sets pending and failed: a refresh that finishes after the user picked a
-- mode leaves that mode pending.
local function send(instance, name: string, args)
    local request = (instance.state.request or 0) + 1
    instance.state.request = request
    instance.state.pending = args.mode
    instance.state.failed = nil
    -- What the error tile's click sends again.
    instance.state.last = { name = name, args = args }
    local handle, err = omniwm.provider.send(name, args, nil, function(result)
        if instance.state.request ~= request then
            return
        end
        instance.state.pending = nil
        instance.state.failed = if result.ok then nil else result.error
    end)
    if not handle and instance.state.request == request then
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
    if options.noiseControl == false then
        return ui.box { w = 0, h = 0 }
    end
    local instance = assert(ctx.instance)
    local provider = instance.provider
    local output = util.defaultOutput(ctx)
    if not power.isAirPodsOutput(output) then
        instance.state.seenOutput = nil
        instance.state.failed = nil
        instance.state.pending = nil
        ctx.state.airpodsOpen = false
        return ui.box { w = 0, h = 0 }
    end
    if provider.status == "running" then
        local seen = output.id .. ":default"
        if instance.state.seenOutput ~= seen then
            instance.state.seenOutput = seen
            send(instance, "airpods-refresh", { device = output.name })
        end
    end
    -- With noise control in the sound panel the orb is gone, but a new
    -- output is still read at once (above): the Flex commands change the
    -- pair the helper read last.
    if listening.inPanel(ctx) then
        ctx.state.airpodsOpen = false
        return ui.box { w = 0, h = 0 }
    end

    local state = provider.state.mode
    local hasModes = provider.status == "running"
        and type(state) == "table"
        and type(state.error) ~= "string"
        and type(state.mode) == "string"
    if not hasModes then
        return ui.box { w = 0, h = 0 }
    end

    local supported: { [string]: boolean } = {}
    for _, id in state.modes or {} do
        supported[id] = true
    end
    local size = look.pillWidth(ctx)
    local glyph = look.controlGlyph * look.scale(ctx)
    local open = ctx.state.airpodsOpen == true
    -- Keep symbol point size constant and scale smoothly instead of changing
    -- font size across open/closed states (avoids discrete raster pops).
    local iconSize = glyph * look.captionlessGlyph
    local pendingId = instance.state.pending
    local displayMode = if type(pendingId) == "string" and supported[pendingId] then pendingId else state.mode
    local items = { gap = 2, center = true }

    local vertical = look.isVertical(ctx)
    local revealIndex = 0
    for _, mode in MODES do
        local current = state.mode == mode.id
        local pending = pendingId == mode.id
        local shown = mode.id == displayMode
        if supported[mode.id] and (shown or open) then
            local selected = open and shown
            local activePill = not open and shown and mode.id ~= "off"
            local fill = if selected
                then look.selectionFill(ctx)
                elseif activePill then glass.sidebarSelectionFill(ctx)
                else nil
            local border = if activePill then glass.sidebarSelectionRim(ctx) else nil
            local hover, pressFill = glass.raise(fill)
            local glyphColor = if selected
                then "accentForeground"
                elseif pending then "accent"
                elseif activePill then glass.sidebarActiveSymbol(ctx)
                elseif current then look.idleSymbol(ctx)
                else "secondaryForeground"
            local delay = 0
            if not shown then
                revealIndex += 1
                delay = revealIndex * 0.025
            end
            items[#items + 1] = look.tile(
                size,
                look.barGlyph(ctx, {
                    key = "glyph:" .. mode.id,
                    name = mode.symbol,
                    size = iconSize,
                    color = glyphColor,
                    scale = if open then 0.91 else 1,
                    animate = glass.SPRING,
                    -- Keep pulse keyed continuously on the confirmed mode so
                    -- closing without switching doesn't re-fire a bounce, and
                    -- switching fires a single confirmation bounce once settled.
                    pulse = if current and not pending then look.bounce(state.mode) else nil,
                }),
                {
                    key = mode.id,
                    h = size,
                    fill = fill,
                    border = border,
                    borderWidth = if border then glass.hairlineFor(ctx) else nil,
                    hover = hover,
                    pressFill = pressFill,
                    opacity = if pending then 0.62 else nil,
                    appear = {
                        opacity = 0,
                        scale = 0.85,
                        dx = if vertical then nil else -5,
                        dy = if vertical then -5 else nil,
                        delay = delay,
                        animate = glass.SPRING,
                    },
                    exit = {
                        opacity = 0,
                        scale = 0.85,
                        dx = if vertical then nil else -4,
                        dy = if vertical then -4 else nil,
                        animate = glass.GENTLE,
                    },
                    help = if shown and not open then string.format("%s (click to change)", mode.name) else mode.name,
                    onClick = function(next)
                        if next.state.airpodsOpen and not shown then
                            send(instance, "airpods-set", { mode = mode.id, device = output.name })
                        end
                        toggleModes(next)
                    end,
                },
                ctx
            )
        end
    end

    local last = instance.state.last
    if instance.state.failed and last then
        local what = if last.name == "airpods-set" then "change" else "read"
        items[#items + 1] = look.tile(
            size,
            look.barGlyph(ctx, { name = "exclamationmark.triangle", size = glyph * 0.8, color = "warning" }),
            look.presence({
                key = "airpods-error",
                h = size,
                help = string.format(
                    "Could not %s the mode: %s (click to retry)",
                    what,
                    tostring(instance.state.failed)
                ),
                onClick = function()
                    send(instance, last.name, last.args)
                end,
            }),
            ctx
        )
    end

    return util.pill(items, size, ctx)
end

return table.freeze(airpods)
