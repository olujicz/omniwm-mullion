--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- AirPods listening modes and Conversation Awareness in the sound panel
-- (lib/audio.luau), as macOS's Sound menu lists them: a recessed band under
-- the AirPods output row, which a click on that row opens and closes, with
-- menu rows that tick the setting in use.
--
-- A panel cannot reach the helper's provider, which runs pods-control, so a
-- row runs a Flex command from init.luau instead (docs/noise-control.md):
-- "mullion-airpods-<mode>", and from version 2 "mullion-airpods-ca-on" and
-- "mullion-airpods-ca-off". Noise control moves here once those commands
-- load; until then it stays the orb on the bar (airpods.luau). It is not an
-- option of the helper: OmniWM gives a component on a bar lane only its
-- default options. Shell values it reads:
--   mullion.airpods          the helper's reading: mode, modes,
--                            conversationAwareness ("on" or "off"), at
--   mullion.airpodsSet       what a Flex command just set (mode or
--                            conversationAwareness) and when, so the row
--                            moves before the helper reads it again
--   mullion.airpodsCommands  the commands' version, set when they load;
--                            with "at" (the recipe flex/mullion-airpods
--                            renews it every minute) it lapses after STALE

local look = require("../look")
local glass = require("./glass")
local power = require("./power")
local util = require("./util")
local vars = require("./vars")

local noise = {}

-- In the order of macOS's Sound menu.
local MODES = {
    { id = "off", name = "Off", symbol = "person.fill" },
    { id = "transparency", name = "Transparency", symbol = "person.wave.2.fill" },
    { id = "adaptive", name = "Adaptive", symbol = "sparkles" },
    { id = "noise-cancellation", name = "Noise Cancellation", symbol = "person.and.background.dotted" },
}
local AWARENESS = {
    { id = "off", name = "Off", symbol = "person.wave.2" },
    { id = "on", name = "On", symbol = "person.wave.2.fill" },
}

-- The helper sends its reading again at least once a minute.
local STALE = 180
-- How long a clicked row shows as chosen before the helper confirms it.
local PENDING = 6
-- The band's inset around its rows.
local BAND_PAD = 4
-- Opening and closing: the band and the rows after it glide to their new
-- places, and the band's rows fade in from above one after another, each
-- ROW_DELAY after the last.
local MOTION = glass.GENTLE
local ROW_DELAY = 0.018

-- Whether noise control is in the sound panel: the Flex commands loaded.
function noise.inPanel(ctx): boolean
    return vars.read(ctx, "mullion.airpodsCommands", STALE) ~= nil
end

-- The helper's reading while the band applies: the commands loaded, AirPods
-- are the sound output and pods-control answered. Otherwise nil.
function noise.reading(ctx): any?
    if not noise.inPanel(ctx) then
        return nil
    end
    local reading = vars.read(ctx, "mullion.airpods", STALE)
    if type(reading) ~= "table" or reading.off then
        return nil
    end
    if not power.isAirPodsOutput(util.defaultOutput(ctx)) then
        return nil
    end
    if type(reading.error) == "string" or type(reading.mode) ~= "string" or type(reading.modes) ~= "table" then
        return nil
    end
    local supported: { [string]: boolean } = {}
    for _, id in reading.modes do
        supported[id] = true
    end
    for _, entry in MODES do
        if supported[entry.id] then
            return reading
        end
    end
    return nil
end

-- Whether the band is open (a click on the AirPods row); closed at first.
function noise.isOpen(ctx): boolean
    return ctx.state.listeningOpen == true
end

-- The chevron on the AirPods row: down while the band is open. The whole
-- row opens and closes it (noise.toggle), so the chevron only shows which.
function noise.chevron(ctx)
    -- One chevron that turns, as a disclosure triangle does, instead of
    -- swapping symbols.
    return ui.box{ w = 22, h = 22, center = true,
        ui.box{ key = "listening-chevron", w = 12, h = 12, center = true,
            rotate = if noise.isOpen(ctx) then 90 else 0, animate = MOTION,
            look.glyph{ name = "chevron.right", w = 12, h = 12, color = "secondaryForeground" } } }
end

-- The AirPods row's click while they are the output: opens or closes the band.
function noise.toggle(next)
    next.state.listeningOpen = not (next.state.listeningOpen == true)
end

-- What to show for `field`: the newer of the helper's reading and what a
-- Flex command last set, unless a row clicked a moment ago is still pending.
local function shown(ctx: Context, reading: any, field: string): string?
    local set = vars.read(ctx, "mullion.airpodsSet")
    local value = reading[field]
    if type(set) == "table" and type(set[field]) == "string" and type(set.at) == "number"
        and type(reading.at) == "number" and set.at >= reading.at then
        value = set[field]
    end
    local pendingMap = ctx.state.listeningPending
    local pending = if type(pendingMap) == "table" then pendingMap[field] else nil
    if type(pending) == "table" and pending.value ~= value
        and os.clock() - pending.at <= PENDING then
        return pending.value
    end
    return value
end

-- A band row's entrance, the nth from the top.
local function entrance(n: number): Presence
    return { opacity = 0, dy = -4, delay = math.min(n * ROW_DELAY, 0.2), animate = MOTION }
end

-- One block of the band: its label and a menu row per entry.
local function block(ctx: Context, band: { [any]: any }, inner: number, title: string, field: string,
    command: string, entries: { any }, current: string?)
    band[#band + 1] = ui.row{ key = field .. ":label", w = inner, pad = 3, appear = entrance(#band),
        look.sectionLabel(title, inner - 6) }
    for _, entry in entries do
        local on = entry.id == current
        local key = field .. ":" .. entry.id
        band[#band + 1] = ui.row(glass.menuRow(ctx, { key = key, w = inner, gap = 0, pad = 0,
            appear = entrance(#band),
            onClick = function(next)
                if type(next.state.listeningPending) ~= "table" then
                    next.state.listeningPending = {}
                end
                next.state.listeningPending[field] = { value = entry.id, at = os.clock() }
                omniwm.invokeFlexCommand(command .. entry.id)
            end,
            ui.box{ w = 6, h = 1 },
            ui.row{ gap = 6, grow = 1,
                look.glyph{ name = "checkmark", size = 11, weight = "semibold", w = 12, h = 12,
                    color = "foreground", opacity = if on then 1 else 0 },
                look.glyph{ name = entry.symbol, w = 16, h = 14, color = "secondaryForeground" },
                look.text{ text = entry.name, size = 13, weight = "medium", grow = 1, maxWidth = inner - 56 } },
            ui.box{ w = 6, h = 1 } }, key))
    end
end

-- The band, or nil when it does not apply or is closed.
function noise.section(ctx, width: number): any?
    local reading = noise.reading(ctx)
    if not reading or not noise.isOpen(ctx) then
        return nil
    end
    local supported: { [string]: boolean } = {}
    for _, id in reading.modes do
        supported[id] = true
    end
    local modes = {}
    for _, entry in MODES do
        if supported[entry.id] then
            modes[#modes + 1] = entry
        end
    end
    local inner = width - 2 * BAND_PAD
    -- It grows down from the AirPods row and folds back up into it.
    local band: { [any]: any } = { key = "listening-mode", w = width, gap = 0, pad = BAND_PAD, center = false,
        radius = look.radius(12), fill = "foreground/0.05", animate = MOTION,
        appear = { opacity = 0, scale = 0.96, anchor = { x = 0.5, y = 0 }, animate = MOTION },
        exit = { opacity = 0, scale = 0.96, anchor = { x = 0.5, y = 0 }, animate = MOTION } }
    block(ctx, band, inner, "Listening Mode", "mode", "mullion-airpods-", modes, shown(ctx, reading, "mode"))
    -- Conversation Awareness needs version 2 of the commands, and AirPods
    -- that report it.
    local commands = vars.read(ctx, "mullion.airpodsCommands", STALE)
    local awareness = shown(ctx, reading, "conversationAwareness")
    if type(commands) == "table" and type(commands.version) == "number" and commands.version >= 2
        and (awareness == "on" or awareness == "off") then
        band[#band + 1] = ui.box{ key = "awareness:gap", w = inner, h = 6 }
        block(ctx, band, inner, "Conversation Awareness", "conversationAwareness", "mullion-airpods-ca-",
            AWARENESS, awareness)
    end
    return ui.column(band)
end

return table.freeze(noise)
