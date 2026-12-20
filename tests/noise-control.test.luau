-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for styles/mullion/lib/mullion/listening.luau, what the AirPods
-- listening band (noise-control.luau) shows: when the helper's reading
-- applies, and which mode a row shows. noise-control.luau itself builds on
-- lib/look.luau and so on OmniWM's skin, which the CLI cannot load.
-- Run: luau tests/noise-control.test.luau
--
-- OmniShell's json global is stood in for as in tests/power.test.luau: the
-- CLI's globals are read-only, so vars.read gets it as its environment.

local test = require("./check")
local vars = require("../styles/mullion/lib/mullion/vars")
local listening = require("../styles/mullion/lib/mullion/listening")

local DECODED = {}

local function value(text: string, decoded)
    DECODED[text] = decoded
    return text
end

-- selene: allow(global_usage) -- the stubbed environment falls back to the real globals
local env = setmetatable({
    json = test.json(DECODED),
}, { __index = _G })
setfenv(vars.read, env)

local check = test.check

local NOW = os.time()
local AIRPODS = { name = "AirPods Pro", default = true, transport = "bluetooth", kind = "airpodspro" }
local SPEAKERS = { name = "MacBook Pro Speakers", default = true, transport = "builtIn", kind = "speaker" }

local function context(values, output)
    local data = { vars = values, outputs = { output } }
    return {
        data = data,
        state = {},
        select = function(key: string, ...)
            local found = data[key]
            for _, part in { ... } do
                if type(found) ~= "table" then
                    return nil
                end
                found = found[part]
            end
            return found
        end,
    }
end

local commands = value("commands", { version = 2, at = NOW })
local helper = value("helper", {
    mode = "transparency",
    modes = { "off", "transparency", "noise-cancellation" },
    conversationAwareness = "on",
    device = "AirPods Pro",
    at = NOW - 10,
})

-- ---- listening.reading ----

do
    local reading =
        listening.reading(context({ ["mullion.airpodsCommands"] = commands, ["mullion.airpods"] = helper }, AIRPODS))
    check("reading applies", reading ~= nil, true)
    check("modes filtered, in menu order", reading and #reading.modes, 3)
    check("first mode", reading and reading.modes[1].id, "off")
    check("last mode", reading and reading.modes[3].id, "noise-cancellation")
    check("device kept", reading and reading.device, "AirPods Pro")
    check("helper's table untouched", DECODED.helper.modes[2], "transparency")
end

check("no commands: no band", listening.reading(context({ ["mullion.airpods"] = helper }, AIRPODS)), nil)
check("in panel without commands", listening.inPanel(context({}, AIRPODS)), false)
check("in panel with commands", listening.inPanel(context({ ["mullion.airpodsCommands"] = commands }, AIRPODS)), true)
check(
    "stale commands: no band",
    listening.reading(context({
        ["mullion.airpodsCommands"] = value("old commands", { version = 2, at = NOW - 3600 }),
        ["mullion.airpods"] = helper,
    }, AIRPODS)),
    nil
)
check(
    "not AirPods: no band",
    listening.reading(context({ ["mullion.airpodsCommands"] = commands, ["mullion.airpods"] = helper }, SPEAKERS)),
    nil
)
check(
    "another pair's reading: no band",
    listening.reading(
        context(
            { ["mullion.airpodsCommands"] = commands, ["mullion.airpods"] = helper },
            { name = "AirPods Max", default = true, transport = "bluetooth", kind = "airpodsmax" }
        )
    ),
    nil
)
check(
    "helper off: no band",
    listening.reading(
        context(
            { ["mullion.airpodsCommands"] = commands, ["mullion.airpods"] = value("helper off", { off = true }) },
            AIRPODS
        )
    ),
    nil
)
check(
    "pods-control error: no band",
    listening.reading(context({
        ["mullion.airpodsCommands"] = commands,
        ["mullion.airpods"] = value("helper error", { error = "no pods", mode = "off", modes = { "off" }, at = NOW }),
    }, AIRPODS)),
    nil
)
check(
    "unknown modes only: no band",
    listening.reading(context({
        ["mullion.airpodsCommands"] = commands,
        ["mullion.airpods"] = value("odd modes", { mode = "x", modes = { "x" }, at = NOW }),
    }, AIRPODS)),
    nil
)

-- ---- listening.shown ----

do
    local values = { ["mullion.airpodsCommands"] = commands, ["mullion.airpods"] = helper }
    local ctx = context(values, AIRPODS)
    local reading = listening.reading(ctx)
    check("helper's mode", listening.shown(ctx, reading, "mode"), "transparency")

    -- What a Flex command set after the helper's reading wins; before it, not.
    values["mullion.airpodsSet"] = value("set newer", { mode = "noise-cancellation", at = NOW })
    check("newer set wins", listening.shown(ctx, reading, "mode"), "noise-cancellation")
    check("set of another field ignored", listening.shown(ctx, reading, "conversationAwareness"), "on")
    values["mullion.airpodsSet"] = value("set older", { mode = "off", at = NOW - 60 })
    check("older set loses", listening.shown(ctx, reading, "mode"), "transparency")

    -- A row clicked a moment ago shows until it is confirmed or PENDING passes.
    values["mullion.airpodsSet"] = nil
    ctx.state.listeningPending = { mode = { value = "off", at = os.clock() } }
    check("pending click wins", listening.shown(ctx, reading, "mode"), "off")
    ctx.state.listeningPending = { mode = { value = "off", at = os.clock() - listening.PENDING - 1 } }
    check("lapsed click", listening.shown(ctx, reading, "mode"), "transparency")
    -- Pending over a newer set, too: the click came after it.
    values["mullion.airpodsSet"] = value("set newer", { mode = "noise-cancellation", at = NOW })
    ctx.state.listeningPending = { mode = { value = "off", at = os.clock() } }
    check("pending over set", listening.shown(ctx, reading, "mode"), "off")
    ctx.state.listeningPending = { mode = { value = "noise-cancellation", at = os.clock() } }
    check("confirmed click", listening.shown(ctx, reading, "mode"), "noise-cancellation")
end

test.done("noise-control")
