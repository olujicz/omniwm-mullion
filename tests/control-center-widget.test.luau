-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for the Displays detail of Control Center (styles/mullion/widgets/
-- control-center) and its Display pill: OmniWM's own brightness, and
-- external monitors through Dimmerly's Local Control
-- (lib/mullion/dimmerly.luau), answered by the fake in dimmerly.luau.
-- Dimmerly is optional: nothing connects to it until the user clicks Connect.
-- Run: zsh tests/sources.zsh && luau tests/control-center-widget.test.luau

local host = require("./host")
local dimmerly = require("./dimmerly")
local widget = host.widget("control-center")
local controlCenter = host.lib("mullion/control-center")

local PHILIPS = "3F443FF9-07FC-47CC-8AAA-EC03D66242E8"
local BUILT_IN = "11111111-2222-3333-4444-555555555555"
local URL = "http://127.0.0.1:47321/v1/displays"
-- A key Dimmerly gave out earlier.
local KEY = string.rep("ab", 32)

-- OmniWM's reading on a Mac whose only display is a DDC monitor, which
-- DisplayServices cannot set.
local function clamshell()
    return { available = false, displays = { { id = PHILIPS, name = "PHL 276E8V", value = 0, available = false } } }
end

local function displaysCtx(brightness)
    local ctx = host.ctx({ brightness = brightness })
    ctx.state.overviewDetail = "displays"
    return ctx
end

local function slider(ctx, id: string)
    return host.find(widget.popout(ctx), "display-brightness-" .. id)
end

-- Whether its thumb is the glass lens of a drag.
local function held(ctx, id: string): boolean
    return host.find(widget.popout(ctx), "display-brightness-" .. id .. ":thumb-glass").opacity == 1
end

local function release(node, ctx, value: number)
    node.onChange(ctx, { phase = "began", value = value })
    node.onChange(ctx, { phase = "ended", value = value })
end

local function count(kind: string): number
    local n = 0
    for _, call in host.calls do
        if call[1] == kind then
            n += 1
        end
    end
    return n
end

local function answer(index: number, displays)
    host.http[index]({ ok = true, status = 200, json = { version = 1, displays = displays } })
end

-- Not connected: no request to Dimmerly, and the monitor stays
-- "Unavailable", as macOS alone leaves it, with Connect under it. A Mac whose
-- displays macOS can all set, or that reports none yet, hears nothing of it.
do
    host.reset()
    local ctx = displaysCtx(clamshell())
    host.check("off: no slider", slider(ctx, PHILIPS), nil)
    host.check("off: no request", count("http"), 0)
    host.check("off: offers to connect", host.find(widget.popout(ctx), "dimmerly-status") ~= nil, true)
    local settable = displaysCtx({
        available = true,
        mainDisplayId = BUILT_IN,
        value = 50,
        displays = { { id = BUILT_IN, name = "Built-in Retina Display", value = 50, available = true } },
    })
    host.check("all settable: not offered", host.find(widget.popout(settable), "dimmerly-status"), nil)
    host.check("no reading: not offered", host.find(widget.popout(displaysCtx(nil)), "dimmerly-status"), nil)
end

-- Connected: one read per DIMMERLY_POLL while the sheet is drawn;
-- Dimmerly's answer gives the monitor a slider at its level.
do
    host.reset()
    host.clock = 100
    host.store.dimmerlyKey = KEY
    local ctx = displaysCtx(clamshell())
    host.check("on: unanswered, no slider yet", slider(ctx, PHILIPS), nil)
    host.check("on: reads Dimmerly", host.calls[1] and host.calls[1][3], URL)
    widget.popout(ctx)
    host.check("on: one read at a time", count("http"), 1)
    answer(1, { { uuid = PHILIPS, name = "PHL 276E8V", brightness = 66, builtIn = false } })
    local node = slider(ctx, PHILIPS)
    host.check("on: slider", node ~= nil, true)
    host.check("on: level", node and node.value, 0.66)
    -- Extras, here in Control Center, then has nothing left to open.
    ctx.state.overviewDetail = "extras"
    local listed = widget.popout(ctx)
    host.check("on: Extras lists Dimmerly", host.find(listed, "extras-dimmerly") ~= nil, true)
    host.check("on: Extras says it is ready", host.find(listed, "extras-action-dimmerly"), nil)
    ctx.state.overviewDetail = "displays"

    -- Releasing it sends the level to Dimmerly, not to OmniWM.
    release(node, ctx, 0.4)
    local put = host.calls[#host.calls]
    host.check("release: PUT", put[2], "PUT")
    host.check("release: url", put[3], URL .. "/" .. PHILIPS)
    host.check("release: body", put[4], '{"brightness":40}')
    host.check("release: not OmniWM", count("run"), 0)
    -- Dimmerly's answer is the new level (it keeps displays at 10 % or more).
    host.http[#host.http]({ ok = true, status = 200, json = { uuid = PHILIPS, brightness = 40 } })
    host.clock += 2 -- past the released level's hold
    host.check("release: settles on Dimmerly's answer", slider(ctx, PHILIPS).value, 0.4)

    -- Dimmerly stops answering: after DIMMERLY_STALE the monitor is
    -- "Unavailable" again rather than a slider that does nothing.
    host.clock += 11
    host.check("stale: slider gone", slider(ctx, PHILIPS), nil)
end

-- Something else answering on Dimmerly's port: a uuid that isn't one gets
-- no slider, so it never goes into a request's path.
do
    host.reset()
    host.clock = 150
    host.store.dimmerlyKey = KEY
    local ctx = displaysCtx(clamshell())
    widget.popout(ctx)
    answer(1, { { uuid = "../pairings?x", name = "Fake", brightness = 50, builtIn = false } })
    host.check("bad uuid: no slider", slider(ctx, "../pairings?x"), nil)
    host.check("bad uuid: monitor still unavailable", slider(ctx, PHILIPS), nil)
end

-- A display macOS can set stays with OmniWM even when Dimmerly lists it.
do
    host.reset()
    host.clock = 200
    host.store.dimmerlyKey = KEY
    local brightness = {
        available = true,
        mainDisplayId = BUILT_IN,
        value = 50,
        displays = { { id = BUILT_IN, name = "Built-in Retina Display", value = 50, available = true } },
    }
    local ctx = displaysCtx(brightness)
    widget.popout(ctx)
    answer(1, { { uuid = BUILT_IN, name = "Built-in", brightness = 80, builtIn = true } })
    local node = slider(ctx, BUILT_IN)
    host.check("native: OmniWM's level", node and node.value, 0.5)
    release(node, ctx, 0.7)
    host.check("native: OmniWM sets it", host.calls[#host.calls][2], "brightness display " .. BUILT_IN .. " set 70")
    host.check("native: no PUT", count("http"), 1)
    -- A drag here ends a scroll run on the Display pill, as a drag there does.
    ctx.state["ccBrightnessHud-" .. BUILT_IN .. "Target"] = 40
    release(node, ctx, 0.6)
    host.check("native: drag ends a scroll run", ctx.state["ccBrightnessHud-" .. BUILT_IN .. "Target"], nil)
end

-- While a display's slider is dragged it shows as dragged (the thumb's glass
-- lens), and only that display's.
do
    host.reset()
    host.clock = 250
    local ctx = displaysCtx({
        available = true,
        mainDisplayId = BUILT_IN,
        value = 50,
        displays = {
            { id = BUILT_IN, name = "Built-in Retina Display", value = 50, available = true },
            { id = PHILIPS, name = "PHL 276E8V", value = 30, available = true },
        },
    })
    host.check("drag: at rest", held(ctx, BUILT_IN), false)
    local node = slider(ctx, BUILT_IN)
    node.onChange(ctx, { phase = "began", value = 0.6 })
    host.check("drag: held", held(ctx, BUILT_IN), true)
    host.check("drag: the other one isn't", held(ctx, PHILIPS), false)
    node.onChange(ctx, { phase = "ended", value = 0.6 })
    host.check("drag: let go", held(ctx, BUILT_IN), false)
end

-- Dragging sets the brightness before the release, in Displays and on the
-- Overview's pill.
do
    local function drag(where: string, find: (any) -> any)
        host.reset()
        host.clock = 260
        local display = { id = BUILT_IN, name = "Built-in", value = 50, available = true }
        local ctx = displaysCtx({ available = true, mainDisplayId = BUILT_IN, value = 50, displays = { display } })
        local node = find(ctx)
        node.onChange(ctx, { phase = "began", value = 0.6 })
        node.onChange(ctx, { phase = "changed", value = 0.7 })
        host.check(where .. ": set while dragged", count("run"), 2)
        host.check(where .. ": level", host.calls[#host.calls][2], "brightness display " .. BUILT_IN .. " set 70")
        node.onChange(ctx, { phase = "ended", value = 0.7 })
        host.check(where .. ": not again on release", count("run"), 2)
    end
    drag("live, Displays", function(ctx)
        return slider(ctx, BUILT_IN)
    end)
    drag("live, pill", function(ctx)
        return host.find(controlCenter.panel(ctx, { w = 308 }, 0, 0), "cc-display-brightness-" .. BUILT_IN)
    end)
end

-- Through Dimmerly a drag sends one level at a time, spaced so Dimmerly
-- writes each to the monitor, and always the last one.
do
    host.reset()
    host.clock = 270
    host.store.dimmerlyKey = KEY
    local ctx = displaysCtx(clamshell())
    widget.popout(ctx)
    answer(1, { { uuid = PHILIPS, name = "PHL 276E8V", brightness = 66, builtIn = false } })
    local node = slider(ctx, PHILIPS)
    local function put(index: number, brightness: number)
        host.http[index]({ ok = true, status = 200, json = { uuid = PHILIPS, brightness = brightness } })
    end
    node.onChange(ctx, { phase = "began", value = 0.6 })
    host.check("live, Dimmerly: first level at once", count("http"), 2)
    put(2, 60)
    node.onChange(ctx, { phase = "changed", value = 0.5 })
    node.onChange(ctx, { phase = "changed", value = 0.4 })
    host.fire(0.12)
    host.check("live, Dimmerly: the next one waits", count("http"), 2)
    host.fire(0.05)
    host.check("live, Dimmerly: then the latest, still dragged", count("http"), 3)
    host.check("live, Dimmerly: level", host.calls[#host.calls][4], '{"brightness":40}')
    node.onChange(ctx, { phase = "ended", value = 0.3 })
    host.fire(0.5)
    host.check("live, Dimmerly: one request at a time", count("http"), 3)
    put(3, 40)
    host.check("live, Dimmerly: the release goes out", host.calls[#host.calls][4], '{"brightness":30}')
    put(4, 30)
    host.fire(2)
    host.check("live, Dimmerly: settles", slider(ctx, PHILIPS).value, 0.3)
    host.check("live, Dimmerly: nothing more to send", count("run"), 0)
end

-- Displays spaces its sections like the other panels.
do
    local glass = host.lib("mullion/glass")
    local body = widget.popout(displaysCtx(clamshell()))[1].body
    host.check("displays: panel gap", body.gap, glass.PANEL_GAP)
    host.check("displays: label to list", body[1].gap, 2 * glass.CONTROL_GAP)
    host.check("displays: between displays", body[1][2].gap, glass.PANEL_GAP)
end

-- The Night Shift row switches it, with a toggle that shows its state; a Mac
-- without Night Shift has neither.
do
    -- The row, and its tooltip: a list row's is on the node around it.
    local function row(nightShift)
        local ctx = displaysCtx(clamshell())
        ctx.data.nightShift = nightShift
        local tooltip: string? = nil
        local function walk(node: any)
            if type(node.help) == "string" and string.match(node.help, "Night Shift") then
                tooltip = node.help
            end
            for _, child in ipairs(node) do
                if type(child) == "table" then
                    walk(child)
                end
            end
        end
        local tree = widget.popout(ctx)
        walk(tree[1].body)
        return host.find(tree, "displays-night-shift"), tooltip
    end
    local function toggle(node): boolean?
        for _, child in node do
            if type(child) == "table" and child.kind == "look.toggle" then
                return child[1]
            end
        end
        return nil
    end
    local on, help = row({ available = true, enabled = true })
    host.check("night shift on", toggle(on), true)
    host.check("night shift on: click", on.onClick, "night-shift off")
    host.check("night shift on: tooltip", help, "Night Shift: On. Click to turn off")
    local off = row({ available = true, enabled = false })
    host.check("night shift off", toggle(off), false)
    host.check("night shift off: click", off.onClick, "night-shift on")
    local none = row({ available = false })
    host.check("night shift unavailable: no toggle", toggle(none), nil)
    host.check("night shift unavailable: no click", none.onClick, nil)
end

-- The Overview's Display pill picks the monitor up from Dimmerly too.
do
    host.reset()
    host.clock = 300
    host.store.dimmerlyKey = KEY
    local ctx = host.ctx({ brightness = clamshell() })
    local panel = function()
        return controlCenter.panel(ctx, { w = 308 }, 0, 0)
    end
    host.check("pill: unavailable before an answer", host.find(panel(), "cc-display-brightness-" .. PHILIPS), nil)
    answer(1, { { uuid = PHILIPS, name = "PHL 276E8V", brightness = 30, builtIn = false } })
    local node = host.find(panel(), "cc-display-brightness-" .. PHILIPS)
    host.check("pill: slider", node ~= nil, true)
    release(node, ctx, 0.55)
    host.check("pill: PUT", host.calls[#host.calls][4], '{"brightness":55}')

    -- Scrolling sets the brightness over the slider only, not over the glyphs
    -- beside it.
    local function scrollable(tree: any): any
        if type(tree) ~= "table" then
            return nil
        elseif tree.onScroll and host.find(tree, "cc-display-brightness-" .. PHILIPS) then
            return tree
        end
        for _, child in tree do
            local found = scrollable(child)
            if found then
                return found
            end
        end
        return nil
    end
    local over = scrollable(panel())
    host.check("pill: scrolls over the slider", over ~= nil, true)
    host.check("pill: and nothing beside it", over and #over, 1)
end

-- Lid open, the monitor is the main display: the pill sets the monitor
-- (through Dimmerly), not the built-in display macOS can dim.
do
    host.reset()
    host.clock = 310
    host.store.dimmerlyKey = KEY
    local ctx = host.ctx({
        brightness = {
            available = false,
            value = 0,
            mainDisplayId = PHILIPS,
            displays = {
                { id = BUILT_IN, name = "Built-in", value = 50, available = true },
                { id = PHILIPS, name = "PHL 276E8V", value = 0, available = false },
            },
        },
    })
    local panel = function()
        return controlCenter.panel(ctx, { w = 308 }, 0, 0)
    end
    panel()
    answer(1, { { uuid = PHILIPS, name = "PHL 276E8V", brightness = 30, builtIn = false } })
    host.check("pill: the main display", host.find(panel(), "cc-display-brightness-" .. PHILIPS) ~= nil, true)
    host.check("pill: not the built-in one", host.find(panel(), "cc-display-brightness-" .. BUILT_IN), nil)
end

-- Connecting: a fresh Control Center, no key yet.
local function connecting(clock: number)
    host.reset()
    host.clock = clock
    local server = dimmerly.new(host)
    server.displays = { { uuid = PHILIPS, name = "PHL 276E8V", brightness = 66, builtIn = false } }
    local ctx = displaysCtx(clamshell())
    local function card()
        return host.find(widget.popout(ctx), "dimmerly-status")
    end
    -- The card's two lines, as "title | text".
    local function words(): string?
        local node = card()
        if not node then
            return nil
        end
        local column = node[2]
        return column[1][1].text .. " | " .. column[2][1].text
    end
    local function click()
        card().onClick(ctx)
    end
    return server, ctx, card, words, click
end

local CONNECT = "Connect Dimmerly… | "

-- Nothing is asked before the click, however long Control Center is open.
do
    local server, ctx, card, words = connecting(400)
    for _ = 1, 5 do
        host.check("connect: offered", words(), CONNECT .. "Dimmerly asks you to allow Mullion.")
        host.clock += 3
    end
    host.check("connect: no request by itself", count("http"), 0)
    local click = card().onClick
    click(ctx)
    click(ctx) -- a double click
    host.check("connect: one request", count("http"), 1)
    host.check("connect: names Mullion", host.calls[1][4], '{"name":"Mullion"}')
    host.check("connect: waiting", words(), "Waiting for Dimmerly… | Choose Allow in Dimmerly's window.")
    server.serve()
    words()
    host.check("waiting: not asked again within 2 s", count("http"), 1)
    host.clock += 2
    words()
    server.serve()
    host.check("waiting: still", words(), "Waiting for Dimmerly… | Choose Allow in Dimmerly's window.")
    host.check("waiting: no slider", slider(ctx, PHILIPS), nil)

    -- Control Center closed while the user answered: nothing is asked then,
    -- and the key is collected when it opens again.
    server.decide(true)
    host.clock += 100
    host.check("closed: no request", count("http"), 2)
    words()
    server.serve()
    local key = host.store.dimmerlyKey
    host.check("approved: key saved", key ~= nil and server.keys[key], true)
    host.clock += 2
    widget.popout(ctx)
    host.check("approved: sends the key", host.requests[#host.requests].headers.Authorization, "Bearer " .. key)
    server.serve()
    host.check("approved: card gone", words(), nil)
    release(slider(ctx, PHILIPS), ctx, 0.05)
    server.serve()
    host.clock += 2
    host.check("approved: sets the level", slider(ctx, PHILIPS).value, 0.1)

    -- Removed in Dimmerly: the key goes, and Connect is back.
    server.keys = {}
    widget.popout(ctx)
    server.serve()
    host.check("removed: key dropped", host.store.dimmerlyKey, nil)
    host.check("removed: says so", words(), CONNECT .. "Dimmerly no longer accepts Mullion's key.")
    host.check("removed: slider gone", slider(ctx, PHILIPS), nil)
    local asked = count("http")
    host.clock += 10
    words()
    host.check("removed: quiet until Connect", count("http"), asked)

    for _, call in host.calls do
        host.check("nothing logged", call[1] == "log", false)
    end
end

-- A set level refused with 401 drops the key as well, but not a newer key.
do
    local server, ctx, _, words = connecting(600)
    host.store.dimmerlyKey = KEY
    server.keys[KEY] = true
    widget.popout(ctx)
    server.serve()
    server.keys = {}
    release(slider(ctx, PHILIPS), ctx, 0.4)
    local newer = string.rep("cd", 32)
    host.store.dimmerlyKey = newer
    server.serve()
    host.check("late 401: newer key kept", host.store.dimmerlyKey, newer)
    host.fire(0.2)
    release(slider(ctx, PHILIPS), ctx, 0.5)
    server.serve()
    host.check("401 on PUT: key dropped", host.store.dimmerlyKey, nil)
    host.check("401 on PUT: says so", words(), CONNECT .. "Dimmerly no longer accepts Mullion's key.")
end

-- Answers out of order: the one to the latest request stays.
do
    local server, ctx = connecting(650)
    host.store.dimmerlyKey = KEY
    server.keys[KEY] = true
    local function level(): number
        host.clock += 1.5 -- past the released level's hold, before the next poll
        return slider(ctx, PHILIPS).value
    end
    local function put(brightness: number)
        return { ok = true, status = 200, json = { uuid = PHILIPS, brightness = brightness } }
    end
    local function list(brightness: number)
        return {
            ok = true,
            status = 200,
            json = {
                version = 1,
                displays = {
                    { uuid = PHILIPS, name = "PHL 276E8V", brightness = brightness, builtIn = false },
                },
            },
        }
    end
    widget.popout(ctx)
    server.serve()
    local node = slider(ctx, PHILIPS)
    release(node, ctx, 0.3)
    host.http[2](put(30))
    host.fire(0.2)
    release(node, ctx, 0.5)
    host.http[3](put(50))
    host.check("order: the last level", level(), 0.5)

    -- A level set while a poll is open: the poll's answer is the older one.
    host.clock += 2
    node = slider(ctx, PHILIPS)
    host.check("order: polls", count("http"), 4)
    release(node, ctx, 0.7)
    host.http[5](put(70))
    host.http[4](list(50))
    host.check("order: older list doesn't undo a level", level(), 0.7)

    -- The other way round: a level answered after a later poll.
    release(slider(ctx, PHILIPS), ctx, 0.8)
    host.clock += 2
    widget.popout(ctx)
    host.check("order: polls again", count("http"), 7)
    host.http[7](list(90))
    host.http[6](put(80))
    host.check("order: newer list kept", level(), 0.9)

    -- A level answered after the key changed.
    release(slider(ctx, PHILIPS), ctx, 0.4)
    local late = host.http[#host.http]
    host.store.dimmerlyKey = string.rep("ef", 32)
    late(put(40))
    host.check("order: answer for an old key dropped", level(), 0.9)
end

-- Denied, then paused, then offered again once the pause is over.
do
    local server, _, card, words, click = connecting(700)
    click()
    server.serve()
    server.decide(false)
    host.clock += 2
    words()
    server.serve()
    host.check("denied", words(), CONNECT .. "Dimmerly did not allow Mullion.")
    server.pausedFor = 120
    click()
    server.serve()
    host.check("paused", words(), "Dimmerly | Dimmerly takes no new requests right now. Try again in 2 minutes.")
    host.check("paused: no click", card().onClick, nil)
    host.clock += 121
    host.check("paused: over", words(), CONNECT .. "Dimmerly asks you to allow Mullion.")
end

-- Expired in Dimmerly, and forgotten by it.
do
    local server, _, _, words, click = connecting(1000)
    click()
    server.serve()
    server.pairing.status = "expired"
    host.clock += 2
    words()
    server.serve()
    host.check("expired", words(), CONNECT .. "The request ran out. Connect again.")

    click()
    server.serve()
    server.pairing = nil
    host.clock += 2
    words()
    server.serve()
    host.check("unknown request", words(), CONNECT .. "The request ran out. Connect again.")
end

-- The connection drops while the key is being delivered: asked again, and
-- the key is collected.
do
    local server, _, _, words, click = connecting(1010)
    click()
    server.serve()
    server.decide(true)
    server.lost = 1
    host.clock += 2
    words()
    server.serve()
    host.check("dropped: still waiting", words(), "Waiting for Dimmerly… | Choose Allow in Dimmerly's window.")
    host.check("dropped: no key yet", host.store.dimmerlyKey, nil)
    host.clock += 2
    words()
    server.serve()
    local key = host.store.dimmerlyKey
    host.check("dropped: key collected", key ~= nil and server.keys[key], true)
end

-- Dimmerly unreachable while waiting: asked until the request runs out, and
-- once it is back it no longer knows the request.
do
    local WAITING = "Waiting for Dimmerly… | Choose Allow in Dimmerly's window."
    local server, _, _, words, click = connecting(1020)
    click()
    server.serve()
    server.running = false
    host.clock += 2
    words()
    server.serve()
    host.check("unreachable: still waiting", words(), WAITING)
    server.running, server.pairing = true, nil
    host.clock += 2
    words()
    server.serve()
    host.check("unreachable: forgotten", words(), CONNECT .. "The request ran out. Connect again.")
end

-- Dimmerly can't check OmniWM's signature for a while: the request stays, is
-- asked about at the same pace, and the key is collected afterwards.
do
    local WAITING = "Waiting for Dimmerly… | Choose Allow in Dimmerly's window."
    local server, ctx, _, words, click = connecting(1030)
    click()
    server.serve()
    local id = server.pairing.id
    server.decide(true)
    server.checkable = false
    for round = 1, 3 do
        host.clock += 2
        words()
        words()
        host.check("unchecked: one poll at a time", count("http"), 1 + round)
        host.check("unchecked: same request", string.find(host.requests[1 + round].url, id, 1, true) ~= nil, true)
        server.serve()
        host.check("unchecked: still waiting", words(), WAITING)
    end
    server.checkable = true
    host.clock += 2
    words()
    server.serve()
    local key = host.store.dimmerlyKey
    host.check("unchecked: key collected", key ~= nil and server.keys[key], true)

    -- With a key: it is kept, and works again afterwards.
    server.checkable = false
    host.clock += 2
    words()
    server.serve()
    host.check("unchecked: key kept", host.store.dimmerlyKey, key)
    server.checkable = true
    host.clock += 2
    words()
    server.serve()
    host.check("unchecked: displays back", slider(ctx, PHILIPS) ~= nil, true)
end

-- It never can: the request ends at its own deadline (two minutes to answer
-- and five to collect the key), and nothing is asked after that.
do
    local server, _, _, words, click = connecting(1040)
    click()
    server.serve()
    server.checkable = false
    host.clock += 419
    words()
    server.serve()
    host.check("unchecked: until the deadline", words(), "Waiting for Dimmerly… | Choose Allow in Dimmerly's window.")
    host.clock += 2
    words()
    host.check("unchecked: ran out", words(), CONNECT .. "The request ran out. Connect again.")
    local asked = count("http")
    host.clock += 10
    words()
    host.check("unchecked: quiet after that", count("http"), asked)
end

-- Another app's request is open in Dimmerly.
do
    local server, _, _, words, click = connecting(1100)
    server.pairing = { id = KEY, status = "pending" }
    click()
    server.serve()
    host.check("busy", words(), "Dimmerly | Dimmerly is asking about another request. Try again in 2 minutes.")
end

-- OmniWM doesn't let Control Center connect to 127.0.0.1: says where to
-- allow it, before and after Mullion has a key.
do
    local server, ctx, _, words, click = connecting(1200)
    local ALLOW = "Allow 127.0.0.1 for Control Center in OmniWM: Settings > Permissions."
    server.refusal = "network_not_approved"
    click()
    server.serve()
    host.check("permission", words(), CONNECT .. ALLOW)
    local row = host.find(widget.popout(ctx), "dimmerly-permission")
    host.check("permission: opens Settings", row and row.onClick, "open-settings")
    server.refusal = "network_denied"
    click()
    server.serve()
    host.check("permission: denied", words(), CONNECT .. ALLOW)

    host.store.dimmerlyKey = KEY
    host.clock += 2
    words()
    server.serve()
    host.check("permission with a key", words(), "Dimmerly | " .. ALLOW)
    host.check("permission: key kept", host.store.dimmerlyKey, KEY)
end

-- Dimmerly quits with a key saved: says so once its displays are stale.
do
    local server, ctx, _, words = connecting(1300)
    host.store.dimmerlyKey = KEY
    server.keys[KEY] = true
    widget.popout(ctx)
    server.serve()
    server.running = false
    host.clock += 3
    words()
    server.serve()
    host.check("offline: slider kept for a moment", slider(ctx, PHILIPS) ~= nil, true)
    host.clock += 8
    words()
    server.serve()
    host.check("offline", words(), "Dimmerly | Dimmerly isn't running, or its Local Control is off.")
    host.check("offline: key kept", host.store.dimmerlyKey, KEY)
end

-- A level Dimmerly doesn't take: Displays says so and why, though the slider
-- is still there, until a level works or the note has had its time.
do
    local server, ctx, _, words = connecting(1350)
    host.store.dimmerlyKey = KEY
    server.keys[KEY] = true
    widget.popout(ctx)
    server.serve()
    host.check("set works: nothing to say", words(), nil)
    local FAILED = "Brightness Not Changed | "

    server.running = false
    release(slider(ctx, PHILIPS), ctx, 0.4)
    server.serve()
    host.check("set fails: slider kept", slider(ctx, PHILIPS) ~= nil, true)
    host.check("set fails: says so", words(), FAILED .. "Dimmerly isn't running, or its Local Control is off.")
    local function pillTitle(title: string): boolean
        local function has(node: any): boolean
            if type(node) ~= "table" then
                return node == title
            end
            for _, child in node do
                if has(child) then
                    return true
                end
            end
            return false
        end
        ctx.state.overviewDetail = nil
        local found = has(controlCenter.panel(ctx, { w = 308 }, 0, 0))
        ctx.state.overviewDetail = "displays"
        return found
    end
    host.check("set fails: the pill says so", pillTitle("Brightness Not Changed"), true)

    server.running = true
    host.fire(0.2)
    release(slider(ctx, PHILIPS), ctx, 0.5)
    server.serve()
    host.check("set works again: note gone", words(), nil)
    host.check("set works again: pill as before", pillTitle("Brightness Not Changed"), false)

    -- Only the last level counts: an older one fails while it waits.
    host.fire(0.2)
    local node = slider(ctx, PHILIPS)
    local first = #host.http + 1
    release(node, ctx, 0.6)
    release(node, ctx, 0.7)
    host.http[first]({ ok = false, status = 0, error = "timeout" })
    host.check("set fails: a later level is waiting", words(), nil)
    host.fire(0.2)
    host.http[first + 1]({ ok = true, status = 200, json = { uuid = PHILIPS, brightness = 70 } })
    host.check("set fails: the later level worked", words(), nil)
    server.answered = #host.http

    -- A poll answered in between doesn't hide it, and it goes away by itself.
    host.clock += 2
    release(slider(ctx, PHILIPS), ctx, 0.8)
    widget.popout(ctx)
    local poll, put = host.http[#host.http - 1], host.http[#host.http]
    put({ ok = false, status = 500, error = "http_status" })
    poll({
        ok = true,
        status = 200,
        json = { displays = { { uuid = PHILIPS, name = "PHL 276E8V", brightness = 70 } } },
    })
    server.answered = #host.http
    host.check("set fails, then a poll: says so", words(), FAILED .. "Dimmerly gave an unexpected answer.")
    host.clock += 9
    widget.popout(ctx)
    server.serve()
    host.clock += 2
    host.check("set fails: note goes away", words(), nil)
end

-- OmniWM can't delete the key Dimmerly refused: it is not sent again, and
-- Connect is offered as if it were gone.
do
    local server, ctx, card, words, click = connecting(1380)
    local dead = string.rep("9d", 32)
    host.store.dimmerlyKey = dead
    host.refuse.store = "disk full"
    widget.popout(ctx)
    server.serve()
    host.check("undeletable key: still stored", host.store.dimmerlyKey, dead)
    host.check("undeletable key: logged", count("log"), 1)
    host.check("undeletable key: Connect", words(), CONNECT .. "Dimmerly no longer accepts Mullion's key.")
    host.check("undeletable key: Connect works", card().onClick ~= nil, true)
    local asked = count("http")
    host.clock += 10
    words()
    host.check("undeletable key: not sent again", count("http"), asked)
    for _, call in host.calls do
        host.check("undeletable key: not in the log", call[1] == "log" and string.find(call[2], dead) ~= nil, false)
    end
    host.refuse.store = nil
    click()
    server.serve()
    server.decide(true)
    host.clock += 2
    words()
    server.serve()
    host.check("undeletable key: replaced", server.keys[host.store.dimmerlyKey], true)
end

-- The Overview's Display pill says what to do, and opens Displays for it
-- rather than asking itself.
do
    host.reset()
    host.clock = 1400
    local ctx = host.ctx({ brightness = clamshell() })
    local node = host.find(controlCenter.panel(ctx, { w = 308 }, 0, 0), "cc-dimmerly")
    host.check("pill: connect", node and node[1][1].text, "Connect Dimmerly…")
    node.onClick(ctx)
    host.check("pill: opens Displays", ctx.state.overviewDetail, "displays")
    host.check("pill: asks nothing", count("http"), 0)
end

-- Each detail, as the widget opens it: its own content under a header that
-- goes back to the Overview, and its settings row, whose highlight reaches
-- 6 pt into the sheet's margin on both sides while its text stays put.
do
    host.reset()
    host.clock = 1500
    local WIDTH = 320 -- host.look.panelWidth
    local function where(node: any, matches: (any) -> boolean): any
        if type(node) ~= "table" then
            return nil
        end
        if matches(node) then
            return node
        end
        for _, child in ipairs(node) do
            local found = where(child, matches)
            if found then
                return found
            end
        end
        return nil
    end
    for _, case in
        {
            { detail = "wifi", shows = "oluja", settings = "wifi settings" },
            { detail = "bluetooth", shows = "Mouse", settings = "bluetooth settings" },
            { detail = "sound", shows = "Sound", settings = host.lib("audio").openSoundSettings },
            { detail = "displays", shows = "Brightness", settings = "brightness settings" },
            { detail = "media", shows = "Now Playing" },
        } :: { any }
    do
        local name: string = case.detail
        local ctx = host.ctx({
            brightness = clamshell(),
            volume = 50,
            mediaState = { title = "Numb" },
            wifi = { power = true, connected = true, ssid = "oluja" },
            bluetooth = {
                access = "granted",
                power = true,
                devices = { { name = "Mouse", kind = "mouse", connected = true } },
            },
        })
        ctx.state.overviewDetail = name
        -- look.controlCenterPanel, which the fake look only records.
        local props = widget.popout(ctx)[1]
        local tree = controlCenter.panel(ctx, props, 0, 0)
        local shown = where(tree, function(node)
            return node.text == case.shows or node.title == case.shows or node[1] == case.shows
        end)
        host.check(name .. ": shows its content", shown ~= nil, true)
        if case.settings then
            local row = where(tree, function(node)
                return node.onClick == case.settings
            end)
            host.check(name .. ": settings row", row ~= nil, true)
            host.check(name .. ": highlight reaches both margins", row and row.w, WIDTH + 6)
            host.check(name .. ": text stays put", row and (row.dx or 0) + row[1].w, 0)
            -- OmniWM ignores dx outside a stack.
            local holder = where(tree, function(node)
                return row ~= nil and node[1] == row
            end)
            host.check(
                name .. ": in a stack of the content's width",
                holder and holder.kind == "ui.stack" and holder.w,
                WIDTH
            )
        end
        local back = where(tree, function(node)
            return node.help == "Back" and node.onClick ~= nil
        end)
        host.check(name .. ": has Back", back ~= nil, true)
        if back then
            -- Only the round button lights up, wherever the pointer is on the row.
            host.check(name .. ": Back's row has no highlight", back.hover, nil)
            local rest = back[1].fill
            back.onHover(ctx, { phase = "began" })
            local function button()
                return where(controlCenter.panel(ctx, widget.popout(ctx)[1], 0, 0), function(node)
                    return node.help == "Back" and node.onClick ~= nil
                end)[1]
            end
            local lit = button().fill
            host.check(name .. ": Back's button lights up", lit ~= rest, true)
            back.onPress(ctx, { phase = "down" })
            host.check(name .. ": held, it steps up again", button().fill ~= lit and button().fill ~= rest, true)
            host.check(name .. ": held, it shrinks", button().scale < 1, true)
            back.onPress(ctx, { phase = "cancel" })
            host.check(name .. ": let go, it is only lit", button().fill, lit)
            -- Closed under the pointer, with no "ended", and opened again later.
            host.clock += 10
            host.check(name .. ": reopened, it is not lit", button().fill, rest)
            back.onPress(ctx, { phase = "down" })
            back.onClick(ctx)
        end
        host.check(name .. ": Back opens the Overview", ctx.state.overviewDetail, nil)
        host.check(name .. ": Back leaves no highlight behind", ctx.state.ccBackHover or ctx.state.ccBackPress, nil)
    end
end

-- Pinned detail headers, equal popover height, divider hygiene, System Stats
-- entry, and reachable Settings footers in all unavailable states.
do
    host.reset()
    host.clock = 1600
    local WIDTH = 320
    local function where(node: any, matches: (any) -> boolean): any
        if type(node) ~= "table" then
            return nil
        end
        if matches(node) then
            return node
        end
        for _, child in ipairs(node) do
            local found = where(child, matches)
            if found then
                return found
            end
        end
        return nil
    end
    local function panelHeight(tree: any): number
        -- controlCenter.panel returns look.panel(ctx, panelProps); panelProps is tree[1].
        local props = tree[1]
        local total = 0
        for _, child in ipairs(props) do
            if type(child) == "table" and type(child.h) == "number" then
                total += child.h
            end
        end
        return total
    end

    -- Overview: the System Stats footer row opens its detail in place. As a
    -- popover of its own ("shell toggle system-stats"), a click on the bar's
    -- Control Center button opened Control Center again instead of closing it.
    for _, hasMedia in { false, true } do
        local ctx = host.ctx({
            brightness = clamshell(),
            volume = 50,
            mediaState = if hasMedia then { title = "Numb", artist = "Linkin Park" } else nil,
            wifi = { power = true, connected = true, ssid = "oluja" },
            bluetooth = { access = "granted", power = true, devices = { { name = "Mouse", kind = "mouse" } } },
        })
        if hasMedia then
            ctx.state.panelTrack = "Numb"
        end
        local function draw(detail: string?)
            ctx.state.overviewDetail = detail
            local props = widget.popout(ctx)[1]
            if not hasMedia then
                props.media = nil
            end
            return controlCenter.panel(ctx, props, 0, 0)
        end
        local overview = draw(nil)
        local footerBar = host.find(overview, "cc-footer")
        local statsPill = host.find(overview, "cc-footer-stats")
        local extrasPill = host.find(overview, "cc-footer-extras")
        host.check("overview (media=" .. tostring(hasMedia) .. "): footer row", footerBar ~= nil, true)
        host.check(
            "overview (media=" .. tostring(hasMedia) .. "): System Stats left, Extras right",
            footerBar ~= nil and footerBar[1] == statsPill and footerBar[2] == extrasPill,
            true
        )
        host.check(
            "overview (media=" .. tostring(hasMedia) .. "): equal footer pill widths",
            statsPill ~= nil and extrasPill ~= nil and statsPill.w == extrasPill.w,
            true
        )
        host.check(
            "overview (media=" .. tostring(hasMedia) .. "): no pinned header",
            host.find(overview, "cc-pinned-header"),
            nil
        )
        local expectedH = panelHeight(overview)
        host.check("System Stats pill: opens in place", type(statsPill and statsPill.onClick), "function")
        if statsPill and type(statsPill.onClick) == "function" then
            statsPill.onClick(ctx)
        end
        host.check("System Stats pill: the detail", ctx.state.overviewDetail, "stats")
        -- The way to Extras on a Mac that shows no battery tile.
        if extrasPill then
            extrasPill.onClick(ctx)
            host.check("Extras pill: opens in place", host.find(widget.popout(ctx), "extras-helper") ~= nil, true)
        end

        for _, detail in { "wifi", "bluetooth", "sound", "displays", "media", "stats", "extras" } do
            local tree = draw(detail)
            local pinned = host.find(tree, "cc-pinned-header")
            local body = host.find(tree, "cc-body-" .. detail)
            host.check(
                detail .. " (media=" .. tostring(hasMedia) .. "): pinned header outside scroll body",
                pinned ~= nil and host.find(body, "cc-pinned-header") == nil,
                true
            )
            host.check(
                detail .. " (media=" .. tostring(hasMedia) .. "): pinned bleed alignment",
                pinned and pinned[1] and pinned[1].w,
                3
            )
            host.check(
                detail .. " (media=" .. tostring(hasMedia) .. "): equal popover height",
                panelHeight(tree),
                expectedH
            )
            -- Room above the first row for what grows on hover: the artwork's
            -- lift lost its top edge to the scroll body's clip.
            host.check(
                detail .. " (media=" .. tostring(hasMedia) .. "): room above the first row",
                body and body[1] and body[1].h,
                3
            )
            if detail == "sound" then
                host.check(
                    "sound (media=" .. tostring(hasMedia) .. "): slider stays inside scroll body",
                    host.find(body, "sound-header") ~= nil,
                    true
                )
            end
        end
    end

    -- System Stats detail: the panel's sections, with the battery's only on a
    -- Mac that has one, and Back to the Overview.
    for _, battery in { false, 80 } :: { any } do
        local ctx = host.ctx({ cpu = 42, memory = 50, disk = 60, battery = battery or nil })
        ctx.state.overviewDetail = "stats"
        local tree = controlCenter.panel(ctx, widget.popout(ctx)[1], 0, 0)
        local body = host.find(tree, "cc-body-stats")
        local function shows(text: string): boolean
            return where(body, function(n)
                return n.text == text
            end) ~= nil
        end
        host.check("stats: CPU", shows("CPU"), true)
        host.check("stats: Download", shows("Download"), true)
        host.check("stats: Battery", shows("Battery"), battery ~= false)
        local monitor = where(body, function(n)
            return n[2] == "notifications open com.apple.ActivityMonitor"
        end)
        host.check("stats: Activity Monitor", monitor ~= nil, true)
        host.find(tree, "cc-pinned-header")[2].onClick(ctx)
        host.check("stats: Back", ctx.state.overviewDetail, nil)
    end

    -- Standalone Sound panel still keeps its "Sound" title.
    local standaloneSound = host.lib("audio").content(host.ctx({ volume = 50 }), WIDTH)
    local soundHeader = host.find(standaloneSound, "sound-header")
    host.check("standalone sound: keeps title", soundHeader and soundHeader[1] and soundHeader[1][1].text, "Sound")

    -- Ethernet + Wi-Fi: "Network" is pinned with Back; "Wi-Fi" stays inside scroll body.
    do
        local ctx = host.ctx({
            connection = { kind = "ethernet" },
            wifi = { power = true, connected = false },
        })
        ctx.state.overviewDetail = "wifi"
        local tree = controlCenter.panel(ctx, widget.popout(ctx)[1], 0, 0)
        local pinned = host.find(tree, "cc-pinned-header")
        local body = host.find(tree, "cc-body-wifi")
        host.check("ethernet+wifi: Network pinned", where(pinned, function(n)
            return n.text == "Network"
        end) ~= nil, true)
        host.check("ethernet+wifi: Wi-Fi inside scroll body", where(body, function(n)
            return n.text == "Wi-Fi"
        end) ~= nil, true)
    end

    -- Bluetooth off and populated: no leading divider inside scroll body (pinned header draws the only one).
    for _, btPower in { false, true } do
        local ctx = host.ctx({
            bluetooth = {
                access = "granted",
                power = btPower,
                devices = if btPower then { { name = "Mouse", kind = "mouse" } } else {},
            },
        })
        ctx.state.overviewDetail = "bluetooth"
        local tree = controlCenter.panel(ctx, widget.popout(ctx)[1], 0, 0)
        local body = host.find(tree, "cc-body-bluetooth")
        local content = body and body[2] and body[2][2]
        host.check("bluetooth (power=" .. tostring(btPower) .. "): content found", content ~= nil, true)
        local firstChild = content and content[1]
        local leadingDivider = type(firstChild) == "table"
            and firstChild.decorative == true
            and firstChild.fill == host.lib("mullion/glass").SEPARATOR
        host.check("bluetooth (power=" .. tostring(btPower) .. "): no leading double divider", leadingDivider, false)
        host.check("bluetooth (power=" .. tostring(btPower) .. "): settings reachable", where(body, function(n)
            return n.onClick == "bluetooth settings"
        end) ~= nil, true)
    end

    -- Unavailable states for all four hardware details: "Unavailable" + reachable Settings footer.
    for _, case in
        {
            { detail = "wifi", settings = "wifi settings" },
            { detail = "bluetooth", settings = "bluetooth settings" },
            { detail = "sound", settings = host.lib("audio").openSoundSettings },
            { detail = "displays", settings = "brightness settings" },
        } :: { any }
    do
        local ctx = host.ctx({})
        ctx.state.overviewDetail = case.detail
        local tree = controlCenter.panel(ctx, widget.popout(ctx)[1], 0, 0)
        local body = host.find(tree, "cc-body-" .. case.detail)
        host.check(case.detail .. " unavailable: shows Unavailable", where(body, function(n)
            return n.text == "Unavailable"
        end) ~= nil, true)
        host.check(case.detail .. " unavailable: Settings reachable", where(body, function(n)
            return n.onClick == case.settings
        end) ~= nil, true)
    end
end

-- The bar button keeps OmniWM's network history running, so System Stats'
-- graph is full when it opens, and never redraws for it: what it selects
-- stays nil while the history fills.
do
    host.reset()
    local history = { down = { 1, 2 }, up = { 3, 4 }, received = 0, sent = 0 }
    local ctx = host.ctx({ networkHistory = history })
    local select = ctx.select
    local read: { any } = {}
    ctx.select = function(key, ...)
        local value = select(key, ...)
        if key == "networkHistory" then
            table.insert(read, { value })
        end
        return value
    end
    widget.render(ctx)
    host.check("history: kept running", #read, 1)
    host.check("history: button never redraws for it", read[1] and read[1][1], nil)
end

-- Now Playing is a module card like Display and Sound: it sat bare between
-- hairlines, its title out of line with theirs.
do
    local ctx = host.ctx({ volume = 50, mediaState = { title = "Numb" } })
    -- look.controlCenterPanel, which the fake look only records.
    local card = host.find(controlCenter.panel(ctx, widget.popout(ctx)[1], 0, 0), "cc-now-playing")
    host.check("now playing: a card", card ~= nil, true)
    host.check("now playing: card fill", card and card.fill ~= nil, true)
    host.check("now playing: padded like Display", card and card.pad, 12)
end

host.done("control-center-widget")
