-- AirPods pill, above the controls pill while AirPods are connected: the
-- AirPods themselves (battery, volume) with their noise-control modes below.
-- The provider (provider.zsh) runs pods-control for the modes.
--
--   AirPods icon: scroll = volume, middle click = mute, click = sound panel,
--                 right click = show or hide the modes. When the AirPods are
--                 not the sound output, click switches the sound to them.
--   Mode icon:    click = show or hide the modes; click another mode to switch.

local look = require("../lib/look")
local audio = require("../lib/audio")
local devices = require("../lib/mullion/devices")

local VOLUME_STEP = 2 -- same as the controls pill

local AIRPODS = { airpods = "airpods", airpodspro = "airpodspro", airpodsmax = "airpodsmax" }

local MODES = {
    { id = "noise-cancellation", name = omniwm.l10n("Noise Cancellation"), symbol = "person.and.background.dotted" },
    { id = "adaptive", name = omniwm.l10n("Adaptive"), symbol = "sparkles" },
    { id = "transparency", name = omniwm.l10n("Transparency"), symbol = "person.wave.2.fill" },
    { id = "off", name = omniwm.l10n("Off"), symbol = "person.fill" },
}

local function send(instance, args)
    instance.state.pending = args.mode
    instance.state.failed = nil
    local handle, err = omniwm.provider.send("set", args, nil, function(result)
        instance.state.pending = nil
        instance.state.failed = if result.ok then nil else result.error
    end)
    if not handle then
        instance.state.pending = nil
        instance.state.failed = err
    end
end

-- The AirPods audio device, if connected (default output or not).
local function airpodsOutput(ctx)
    for _, device in ctx.data.outputs or {} do
        if device.transport == "bluetooth" and AIRPODS[device.kind] then
            return device
        end
    end
    return nil
end

-- Refresh bookkeeping per instance ID, in a plain module table rather than
-- instance.state: writing instance.state redraws every view, so doing it while
-- drawing could redraw again and again. Nothing here is shown on screen.
local REFRESH_FIRST, REFRESH_MAX = 5, 60
local watch = {}

-- Ask the provider for a fresh reading when the AirPods appear (its own poll
-- can be 10-30 s old), then retry with growing gaps while it still reports
-- no modes. Stops retrying when pods-control is not installed.
local function refreshIfNeeded(instance, now: number, hasModes: boolean)
    local entry = watch[instance.id]
    if not entry then
        entry = { asked = -math.huge, gap = REFRESH_FIRST }
        watch[instance.id] = entry
    end
    local mode = instance.provider.state.mode
    local missing = type(mode) == "table" and mode.error == "not-installed"
    local due = if not entry.present then true
        elseif hasModes or missing then false
        else now >= entry.asked + entry.gap
    if not due then
        if hasModes then
            entry.gap = REFRESH_FIRST
        end
        return
    end
    if entry.present then
        entry.gap = math.min(REFRESH_MAX, entry.gap * 2)
    end
    entry.present = true
    entry.asked = now
    omniwm.provider.send("refresh", {})
end

local function forget(instance)
    watch[instance.id] = nil
end

-- Kept in instance.state: unlike ctx.state, changing it redraws the pill
-- right away.
local function toggleModes(instance)
    instance.state.open = not instance.state.open
end

return {
    deinit = forget,
    views = {
        bar = function(ctx)
            local style = ctx.data.bar.style
            if not style.vertical then
                return ui.box{ w = 0, h = 0 }
            end
            local instance = assert(ctx.instance)
            local provider = instance.provider
            local size = look.pillWidth(ctx) -- same inner width as the controls pill
            local glyph = look.controlGlyph * look.scale(ctx)
            local row = math.round(size * 0.8)

            local state = provider.state.mode
            local hasModes = provider.status == "running" and state ~= nil
                and type(state.error) ~= "string" and type(state.mode) == "string"
            -- The whole pill follows the AirPods audio device, so it disappears
            -- the moment they disconnect (the provider only polls every 10-30 s).
            local output = airpodsOutput(ctx)
            if not output then
                local entry = watch[instance.id]
                if entry then
                    entry.present = false
                    entry.gap = REFRESH_FIRST
                end
                return ui.box{ w = 0, h = 0 }
            end
            if provider.status == "running" then
                refreshIfNeeded(instance, ctx.data.seconds, hasModes)
            end
            local items = { gap = 4, center = true }

            -- The AirPods: symbol with battery underneath.
            do
                local volume = audio.state(ctx)
                local level = devices.battery(ctx, output)
                local active = output.default
                local muted = active and volume.muted
                local color = if muted then "mutedForeground"
                    elseif level and level <= 20 then "orange" else look.controlTint
                local props = { key = "airpods", w = size, gap = 1, center = true, radius = look.tileRadius,
                    hover = look.controlHover, animate = 0.15, opacity = if active then 1 else 0.55,
                    onRightClick = function() toggleModes(instance) end,
                    ui.box{ w = 1, h = 2 },
                    look.barGlyph(ctx, { name = if muted then "speaker.slash.fill" else AIRPODS[output.kind],
                        size = glyph, color = color }) }
                if level then
                    props[#props + 1] = ui.text{ text = tostring(math.round(level)) .. "%", size = 9, weight = "bold",
                        color = color }
                end
                props[#props + 1] = ui.box{ w = 1, h = 2 }
                local name = output.name .. (if level then " " .. tostring(math.round(level)) .. "%" else "")
                if active then
                    props.help = omniwm.l10n("%@ (right-click for noise control)", name)
                    props.onClick = function(_, event)
                        omniwm.run(if event.button == "middle" then "volume mute" else "shell toggle volume")
                    end
                    props.onScroll = function(next, event) audio.scroll(next, event, VOLUME_STEP) end
                else
                    props.help = omniwm.l10n("%@ (click to play sound through them)", name)
                    props.onClick = "volume output " .. output.id
                end
                items[#items + 1] = ui.column(props)
            end

            -- Noise control: the current mode, or all modes while open.
            if provider.status == "not_approved" then
                items[#items + 1] = ui.stack{ w = size, h = row, radius = look.tileRadius,
                    help = omniwm.l10n("Approve the AirPods helper in OmniWM Settings > Network & Permissions > Programs"),
                    look.barGlyph(ctx, { name = "exclamationmark.triangle", size = glyph, color = "orange" }) }
            elseif hasModes then
                local supported = {}
                for _, id in state.modes or {} do
                    supported[id] = true
                end
                local open = instance.state.open
                for _, mode in MODES do
                    local current = state.mode == mode.id
                    local pending = instance.state.pending == mode.id
                    if supported[mode.id] and (current or open) then
                        items[#items + 1] = ui.stack{ key = mode.id, w = size, h = row, radius = look.tileRadius,
                            hover = look.controlHover, animate = 0.15,
                            fill = if open and current then "accent/0.3" else nil,
                            help = if current and not open then omniwm.l10n("%@ (click to change)", mode.name) else mode.name,
                            onClick = function()
                                if instance.state.open and not current then
                                    send(instance, { mode = mode.id })
                                end
                                toggleModes(instance)
                            end,
                            look.barGlyph(ctx, { name = mode.symbol, size = glyph,
                                color = if current or pending then "accent" else "secondaryForeground" }) }
                    end
                end
                if instance.state.failed then
                    items[#items + 1] = ui.stack{ w = size, h = math.round(size * 0.6),
                        help = omniwm.l10n("Could not change the mode: %@", tostring(instance.state.failed)),
                        look.barGlyph(ctx, { name = "exclamationmark.triangle", size = glyph * 0.8, color = "orange" }) }
                end
            end
            return look.pill(items, ctx)
        end,
    },
}
