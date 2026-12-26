-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for styles/mullion/lib/mullion/control-center.luau: which detail
-- the one-page sheet shows (controlCenter.detail), and the Dim Inactive
-- Windows tile's state (controlCenter.dimming): the helper's
-- mullion.dimming reading, and a click that holds the tile until the
-- reading changes or DIM_HOLD (10 s) passes; without a reading, or with one
-- older than DIM_STALE, unknown. And the Bluetooth detail's batteries
-- (controlCenter.bluetoothModel): AirPods show their lower bud.
-- Run: luau tests/control-center.test.luau
--
-- OmniShell's json and omniwm globals are stood in for as in
-- tests/power.test.luau: the CLI's globals are read-only, so the functions
-- under test get them as their environment.

local test = require("./check")
local vars = require("../styles/mullion/lib/mullion/vars")
local controlCenter = require("../styles/mullion/lib/mullion/control-center")

local DECODED = {}
local ran: { string } = {}

local function value(text: string, decoded)
    DECODED[text] = decoded
    return text
end

-- selene: allow(global_usage) -- the stubbed environment falls back to the real globals
local env = setmetatable({
    json = test.json(DECODED),
    omniwm = {
        run = function(command: string)
            ran[#ran + 1] = command
        end,
    },
}, { __index = _G })
setfenv(vars.read, env)
setfenv(controlCenter.dimming, env)

local check = test.check

local function context(values)
    local data = { vars = values }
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

-- The details a module opens; anything else, an old tab name included,
-- is the Overview, and is dropped from the state.
for _, name in { "wifi", "bluetooth", "media", "sound", "displays" } do
    check("detail " .. name, controlCenter.detail({ overviewDetail = name }), name)
end
for _, stale in { "system", "calendar", "weather", "audio", "overview", 3 } do
    local state = { overviewDetail = stale }
    check("stale " .. tostring(stale), controlCenter.detail(state), nil)
    check("stale dropped " .. tostring(stale), state.overviewDetail, nil)
end
check("no detail", controlCenter.detail({}), nil)

-- Pressing the bar button while the popover is closed (the sheet has not
-- rendered for over 1.5 s) resets Control Center to the Overview; a press
-- while it is open (it closes the popover) and the release change nothing.
do
    local owner = { state = { overviewDetail = "sound", ccTitleHover = "sound", ccAliveAt = 100 } }
    controlCenter.reset(owner, { phase = "down" }, 101)
    check("reset: open keeps", owner.state.overviewDetail, "sound")
    controlCenter.reset(owner, { phase = "up" }, 200)
    check("reset: up keeps", owner.state.overviewDetail, "sound")
    controlCenter.reset(owner, { phase = "down" }, 102)
    check("reset: closed clears", owner.state.overviewDetail, nil)
    check("reset: hover cleared", owner.state.ccTitleHover, nil)
    local fresh = { state = { overviewDetail = "displays" } }
    controlCenter.reset(fresh, { phase = "down" }, 5)
    check("reset: never shown clears", fresh.state.overviewDetail, nil)
end

-- Nothing to set: Dimmerly is offered where it helps. It is reached on this
-- Mac only.
local settings: any = require("../styles/mullion/widgets/control-center/settings")
check("no options", (settings :: any).options, nil)
check("connects to this Mac only", table.concat(settings.capabilities.network, ","), "127.0.0.1")

local on = value("on", { enabled = true })
local off = value("off", { enabled = false })
local stopped = value("stopped", { off = true, enabled = true })

check("no reading: unknown", (controlCenter.dimming(context({}))), nil)
check("reading on", (controlCenter.dimming(context({ ["mullion.dimming"] = on }))), true)
check("reading off", (controlCenter.dimming(context({ ["mullion.dimming"] = off }))), false)
check("helper stopped: unknown", (controlCenter.dimming(context({ ["mullion.dimming"] = stopped }))), nil)

-- A click flips the tile at once and runs OmniWM's toggle.
do
    local values = { ["mullion.dimming"] = off }
    local ctx = context(values)
    local _, toggle = controlCenter.dimming(ctx)
    toggle(ctx)
    check("toggle runs", ran[#ran], "toggle-inactive-dimming")
    check("flipped at once", (controlCenter.dimming(ctx)), true)
    -- The helper's reading changes: it rules again, and the click ends.
    values["mullion.dimming"] = on
    check("confirmed", (controlCenter.dimming(ctx)), true)
    check("confirmed: click ended", ctx.state.ccDim, nil)
    -- Turned off another way within DIM_HOLD: the reading shows, not the
    -- click, though the reading is back to what it was before the click.
    values["mullion.dimming"] = off
    check("off again", (controlCenter.dimming(ctx)), false)
end

-- A reading that does not change (a helper that stopped without saying so)
-- holds the click for DIM_HOLD (10 s) only, then shows again.
do
    local ctx = context({ ["mullion.dimming"] = off })
    local _, toggle = controlCenter.dimming(ctx)
    toggle(ctx)
    ctx.state.ccDim.at -= 9
    check("held within DIM_HOLD", (controlCenter.dimming(ctx)), true)
    ctx.state.ccDim.at -= 2
    check("hold lapses", (controlCenter.dimming(ctx)), false)
end

-- Without any reading (no helper) a click still toggles dimming, but the
-- tile cannot know the result: it stays unknown rather than guess.
do
    local ctx = context({})
    local _, toggle = controlCenter.dimming(ctx)
    local before = #ran
    toggle(ctx)
    check("no reading: toggle runs", #ran, before + 1)
    check("no reading: no guess", ctx.state.ccDim, nil)
    check("no reading: still unknown", (controlCenter.dimming(ctx)), nil)
end

-- A click made with a reading, then the helper's value goes away: the
-- click is not kept as if it were the truth.
do
    local values = { ["mullion.dimming"] = off }
    local ctx = context(values)
    local _, toggle = controlCenter.dimming(ctx)
    toggle(ctx)
    values["mullion.dimming"] = nil
    check("reading gone: unknown", (controlCenter.dimming(ctx)), nil)
    check("reading gone: click ended", ctx.state.ccDim, nil)
end

-- When the helper's once-a-minute mullion.menubar is older than DIM_STALE,
-- the helper died without publishing "off": the dimming reading counts as
-- none. An old dimming reading alone is fine (it goes out on change only).
do
    local now = os.time()
    local alive = value("menubar fresh", { at = now })
    local dead = value("menubar old", { at = now - controlCenter.DIM_STALE - 10 })
    local dimOn = value("dim on", { enabled = true })
    check(
        "helper alive",
        (controlCenter.dimming(context({ ["mullion.dimming"] = dimOn, ["mullion.menubar"] = alive }))),
        true
    )
    check(
        "helper gone: unknown",
        (controlCenter.dimming(context({ ["mullion.dimming"] = dimOn, ["mullion.menubar"] = dead }))),
        nil
    )
end

-- Keep Awake tile: off, on until turned off, and a timed run's expiry in
-- the user's 12- or 24-hour clock ("jmm"); a click turns it on or off.
do
    local function awakeCtx(awake)
        local ctx = context({})
        ctx.data.awake = awake
        -- A 12-hour user's ctx.format.date: "jmm" gives "9:30 PM".
        ctx.format = {
            date = function(seconds: number, template: string)
                return if template == "jmm" then os.date("!%I:%M %p", seconds) else nil
            end,
        }
        return ctx
    end
    local asleep = controlCenter.keepAwake(awakeCtx(nil))
    check("awake: none is off", asleep.on, false)
    check("awake: off subtitle", asleep.subtitle, "Off")
    check("awake: off click", asleep.command, "session awake on")
    local awake = controlCenter.keepAwake(awakeCtx({ on = true }))
    check("awake: on subtitle", awake.subtitle, "On")
    check("awake: on click", awake.command, "session awake off")
    check("awake: on help", awake.help, "Keep Awake: On. Click to turn off")
    local expiry = 1797629400
    local timed = controlCenter.keepAwake(awakeCtx({ on = true, ["until"] = expiry }))
    check("awake: timed subtitle", timed.subtitle, "Until " .. os.date("!%I:%M %p", expiry))
    local stale = controlCenter.keepAwake(awakeCtx({ on = false, ["until"] = expiry }))
    check("awake: off ignores until", stale.subtitle, "Off")
end

-- Bluetooth detail: a device's battery, AirPods by their lower bud (they
-- report left, right and case, no battery), none while disconnected.
do
    local ctx = context({})
    ctx.data.bluetooth = {
        access = "granted",
        power = true,
        devices = {
            { name = "AirPods Pro", kind = "headphones", connected = true, left = 80, right = 15, case = 60 },
            { name = "One Bud", kind = "headphones", connected = true, right = 40 },
            { name = "Magic Mouse", kind = "other", connected = true, battery = 55 },
            { name = "Keyboard", kind = "keyboard", connected = false, battery = 90 },
        },
    }
    ctx.format = {
        percent = function(fraction: number)
            return string.format("%d%%", math.round(fraction * 100))
        end,
    }
    local m = controlCenter.bluetoothModel(ctx)
    check("bt devices", #m.devices, 4)
    check("AirPods: lower bud", m.devices[1].battery, 15)
    check("AirPods: text", m.devices[1].batteryText, "15%")
    check("AirPods: low", m.devices[1].lowBattery, true)
    check("one bud", m.devices[2].battery, 40)
    check("plain battery", m.devices[3].battery, 55)
    check("plain battery not low", m.devices[3].lowBattery, false)
    check("disconnected: none", m.devices[4].battery, nil)
    check("disconnected: no text", m.devices[4].batteryText, nil)
end

-- Tooltips of the Dark Mode and Night Shift toggles: the state, then what a
-- click does, in at most 75 characters, on a Mac with a battery (circles)
-- and without (capsules). Rendered through the fake host.
do
    local host = require("./host")
    local cc = host.lib("mullion/control-center")
    -- The first status colour or fixed (hex) one in a tree, or nil.
    local function statusColor(node: any): string?
        for _, child in node do
            local found = if type(child) == "table" then statusColor(child) else nil
            if type(child) == "string" then
                for _, color in { "warning", "error", "success", "#" } do
                    if string.sub(child, 1, #color) == color then
                        found = child
                    end
                end
            end
            if found then
                return found
            end
        end
        return nil
    end
    local function tips(data: { [string]: any })
        local tree = cc.panel(host.ctx(data), {}, 0, 0)
        local dark = host.find(tree, "dark-mode")
        local night = host.find(tree, "night-shift")
        check("dark mode tile", dark ~= nil, true)
        check("night shift tile", night ~= nil, true)
        check("dark help short", #dark.help <= 75, true)
        check("night help short", #night.help <= 75, true)
        return dark.help, night.help
    end
    for _, laptop in { true, false } do
        local where = if laptop then "laptop " else "desktop "
        local base = { battery = if laptop then 80 else nil }
        local function data(extra: { [string]: any }): { [string]: any }
            local d = table.clone(base)
            for k, v in extra do
                d[k] = v
            end
            return d
        end
        local dark, night = tips(data({ appearance = "dark", nightShift = { available = true, enabled = true } }))
        check(where .. "dark on", dark, "Dark Mode: On. Click to turn off")
        check(where .. "night on", night, "Night Shift: On. Click to turn off")
        -- A mode, not a problem: no status colour, amber above all.
        local shifted = data({ nightShift = { available = true, enabled = true } })
        local tile = host.find(cc.panel(host.ctx(shifted), {}, 0, 0), "night-shift")
        check(where .. "night on: accent only", statusColor(tile), nil)
        dark, night = tips(data({ appearance = "light", nightShift = { available = true, enabled = false } }))
        check(where .. "dark off", dark, "Dark Mode: Off. Click to turn on")
        check(where .. "night off", night, "Night Shift: Off. Click to turn on")
        _, night = tips(data({ nightShift = { available = false } }))
        check(where .. "night unavailable", night, "Night Shift: Unavailable")
    end
end

-- The Mac's battery takes the same colours as everywhere else (power.tint):
-- red at 10 % and below, orange to 20 %, else green, and green on power.
do
    local host = require("./host")
    local cc = host.lib("mullion/control-center")
    for _, case in
        { { 80, false, "success" }, { 20, false, "warning" }, { 10, false, "error" }, { 5, true, "success" } }
    do
        local level, charging, want = case[1] :: number, case[2] :: boolean, case[3] :: string
        local tree = cc.panel(host.ctx({ battery = level, charging = charging }), {}, 0, 0)
        local tile = host.find(tree, "cc-battery")
        check(string.format("battery %d%s", level, if charging then " charging" else ""), tile and tile[1].fill, want)
    end
    -- Beside the four toggle circles the tile was 44 pt, too narrow for its
    -- badge and "80%": it takes its own full-width row.
    local tree = cc.panel(host.ctx({ battery = 80 }), {}, 0, 0)
    local tile = host.find(tree, "cc-battery")
    local card = host.find(tree, "cc-now-playing")
    check("battery tile full width", tile and tile.w, card and card.w)
end

-- A clickable module steps up from its card's fill: hover was set before the
-- fill, so it fell back to the fixed one, invisible on a Light Mode card.
do
    local host = require("./host")
    local cc = host.lib("mullion/control-center")
    local glass = host.lib("mullion/glass")
    for _, appearance in { "light", "dark" } do
        local ctx = host.ctx({ appearance = appearance })
        local tile = host.find(cc.panel(ctx, {}, 0, 0), "dark-mode")
        local hover, press = glass.raise(glass.cardFill(ctx))
        check(appearance .. " module hover", tile and tile.hover, hover)
        check(appearance .. " module press", tile and tile.pressFill, press)
    end
end

test.done("control-center")
