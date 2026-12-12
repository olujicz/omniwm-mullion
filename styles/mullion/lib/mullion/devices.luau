--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Audio devices shared by the controls and AirPods pills.

local audio = require("../audio")
local power = require("./power")
local scrollHud = require("./scroll-hud")

local devices = {}

-- Percent per scroll step over a volume button in Mullion's pills.
local VOLUME_STEP = 2

-- Adds the volume button behaviour to a pill's props: scroll changes the
-- volume, middle click mutes or unmutes, click opens the sound panel.
-- inPlace: the click opens the panel as the pill's own popout, next to the
-- button (the widget's popout shows it when ctx.state.panel is "volume");
-- otherwise "shell toggle volume" opens the volume widget's.
-- hudKey: optional ctx.state key for transient scroll-HUD feedback (scroll-hud.luau).
function devices.volumeControls(props, inPlace: boolean?, hudKey: string?)
    props.onClick = function(next, event)
        if event.button == "middle" then
            if inPlace then
                next.state.panel = nil
            end
            omniwm.run("volume mute")
        elseif inPlace then
            next.state.panel = "volume"
        else
            omniwm.run("shell toggle volume")
        end
    end
    props.popout = inPlace == true
    props.onScroll = function(next, event)
        local steps = audio.scroll(next, event, VOLUME_STEP)
        if steps ~= 0 and hudKey ~= nil then
            local live = next.data.volume
            local active, prev = scrollHud.active(next.state, hudKey)
            local base: number = if type(live) == "number" and live ~= next.state[hudKey .. "Base"] then live
                elseif active and type(prev) == "number" then prev
                elseif type(live) == "number" then live
                else 0
            local target = math.clamp(math.round(base + steps * VOLUME_STEP), 0, 100)
            next.state[hudKey .. "Base"] = live
            scrollHud.touch(next.state, hudKey, target)
        end
    end
    return props
end

-- SF Symbols for headphone outputs, by output kind (lib/audio.luau's).
devices.HEADPHONES = audio.HEADPHONES

-- Battery level of the headphones behind an audio output: the lower bud for
-- AirPods, otherwise the single reading. Matched by name, so a second pair
-- of connected headphones never lends its battery; when no name matches, a
-- lone pair of connected headphones is taken as the output. nil when unknown.
function devices.battery(ctx, output): number?
    local bt = ctx.data.bluetooth
    local match, only, count = nil, nil, 0
    for _, device in (bt and bt.devices) or {} do
        if device.connected and device.kind == "headphones" then
            count += 1
            only = device
            if output and device.name == output.name then
                match = device
            end
        end
    end
    local device = match or (if count == 1 then only else nil)
    if not device then
        return nil
    end
    return power.budLevel(device)
end

return table.freeze(devices)
