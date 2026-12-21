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
-- "mullion-airpods-<mode>", "mullion-airpods-ca-on" and
-- "mullion-airpods-ca-off". Noise control moves here once those commands
-- load; until then it stays the orb on the bar (airpods.luau). Shell values
-- it reads:
--   mullion.airpods          the helper's reading: mode, modes,
--                            conversationAwareness ("on" or "off"), at
--   mullion.airpodsSet       what a Flex command just set (mode or
--                            conversationAwareness) and when, so the row
--                            moves before the helper reads it again
--   mullion.airpodsCommands  the commands' version, set when they load;
--                            with "at" (the recipe flex/mullion-airpods
--                            renews it every minute) it lapses after STALE in listening.luau

local look = require("../look")
local glass = require("./glass")
local listening = require("./listening")
local service = require("./service")

local noise = {}

local shown = listening.shown

local AWARENESS = {
    { id = "off", name = "Off", symbol = "person.wave.2" },
    { id = "on", name = "On", symbol = "person.wave.2.fill" },
}

-- The band's inset around its rows.
local BAND_PAD = 4
-- Opening and closing: the band and the rows after it glide to their new
-- places, and the band's rows fade in from above one after another, each
-- ROW_DELAY after the last.
local MOTION = glass.GENTLE
local ROW_DELAY = 0.018

-- Whether the band is open (a click on the AirPods row); closed at first.
local function isOpen(ctx): boolean
    return ctx.state.listeningOpen == true
end

-- The chevron on the AirPods row: down while the band is open. The whole
-- row opens and closes it (noise.toggle), so the chevron only shows which.
function noise.chevron(ctx)
    -- One chevron that turns, as a disclosure triangle does, instead of
    -- swapping symbols.
    return ui.box {
        w = 22,
        h = 22,
        center = true,
        ui.box {
            key = "listening-chevron",
            w = 12,
            h = 12,
            center = true,
            rotate = if isOpen(ctx) then 90 else 0,
            animate = MOTION,
            look.glyph { name = "chevron.right", w = 12, h = 12, color = "secondaryForeground" },
        },
    }
end

-- The AirPods row's subtitle: the listening mode in use while the band is
-- closed, as the macOS Sound menu shows it; nil while open or unknown.
function noise.subtitle(ctx): string?
    local reading = listening.reading(ctx)
    if not reading or isOpen(ctx) then
        return nil
    end
    local mode = shown(ctx, reading, "mode")
    for _, entry in reading.modes do
        if entry.id == mode then
            return entry.name
        end
    end
    return nil
end

-- The AirPods row's click while they are the output: opens or closes the band.
function noise.toggle(next)
    next.state.listeningOpen = not (next.state.listeningOpen == true)
end

-- A band row's entrance, the nth from the top.
local function entrance(n: number): Presence
    return { opacity = 0, dy = -4, delay = math.min(n * ROW_DELAY, 0.2), animate = MOTION }
end

-- One block of the band: its label and a menu row per entry.
local function block(
    band: { [any]: any },
    inner: number,
    title: string,
    field: string,
    command: string,
    entries: { any },
    current: string?
)
    band[#band + 1] = ui.row {
        key = field .. ":label",
        w = inner,
        pad = 3,
        appear = entrance(#band),
        look.sectionLabel(title, inner - 6),
    }
    for _, entry in entries do
        local on = entry.id == current
        local key = field .. ":" .. entry.id
        band[#band + 1] = ui.row(glass.pressable({
            key = key,
            w = inner,
            h = glass.MENU.rowH,
            gap = 0,
            pad = 0,
            radius = glass.MENU.rowRadius,
            hover = glass.HOVER,
            appear = entrance(#band),
            onClick = function(next)
                -- First, as OmniWM may refuse it with an error: then no tick
                -- moves to a mode that was never asked for.
                omniwm.invokeFlexCommand(command .. entry.id)
                if type(next.state.listeningPending) ~= "table" then
                    next.state.listeningPending = {}
                end
                next.state.listeningPending[field] = { value = entry.id, at = os.clock() }
                -- Redraw once the click stops pending (listening.shown), in
                -- case no new reading arrives to do it: the widget redraws
                -- on timed updates only once a minute.
                local state = next.state
                service.rearm(state, "listeningPendingTimer", listening.PENDING + 0.05, function()
                    state.listeningPendingWoke = os.clock()
                end)
            end,
            ui.box { w = 6, h = 1 },
            ui.row {
                gap = 6,
                grow = 1,
                look.glyph {
                    name = "checkmark",
                    size = 11,
                    weight = "semibold",
                    w = 12,
                    h = 12,
                    color = "foreground",
                    opacity = if on then 1 else 0,
                },
                look.glyph { name = entry.symbol, w = 16, h = 14, color = "secondaryForeground" },
                look.rowTitle { text = entry.name, grow = 1, maxWidth = inner - 56 },
            },
            ui.box { w = 6, h = 1 },
        }, glass.PRESS_ROW))
    end
end

-- The band, or nil when it does not apply or is closed.
function noise.section(ctx, width: number): any?
    local reading = listening.reading(ctx)
    if not reading or not isOpen(ctx) then
        return nil
    end
    local inner = width - 2 * BAND_PAD
    -- It grows down from the AirPods row and folds back up into it.
    local band: { [any]: any } = {
        key = "listening-mode",
        w = width,
        gap = 0,
        pad = BAND_PAD,
        center = false,
        radius = glass.RADIUS.card,
        fill = glass.cardFill(ctx),
        animate = MOTION,
        appear = { opacity = 0, scale = 0.96, anchor = { x = 0.5, y = 0 }, animate = MOTION },
        exit = { opacity = 0, scale = 0.96, anchor = { x = 0.5, y = 0 }, animate = MOTION },
    }
    block(band, inner, "Listening Mode", "mode", "mullion-airpods-", reading.modes, shown(ctx, reading, "mode"))
    -- Conversation Awareness, on AirPods that report it.
    local awareness = shown(ctx, reading, "conversationAwareness")
    if awareness == "on" or awareness == "off" then
        band[#band + 1] = ui.box { key = "awareness:gap", w = inner, h = 6 }
        block(
            band,
            inner,
            "Conversation Awareness",
            "conversationAwareness",
            "mullion-airpods-ca-",
            AWARENESS,
            awareness
        )
    end
    return ui.column(band)
end

return table.freeze(noise)
