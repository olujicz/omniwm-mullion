--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- What the AirPods listening band in the sound panel (noise-control.luau)
-- shows: the helper's reading, what a Flex command just set and a row
-- clicked a moment ago. Kept apart from the band's drawing, which builds on
-- lib/look.luau and so on OmniWM's skin, so tests/noise-control.test.luau can
-- load it without OmniShell. The shell values are described in
-- noise-control.luau.

local power = require("./power")
local util = require("./util")
local vars = require("./vars")

local listening = {}

export type Mode = { id: string, name: string, symbol: string }

-- The listening modes, in the order of macOS's Sound menu (the bar's orb,
-- airpods.luau, takes them in its own).
local MODES: { Mode } = table.freeze({
    table.freeze({ id = "off", name = "Off", symbol = "person.fill" }),
    table.freeze({ id = "transparency", name = "Transparency", symbol = "person.wave.2.fill" }),
    table.freeze({ id = "adaptive", name = "Adaptive", symbol = "sparkles" }),
    table.freeze({ id = "noise-cancellation", name = "Noise Cancellation", symbol = "person.and.background.dotted" }),
}) :: any
listening.MODES = MODES

-- The helper sends its reading again at least once a minute while AirPods
-- answer; without them, every 5 minutes, and a stale reading reads as none.
local STALE = 180
-- How long a clicked row shows as chosen before the helper confirms it.
local PENDING = 6
listening.STALE, listening.PENDING = STALE, PENDING

-- Whether noise control is in the sound panel: the Flex commands loaded.
-- The age check reads os.time(), which OmniWM counts as ctx.data.seconds,
-- so the helper's bar orb (airpods.luau) calls this under the interval
-- shell.luau gives the helper widget; the recipe cannot say when it stops.
function listening.inPanel(ctx): boolean
    return vars.read(ctx, "mullion.airpodsCommands", STALE) ~= nil
end

-- The helper's reading while the band applies: the commands loaded, AirPods
-- are the sound output, the reading is of that pair (the Flex commands set
-- the pair the helper read, so a reading of another one would change the
-- wrong AirPods) and pods-control answered with a mode the band knows.
-- Otherwise nil. A copy of the reading (device and all), whose
-- `modes` are the MODES entries it supports.
function listening.reading(ctx): any?
    if not listening.inPanel(ctx) then
        return nil
    end
    local reading = vars.read(ctx, "mullion.airpods", STALE)
    if type(reading) ~= "table" or reading.off then
        return nil
    end
    local output = util.defaultOutput(ctx)
    if not power.isAirPodsOutput(output) then
        return nil
    end
    if type(reading.device) == "string" and type(output.name) == "string" and reading.device ~= output.name then
        return nil
    end
    if type(reading.error) == "string" or type(reading.mode) ~= "string" or type(reading.modes) ~= "table" then
        return nil
    end
    local supported: { [string]: boolean } = {}
    for _, id in reading.modes do
        supported[id] = true
    end
    local modes: { Mode } = {}
    for _, entry in MODES do
        if supported[entry.id] then
            modes[#modes + 1] = entry
        end
    end
    if #modes == 0 then
        return nil
    end
    -- vars.read's tables are shared with every other reader, so not changed.
    local shown = table.clone(reading)
    shown.modes = modes
    return shown
end

-- What to show for `field` of `reading` (listening.reading): the newer of
-- the helper's reading and what a Flex command last set, unless a row
-- clicked a moment ago (os.clock) is still pending.
function listening.shown(ctx: Context, reading: any, field: string): string?
    local set = vars.read(ctx, "mullion.airpodsSet")
    local value = reading[field]
    if
        type(set) == "table"
        and type(set[field]) == "string"
        and type(set.at) == "number"
        and type(reading.at) == "number"
        and set.at >= reading.at
    then
        value = set[field]
    end
    local pendingMap = ctx.state.listeningPending
    local pending = if type(pendingMap) == "table" then pendingMap[field] else nil
    if type(pending) == "table" and pending.value ~= value and os.clock() - pending.at <= PENDING then
        return pending.value
    end
    return value
end

return table.freeze(listening)
