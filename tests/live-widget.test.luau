-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for the Live Activity widget (styles/mullion/widgets/mullion-live), loaded
-- whole with the fake host (tests/host.luau). Run: just test, or
-- zsh tests/sources.zsh && luau tests/live-widget.test.luau

local host = require("./host")
local check, find = host.check, host.find

local live = host.widget("mullion-live")
local meetings = host.lib("mullion/meetings")
local NOW = host.now

-- The card a minute before calls is off by default; the tests of it turn it on.
local CARD_ON = { meetingCard = true }

-- A meeting alert as the helper publishes it (mullion.alert).
local function alertVars(at: number)
    return {
        ["mullion.alert"] = host.encode({
            at = at,
            title = "Standup",
            start = at + 120,
            finish = at + 1800,
            url = "https://meet.google.com/aaa-bbbb-ccc",
        }),
    }
end

local PLAYING = { title = "Song", playing = true, help = "Song" }

-- The helper's reading, fresh unless `at` says otherwise.
local function menubarVars(reading)
    return { ["mullion.menubar"] = host.encode(reading) }
end
local FRESH = menubarVars({ at = NOW, items = {} })

-- Until Mullion helper runs, an orb in the Live Activity opens Extras,
-- which says what to approve.
do
    local ctx = host.ctx({})
    local missing = find(live.render(ctx), "helper-approval")
    check("no reading: orb", missing ~= nil, true)
    check("no reading: opens its panel", missing and missing.popout, true)
    check("no reading: approve help", missing and missing.help, "Mullion helper needs your approval. Click for how")
    check("no reading: help fits", missing and #missing.help <= 75, true)
    local stopped =
        find(live.render(host.ctx({ vars = menubarVars({ at = NOW - 200, items = {} }) })), "helper-approval")
    check("old reading: orb", stopped ~= nil, true)
    check("old reading: stopped help", stopped and stopped.help, "Mullion helper stopped. Click for how to start it")
    check("old reading: help fits", stopped and #stopped.help <= 75, true)
    check(
        "deliberately off: no orb",
        find(live.render(host.ctx({ vars = menubarVars({ off = true, at = NOW - 9999 }) })), "helper-approval"),
        nil
    )
    check("fresh reading: no orb", find(live.render(host.ctx({ vars = FRESH })), "helper-approval"), nil)
    check(
        "helperPrompt off: no orb",
        find(live.render(host.ctx({ settings = { helperPrompt = false } })), "helper-approval"),
        nil
    )
    check(
        "OmniWM's preview: no orb",
        find(live.render(host.ctx({ bar = { monitor = "Sample display", style = {} } })), "helper-approval"),
        nil
    )
    check(
        "a real display: orb",
        find(live.render(host.ctx({ bar = { monitor = "DELL U2720Q", style = {} } })), "helper-approval") ~= nil,
        true
    )
end

-- System alerts show from the user's levels, stay until the value drops
-- the margin below, and turn red at the hot level or the user's, if higher.
do
    -- The CPU tile once the load has lasted the alert's 15 seconds.
    local function heldTile(ctx): any
        live.render(ctx)
        host.now += 15
        local tile = find(live.render(ctx), "cpu")
        host.now -= 15
        return tile
    end
    local function alertAt(data: { [string]: any }): any
        data.vars = FRESH
        return heldTile(host.ctx(data))
    end
    check("cpu: 85 by default", alertAt({ cpu = 86 }) ~= nil, true)
    check("cpu: ordinary work", alertAt({ cpu = 84 }), nil)
    -- One busy moment is no alert, and a dip starts the wait again.
    do
        local ctx = host.ctx({ cpu = 99, vars = FRESH })
        check("cpu: not on one sample", find(live.render(ctx), "cpu"), nil)
        host.now += 10
        ctx.data.cpu = 20
        live.render(ctx)
        host.now += 5
        ctx.data.cpu = 99
        check("cpu: a dip starts over", find(live.render(ctx), "cpu"), nil)
        host.now += 14
        check("cpu: not before 15 s", find(live.render(ctx), "cpu"), nil)
        host.now += 1
        check("cpu: after 15 s", find(live.render(ctx), "cpu") ~= nil, true)
        host.now = NOW
    end
    check("cpu: under the user's 85", alertAt({ cpu = 80, settings = { cpuAlert = 85 } }), nil)
    check("cpu: at the user's 85", alertAt({ cpu = 85, settings = { cpuAlert = 85 } }) ~= nil, true)
    check("cpu: a NaN setting falls back to 85", alertAt({ cpu = 86, settings = { cpuAlert = 0 / 0 } }) ~= nil, true)
    check("cpu: systemAlerts off", alertAt({ cpu = 99, settings = { systemAlerts = false, cpuAlert = 50 } }), nil)
    local ctx = host.ctx({ cpu = 96, vars = FRESH, settings = { cpuAlert = 95 } })
    local tile = heldTile(ctx)
    check("cpu: red at the user's 95", tile and tile.fill, host.look.statusFill("error", "alert", ctx))
    ctx.data.cpu = 92
    tile = find(live.render(ctx), "cpu")
    check("cpu: amber under the user's 95", tile and tile.fill, host.look.statusFill("warning", "alert", ctx))
    check(
        "cpu: says what a click opens",
        tile and string.find(tile.help, "Click for System Stats", 1, true) ~= nil,
        true
    )
    -- A clicked "shell toggle" opens the panel beside the alert (OmniWM
    -- #1592); "toggle-system-stats" opened it at the hidden slot instead.
    check("cpu: click toggles System Stats beside it", tile and tile.onClick, "shell toggle system-stats")
    local memory =
        find(live.render(host.ctx({ vars = FRESH, system = { memory = { pressure = "warning" } } })), "memory")
    check("memory: click toggles System Stats beside it", memory and memory.onClick, "shell toggle system-stats")
    ctx.data.cpu = 80
    check("cpu: stays at 95 - 15", find(live.render(ctx), "cpu") ~= nil, true)
    ctx.data.cpu = 79
    check("cpu: gone below 95 - 15", find(live.render(ctx), "cpu"), nil)
    check(
        "disk: the user's 80",
        find(live.render(host.ctx({ disk = 82, vars = FRESH, settings = { diskAlert = 80 } })), "disk") ~= nil,
        true
    )
    check(
        "thermal: the user's 85",
        find(
            live.render(host.ctx({ thermal = { cpu = 86 }, vars = FRESH, settings = { thermalAlert = 85 } })),
            "thermal"
        ) ~= nil,
        true
    )
    local hot = find(live.render(host.ctx({ thermal = { cpu = 96 }, vars = FRESH })), "thermal")
    check("thermal: the tooltip names the scale", hot and string.find(hot.help, "96°C", 1, true) ~= nil, true)
    -- Severity is never colour alone: the tooltip says it, and a critical
    -- glyph carries an exclamation badge.
    check("thermal: high in the tooltip", hot and string.find(hot.help, ", high.", 1, true) ~= nil, true)
    check("thermal: no badge when high", hot and find(hot, "alert-critical"), nil)
    local cpu = alertAt({ cpu = 97 })
    check("cpu: critical in the tooltip", cpu and string.find(cpu.help, ", critical.", 1, true) ~= nil, true)
    check("cpu: a critical badge", cpu and find(cpu, "alert-critical") ~= nil, true)
    check("cpu: tooltip fits", cpu and #cpu.help <= 75, true)
    -- The badge's disc takes the symbol's colour, white in Light Mode, where
    -- a "background" mark was white on white.
    for appearance, mark in { light = "error", dark = "background" } do
        local memoryTile = find(
            live.render(
                host.ctx({ appearance = appearance, vars = FRESH, system = { memory = { pressure = "critical" } } })
            ),
            "memory"
        )
        local badge = memoryTile and find(memoryTile, "alert-critical")
        check("critical badge, " .. appearance .. ": mark", badge and badge[1].color, mark)
        check(
            "critical badge, " .. appearance .. ": differs from its disc",
            badge and badge[1].color ~= badge.fill,
            true
        )
    end
end

do
    host.reset()
    local ctx = host.ctx({ vars = FRESH, power = { source = "battery" }, battery = 55 })
    live.render(ctx)
    ctx.data.power = { source = "ac" }
    ctx.data.charging = true
    local flash = find(live.render(ctx), "flash")
    check("flash: charging when it charges", flash and flash.help, "Charging, 55%")
    host.reset()
    -- In the user's number format, as every other percentage ("55 %" in German).
    local german = host.ctx({ vars = FRESH, power = { source = "battery" }, battery = 55 })
    german.format.percent = function(fraction: number)
        return string.format("%d %%", math.round(fraction * 100))
    end
    live.render(german)
    german.data.power = { source = "ac" }
    german.data.charging = true
    flash = find(live.render(german), "flash")
    check("flash: in the user's format", flash and flash.help, "Charging, 55 %")
    host.reset()
end

-- Flashes: a change since the last draw shows for a moment; a feed that
-- appears, the first draw, or the volume does not.
do
    host.reset()
    local pods = { id = "p", name = "AirPods Pro", kind = "headphones", connected = false, left = 80, right = 60 }
    local ctx = host.ctx({
        vars = FRESH,
        volume = 40,
        muted = false,
        power = { source = "battery" },
        battery = 55,
        bluetooth = { devices = { pods } },
    })
    check("flash: not on the first draw", find(live.render(ctx), "flash"), nil)
    ctx.data.volume = 50
    check("flash: not the volume", find(live.render(ctx), "flash"), nil)
    pods.connected = true
    local flash = find(live.render(ctx), "flash")
    check("flash: a device", flash and flash.help, "AirPods Pro connected, 60%")
    ctx.data.power = { source = "ac" }
    flash = find(live.render(ctx), "flash")
    check("flash: the charger waits for a device", flash and flash.help, "AirPods Pro connected, 60%")
    host.fire()
    check("flash: gone after its timer", find(live.render(ctx), "flash"), nil)
    ctx.data.power = { source = "battery" }
    live.render(ctx)
    ctx.data.power = { source = "ac" }
    flash = find(live.render(ctx), "flash")
    check("flash: the charger", flash and flash.help, "Power connected, 55%")
    host.fire()
    local late = host.ctx({ vars = FRESH })
    live.render(late)
    late.data.power = { source = "ac" }
    late.data.bluetooth = { devices = { pods } }
    check("flash: feeds that just appeared", find(live.render(late), "flash"), nil)
    ctx.data.power = { source = "battery" }
    live.render(ctx)
    ctx.data.settings = { flashes = false }
    ctx.data.power = { source = "ac" }
    check("flash: off", find(live.render(ctx), "flash"), nil)
    host.reset()
    host.refuse.after = "too many"
    ctx.data.settings = nil
    ctx.data.power = { source = "battery" }
    live.render(ctx)
    ctx.data.power = { source = "ac" }
    check("flash: no timer, no flash", find(live.render(ctx), "flash"), nil)
    host.reset()
end

-- Calendar access is asked for in the calendar panel, not on the bar.
check(
    "calendar undecided: nothing on the bar",
    find(live.render(host.ctx({ vars = FRESH, calendar = { access = "notDetermined" } })), "live-status"),
    nil
)

-- Nothing to show: an empty box, no capsule.
local idle = live.render(host.ctx({ vars = FRESH }))
check("idle: no status capsule", find(idle, "live-status"), nil)
check("idle: no media capsule", find(idle, "live-media"), nil)

-- A fresh alert with no music and no calendar event still draws the meeting
-- tile, so the card's panel has something to open from (fixed in e841203).
local alertOnly = live.render(host.ctx({ settings = CARD_ON, vars = alertVars(NOW) }))
check("alert only: status capsule", find(alertOnly, "live-status") ~= nil, true)
check("alert only: meeting tile", find(alertOnly, "meeting") ~= nil, true)
check("alert only: no media capsule", find(alertOnly, "live-media"), nil)

-- An alert past ALERT_FRESH draws nothing.
local stale = live.render(host.ctx({ settings = CARD_ON, vars = alertVars(NOW - 600) }))
check("stale alert: no meeting tile", find(stale, "meeting"), nil)

-- Music alone: only the media capsule.
local musicOnly = live.render(host.ctx({ vars = FRESH, mediaState = PLAYING }))
check("music only: media capsule", find(musicOnly, "live-media") ~= nil, true)
check("music only: no status capsule", find(musicOnly, "live-status"), nil)

-- A meeting and music at once split into two capsules, each with its key.
local both = live.render(host.ctx({ settings = CARD_ON, vars = alertVars(NOW), mediaState = PLAYING }))
local status, playing = find(both, "live-status"), find(both, "live-media")
check("both: status capsule", status ~= nil, true)
check("both: media capsule", playing ~= nil, true)
check("both: meeting in the status capsule", status and find(status, "meeting") ~= nil, true)
check("both: meeting not with the music", playing and find(playing, "meeting"), nil)

-- "shell trigger mullion-live alert" opens the panel once for a new alert.
host.reset()
local fresh = host.ctx({ settings = CARD_ON, vars = alertVars(NOW) })
live.trigger(fresh, { name = "alert" })
check("trigger: toggles the panel", host.calls[1] and host.calls[1][2], "shell toggle mullion-live")
local opened = #host.calls
live.trigger(fresh, { name = "alert" })
check("trigger: not twice for the same alert", #host.calls, opened)

-- The panel shows the card while the alert is due, else Now Playing.
local card = live.popout(fresh)
check("popout: card while due", find(card, "buttons") ~= nil, true)
local panel = live.popout(host.ctx({ mediaState = PLAYING }))
check("popout: Now Playing without an alert", panel and panel.kind, "look.mediaPanel")

-- The helper orb's click: Extras with the way to Settings, and Now Playing
-- again once the helper runs.
do
    local ctx = host.ctx({})
    local orb = find(live.render(ctx), "helper-approval")
    if orb then
        orb.onClick(ctx)
    end
    local open = find(live.popout(ctx), "extras-action-helper")
    check("popout: Extras opens Settings", open and open.onClick, "open-settings")
    ctx.data.vars = FRESH
    local after = live.popout(ctx)
    check("popout: approved, Now Playing", after and after.kind, "look.mediaPanel")
end

-- "shell trigger mullion-live join" joins what the tile shows. Each case loads its
-- own widget: util.once guards a shortcut for half a second.
local URL_A, URL_B = "https://meet.google.com/aaa-bbbb-ccc", "https://meet.google.com/ddd-eeee-fff"
local function event(id: string, title: string, start: number)
    return { id = id, title = title, start = start, ["end"] = start + 1800, time = "10:00", location = "" }
end
local function calendar(events)
    return { access = "full", events = events }
end
local function helper(list)
    return host.encode({ at = NOW, meetings = list })
end

-- Two calls at the same start: the tile and join pick the same one, the
-- calendar's first, though the helper lists them the other way round.
local tie = {
    calendar = calendar({ event("A@" .. NOW + 120, "Alpha", NOW + 120), event("B@" .. NOW + 120, "Beta", NOW + 120) }),
    vars = {
        ["mullion.meetings"] = helper({
            { start = NOW + 120, finish = NOW + 1920, title = "Beta", url = URL_B, item = "B" },
            { start = NOW + 120, finish = NOW + 1920, title = "Alpha", url = URL_A, item = "A" },
        }),
    },
}
host.reset()
local tieLive = host.widget("mullion-live")
local tieCtx = host.ctx(tie)
find(tieLive.render(tieCtx), "meeting").onClick(tieCtx)
local tieJoin = find(tieLive.popout(tieCtx), "join")
host.reset()
if tieJoin then
    tieJoin.onClick(tieCtx)
end
check("tie: the card's Join opens A", host.calls[1] and host.calls[1][2], URL_A)
host.reset()
tieLive.trigger(host.ctx(tie), { name = "join" })
check("tie: join opens A", (host.calls[#host.calls] or {})[2], URL_A)
check("tie: join opens once", #host.calls, 1)

-- Same tie, but a fresh alert is about the second: the tile, its card and
-- join all show Beta.
host.clock += 1
do
    local tieAlert = {
        settings = CARD_ON,
        calendar = tie.calendar,
        vars = {
            ["mullion.meetings"] = tie.vars["mullion.meetings"],
            ["mullion.alert"] = host.encode({
                at = NOW,
                title = "Beta",
                start = NOW + 120,
                finish = NOW + 1920,
                url = URL_B,
            }),
        },
    }
    host.reset()
    local alertTieLive = host.widget("mullion-live")
    local alertTieCtx = host.ctx(tieAlert)
    find(alertTieLive.render(alertTieCtx), "meeting").onClick(alertTieCtx)
    local alertTieJoin = find(alertTieLive.popout(alertTieCtx), "join")
    host.reset()
    if alertTieJoin then
        alertTieJoin.onClick(alertTieCtx)
    end
    check("tie + alert: the card's Join opens B", host.calls[1] and host.calls[1][2], URL_B)
    host.clock += 1
    host.reset()
    host.widget("mullion-live").trigger(host.ctx(tieAlert), { name = "join" })
    check("tie + alert: join opens B", (host.calls[#host.calls] or {})[2], URL_B)
end

-- Card off, a matching fresh alert: the tile's manual card has Hide too.
host.clock += 1
do
    local offAlert = {
        settings = { meetingCard = false },
        calendar = calendar({ event("A@" .. NOW + 120, "Alpha", NOW + 120) }),
        vars = {
            ["mullion.alert"] = host.encode({
                at = NOW,
                title = "Alpha",
                start = NOW + 120,
                finish = NOW + 1920,
                url = URL_A,
            }),
        },
    }
    local offAlertLive = host.widget("mullion-live")
    local offAlertCtx = host.ctx(offAlert)
    find(offAlertLive.render(offAlertCtx), "meeting").onClick(offAlertCtx)
    local offCard = offAlertLive.popout(offAlertCtx)
    check("card off + alert: open in Calendar", find(offCard, "open-event") ~= nil, true)
    check("card off + alert: dismiss", find(offCard, "dismiss") ~= nil, true)
end

host.clock += 1
-- A tile meeting without a link: join opens its event, never another call.
local linkless = {
    calendar = calendar({ event("L@" .. NOW + 120, "Lunch", NOW + 120) }),
    vars = {
        ["mullion.meetings"] = helper({ { start = NOW - 60, finish = NOW + 1800, title = "Other", url = URL_B } }),
    },
}
host.reset()
host.widget("mullion-live").trigger(host.ctx(linkless), { name = "join" })
check("linkless: opens the event", host.calls[1] and host.calls[1][2], "calendar open L@" .. NOW + 120)
check("linkless: nothing else", #host.calls, 1)

host.clock += 1
-- No tile (meetingMinutes 0): join keeps the helper rule, opening first.
host.reset()
local noTile = host.ctx({
    settings = { meetingMinutes = 0 },
    media = { playing = true },
    vars = {
        ["mullion.meetings"] = helper({ { start = NOW + 60, finish = NOW + 1800, title = "Standup", url = URL_A } }),
    },
})
host.widget("mullion-live").trigger(noTile, { name = "join" })
check("no tile: opens the call", host.calls[1] and host.calls[1][2], URL_A)
check("no tile: pauses", host.calls[2] and host.calls[2][2], "media pause")

host.clock += 1
-- A trigger from the host does nothing.
host.reset()
host.widget("mullion-live").trigger(host.ctx(tie), { name = "join", source = "host" })
check("host source: nothing", #host.calls, 0)

-- Every click below opens the card: each case gets its own time, as the
-- card's Opener (module state in meetings.luau) remembers when the panel drew.
local function later(seconds: number): number
    host.now += seconds
    host.clock += 1
    return host.now
end

-- Clicks the meeting tile drawn from `ctx`, after clearing calls and store;
-- the tile, or nil.
local function clickTile(ctx): any
    local tile = find(live.render(ctx), "meeting")
    host.reset()
    if tile and type(tile.onClick) == "function" then
        tile.onClick(ctx)
    end
    return tile
end

-- A calendar event with a call link, while music plays.
local function linked(t: number, title: string?)
    local name = title or "Review"
    return {
        calendar = calendar({ event("R@" .. t + 600, name, t + 600) }),
        vars = {
            ["mullion.meetings"] = host.encode({
                at = t,
                meetings = { { start = t + 600, finish = t + 2400, title = name, url = URL_A } },
            }),
        },
        media = { playing = true },
        mediaState = PLAYING,
    }
end

-- The tile click opens the card (reverses ec36d8a, which joined): no call
-- of its own; Join is the card's default button and pauses first.
local T = later(3600)
local eventCtx = host.ctx(linked(T))
local tile = clickTile(eventCtx)
check("tile onClick opens the card: a popout tile", tile and tile.popout, true)
check("tile onClick opens the card: no calls", #host.calls, 0)
check("tile onClick opens the card: meeting panel", eventCtx.state.panel, "meeting")
check(
    "tile onClick opens the card: right-click opens the event",
    tile and tile.onRightClick,
    "calendar open R@" .. T + 600
)
local help = tile and tile.help or ""
check("tile help: says when and what", string.find(help, "In 10 min · Review", 1, true) ~= nil, true)
check("tile help: says what a click does", string.find(help, "Click for details", 1, true) ~= nil, true)
local manual = live.popout(eventCtx)
check("manual card: open in Calendar", find(manual, "open-event") ~= nil, true)
local join = find(manual, "join")
check("manual card: join", join ~= nil, true)
host.reset()
host.store[meetings.ALERT_ANSWERED] = 12345
if join then
    join.onClick(eventCtx)
end
check("manual Join: opens the link first", host.calls[1] and host.calls[1][2], URL_A)
check("manual Join: then pauses", host.calls[2] and host.calls[2][2], "media pause")
check("manual Join: an earlier answer survives", host.store[meetings.ALERT_ANSWERED], 12345)

-- Hide on the manual card ignores the meeting: no tile, no card, and the
-- alert the helper publishes for it later opens nothing. The next one shows.
do
    local t = later(600)
    local data = linked(t)
    local ctx = host.ctx(data)
    clickTile(ctx)
    local dismiss = find(live.popout(ctx), "dismiss")
    check("manual card: dismiss", dismiss ~= nil, true)
    host.reset()
    if dismiss then
        dismiss.onClick(ctx)
    end
    check("manual dismiss: only closes", #host.calls == 1 and host.calls[1][2], "shell toggle mullion-live")
    check("manual dismiss: no tile", find(live.render(ctx), "meeting"), nil)
    check("manual dismiss: Now Playing", live.popout(ctx).kind, "look.mediaPanel")
    data.settings = CARD_ON
    data.vars["mullion.alert"] =
        host.encode({ at = t, title = "Review", start = t + 600, finish = t + 2400, url = URL_A })
    later(10)
    table.clear(host.calls)
    live.trigger(ctx, { name = "alert" })
    check("manual dismiss: its alert opens nothing", #host.calls, 0)
    check("manual dismiss: its alert shows no card", live.popout(ctx).kind, "look.mediaPanel")
    check("manual dismiss: its alert shows no tile", find(live.render(ctx), "meeting"), nil)
    table.insert(data.calendar.events, event("N@" .. t + 660, "Next", t + 660))
    local nextTile = find(live.render(ctx), "meeting")
    check(
        "manual dismiss: the next meeting shows",
        nextTile ~= nil and string.find(nextTile.help, "Next", 1, true) ~= nil,
        true
    )
    host.reset()
end

-- A long title is cut so the tooltip stays within 75 characters.
local long = clickTile(host.ctx(linked(T, string.rep("Quarterly planning ", 8))))
local longHelp = long and long.help or ""
check("tile help: at most 75 characters", (utf8.len(longHelp) or 999) <= 75, true)
check(
    "tile help: still says what a click does",
    string.sub(longHelp, -#"Click for details") == "Click for details",
    true
)

-- Bound at the click: once that meeting is over, the panel is Now Playing.
later(2401)
check("manual card: Now Playing after it ends", live.popout(eventCtx).kind, "look.mediaPanel")

-- An alert-only tile opens its card too, no longer joining; no right-click.
T = later(600)
local alertCtx = host.ctx({ settings = CARD_ON, vars = alertVars(T), media = { playing = true } })
tile = clickTile(alertCtx)
check("alert tile: no calls", #host.calls, 0)
check("alert tile: meeting panel", alertCtx.state.panel, "meeting")
check("alert tile: no right-click", tile and tile.onRightClick, nil)
join = find(live.popout(alertCtx), "join")
check("alert tile card: join", join ~= nil, true)
host.reset()
if join then
    join.onClick(alertCtx)
end
check(
    "alert tile Join: opens the link first",
    host.calls[1] and host.calls[1][2],
    "https://meet.google.com/aaa-bbbb-ccc"
)
check("alert tile Join: then pauses", host.calls[2] and host.calls[2][2], "media pause")

-- A linkless event: Open in Calendar, no Join.
T = later(600)
local lunchCtx = host.ctx({ calendar = calendar({ event("L@" .. T + 600, "Lunch", T + 600) }) })
clickTile(lunchCtx)
local lunch = live.popout(lunchCtx)
check("linkless card: no join", find(lunch, "join"), nil)
local openEvent = find(lunch, "open-event")
check("linkless card: open in Calendar", openEvent ~= nil, true)
host.reset()
if openEvent then
    openEvent.onClick(lunchCtx)
end
check("linkless card: opens the event", host.calls[1] and host.calls[1][2], "calendar open L@" .. T + 600)
check("linkless card: then closes", host.calls[2] and host.calls[2][2], "shell toggle mullion-live")

-- The tile of the alerted meeting, after its card was closed unanswered:
-- the manual card answers that alert, so it does not come back.
T = later(600)
local alerted = linked(T)
alerted.settings = CARD_ON
alerted.vars["mullion.alert"] =
    host.encode({ at = T, title = "Review", start = T + 600, finish = T + 2400, url = URL_A })
local alertedCtx = host.ctx(alerted)
check("alerted: the due card shows", find(live.popout(alertedCtx), "dismiss") ~= nil, true)
later(10)
clickTile(alertedCtx)
join = find(live.popout(alertedCtx), "join")
host.reset()
if join then
    join.onClick(alertedCtx)
end
check("alerted: manual Join answers the alert", host.store[meetings.ALERT_ANSWERED], T)

-- A due alert while a manual card of another meeting is open: the due card
-- shows, and the helper's trigger does not toggle the open panel shut.
T = later(600)
local routed = host.ctx(linked(T))
clickTile(routed)
local function title(tree): string?
    local node = find(tree, "title")
    return node and node.text
end
local routedCard = live.popout(routed)
check("due over manual: the manual card is open first", title(routedCard), "Review")
check("due over manual: manual, not an alert", find(routedCard, "open-event") ~= nil, true)
local dueData = linked(T)
dueData.settings = CARD_ON
dueData.vars["mullion.alert"] =
    host.encode({ at = T, title = "Standup", start = T + 120, finish = T + 1800, url = URL_B })
local dueCtx = host.ctx(dueData)
dueCtx.state = routed.state
host.reset()
live.trigger(dueCtx, { name = "alert" })
check("due over manual: no toggle", #host.calls, 0)
check("due over manual: the due card", title(live.popout(dueCtx)), "Standup")
later(3)
check("due over manual: still the due card", title(live.popout(dueCtx)), "Standup")
later(3)
live.trigger(dueCtx, { name = "alert" })
check("due over manual: the retry does not toggle", #host.calls, 0)

-- The media orb after a manual card: Now Playing.
T = later(600)
local orbCtx = host.ctx(linked(T))
clickTile(orbCtx)
local orb = find(live.render(orbCtx), "media")
check("orb: a popout tile", orb and orb.popout, true)
if orb and type(orb.onClick) == "function" then
    orb.onClick(orbCtx)
end
check("orb: Now Playing", live.popout(orbCtx).kind, "look.mediaPanel")
host.reset()
if orb and type(orb.onClick) == "function" then
    orb.onClick(orbCtx, { button = "left" })
end
check("orb: a click plays nothing", #host.calls, 0)
if orb and type(orb.onClick) == "function" then
    orb.onClick(orbCtx, { button = "middle" })
end
check("orb: a middle click plays or pauses", host.calls[1] and host.calls[1][2], "media toggle")

-- The Now Playing shortcut: switches an open meeting card or Extras, whose
-- redraw shows Now Playing (a toggle would close it); closes Now Playing;
-- opens it when no panel is open.
do
    local own = host.widget("mullion-live")
    local function press(ctx, open: boolean): number
        host.clock += 10
        host.reset()
        own.trigger(ctx, { name = "media" })
        if open then
            check("media shortcut: Now Playing", own.popout(ctx).kind, "look.mediaPanel")
        end
        host.fire()
        return #host.calls
    end
    local cardCtx = host.ctx(linked(later(600)))
    clickTile(cardCtx)
    check("media shortcut: the card is open", title(own.popout(cardCtx)), "Review")
    check("media shortcut: switches the card", press(cardCtx, true), 0)
    check("media shortcut: closes Now Playing", press(cardCtx, true), 1)
    local waiting = host.ctx({ mediaState = PLAYING })
    waiting.state.panel = "extras"
    check("media shortcut: Extras is open", own.popout(waiting).kind, "look.panel")
    check("media shortcut: switches Extras", press(waiting, true), 0)
    waiting.state.panel = "extras"
    own.popout(waiting)
    check("media shortcut: opens when closed", press(waiting, false), 1)
    -- A due card can't be switched: the shortcut closes it, at once, though
    -- another panel was drawn before it.
    waiting.state.panel = "extras"
    own.popout(waiting)
    local dueNow: { [string]: any } = linked(later(600))
    dueNow.settings = CARD_ON
    dueNow.vars["mullion.alert"] = alertVars(host.now)["mullion.alert"]
    dueNow.bar = { style = {}, workspaces = { { id = "1", focused = true } } }
    dueNow.workspaces = { { id = "1", focused = true } }
    local due = host.ctx(dueNow)
    check("media shortcut: the due card is open", title(own.popout(due)), "Standup")
    host.clock += 10
    host.reset()
    own.trigger(due, { name = "media" })
    check("media shortcut: closes the due card", #host.calls, 1)
    host.reset()
end

-- meetingCard off, the default: the helper's alert does nothing, the countdown tile and a
-- manual card stay. Own widget load: a fresh Opener.
do
    local offLive = host.widget("mullion-live")
    local T3 = later(3600)
    local off = {
        vars = alertVars(T3),
        media = { playing = true },
        mediaState = PLAYING,
    }
    local offCtx = host.ctx(off)
    host.reset()
    offLive.trigger(offCtx, { name = "alert" })
    check("card off: trigger alert makes no calls", #host.calls, 0)
    for _ = 1, 3 do
        check("card off: Now Playing, not the card", offLive.popout(offCtx).kind, "look.mediaPanel")
        host.now += 5
    end
    check("card off: no alert-only tile", find(offLive.render(host.ctx(off)), "meeting"), nil)
    local onAlert = { settings = { meetingCard = true }, vars = off.vars, media = off.media, mediaState = PLAYING }
    check(
        "card on, same fixture: the alert-only tile exists",
        find(offLive.render(host.ctx(onAlert)), "meeting") ~= nil,
        true
    )

    T3 = later(3600)
    local countdown = {
        settings = { meetingCard = false },
        calendar = calendar({ event("C@" .. T3 + 600, "Sync", T3 + 600) }),
        media = { playing = true },
        mediaState = PLAYING,
    }
    local cdCtx = host.ctx(countdown)
    local cdTile = find(offLive.render(cdCtx), "meeting")
    check("card off: countdown tile stays", cdTile ~= nil, true)
    host.reset()
    if cdTile and type(cdTile.onClick) == "function" then
        cdTile.onClick(cdCtx)
    end
    check("card off: tile click opens a manual card", find(offLive.popout(cdCtx), "buttons") ~= nil, true)
end

-- The ring on a vertical bar holds the minutes left (1-99); at 0 it keeps its glyph.
do
    local function ringCtx(offset: number)
        host.reset()
        local t0 = later(3600)
        return host.ctx({
            calendar = calendar({ event("M@" .. t0 + offset, "Sync", t0 + offset) }),
            vars = {
                ["mullion.meetings"] = host.encode({
                    at = t0,
                    meetings = {
                        { start = t0 + offset, finish = t0 + offset + 1800, title = "Sync", url = URL_A },
                    },
                }),
            },
        })
    end
    local twelve = host.widget("mullion-live").render(ringCtx(12 * 60))
    check("ring: tile", find(twelve, "meeting") ~= nil, true)
    local digits = find(twelve, "meeting-minutes")
    check("ring: minutes inside", digits and digits.text, "12")
    local zero = host.widget("mullion-live").render(ringCtx(0))
    check("ring at 0: tile", find(zero, "meeting") ~= nil, true)
    check("ring at 0: no minutes", find(zero, "meeting-minutes"), nil)
    check("ring at 0: no empty ring", find(zero, "meeting-ring"), nil)
    local lightHotCtx = ringCtx(3 * 60)
    lightHotCtx.data.appearance = "light"
    local lightHot = host.widget("mullion-live").render(lightHotCtx)
    local hotTrack = find(lightHot, "meeting-track")
    check("ring light hot: translucent white track", hotTrack and hotTrack.border, "#FFFFFF40")
end

-- Keep Awake and Secure Input tiles: what a click does.
do
    local NEVER = menubarVars({ at = host.now, items = {} })
    local awakeCtx = host.ctx({ vars = NEVER, awake = { on = true } })
    local awake = find(live.render(awakeCtx), "awake")
    check("awake: tile", awake ~= nil, true)
    check("awake: click turns it off", awake and awake.onClick, "session awake off")
    check("awake: right-click opens the menu", awake and awake.onRightClick, "shell menu")
    check("awake: help states and offers", awake and awake.help, "Keep Awake is on. Click to turn it off")
    check("awake: help fits", awake and #awake.help <= 75, true)
    check("awake: amber", awake and awake.fill, "warning/0.14")

    local secure =
        find(live.render(host.ctx({ vars = NEVER, bar = { style = { secureInput = true } } })), "secure-input")
    check("secure input: tile", secure ~= nil, true)
    check("secure input: no click", secure and secure.onClick, nil)
    check("secure input: no hover", secure and secure.hover, nil)
    check("secure input: no press", secure and secure.pressFill, nil)
    check("secure input: help fits", secure and #secure.help <= 75, true)
    check("secure input: amber", secure and secure.fill, "warning/0.14")
    -- The OmniWM tile may be off the bar, so this one shows without asking.
    local noIcon = menubarVars({ at = host.now, items = { omniwm = false } })
    local alone =
        find(live.render(host.ctx({ vars = noIcon, bar = { style = { secureInput = true } } })), "secure-input")
    check("secure input: OmniWM's menu bar icon off", alone ~= nil, true)
end

host.clock += 1
-- Music behind a video app in Now Playing stays reachable: the recipe's
-- reading (mullion.players) gives an orb and panel rows that pause and play
-- it (hold.behind).
do
    local VIBER = { bundle = "com.viber.osx", app = "Viber", title = "Video", playing = true }
    local START = host.now
    local function reading(players, at: number?)
        return { ["mullion.players"] = host.encode({ at = at or host.now, players = players }) }
    end
    local SONG = { id = "spotifast", playing = true, title = "Numb", artist = "Linkin Park" }
    -- Spotify mirrors the same Spotify Connect session.
    local MIRROR = { id = "spotify", playing = true, title = "Numb", artist = "Linkin Park" }
    local mediaPanel = host.lib("mullion/media-panel")
    local function panelRows(ctx)
        return mediaPanel.rows(ctx, { title = "Video", artist = "", bundle = VIBER.bundle, playing = true }, 300)
    end

    local w = host.widget("mullion-live")
    local ctx = host.ctx({ vars = reading({ SONG, MIRROR }), media = VIBER, mediaState = PLAYING })
    local playerOrb = find(w.render(ctx), "background-player")
    check("players: orb behind Viber", playerOrb ~= nil, true)
    check(
        "players: says it plays",
        playerOrb and playerOrb.help,
        "Spotifast: Numb is playing. Click for controls, middle-click to pause"
    )
    check("players: the orb opens the panel", playerOrb and playerOrb.popout, true)
    local rows = panelRows(ctx)
    check("players: a panel row", find(rows, "panel-player:spotifast") ~= nil, true)
    check("players: the mirror is not listed twice", find(rows, "panel-player:spotify"), nil)

    host.reset()
    playerOrb.onClick(ctx)
    check("players: the orb click sends nothing", #host.calls, 0)
    local pauseRow = find(panelRows(ctx), "panel-player:spotifast")
    check("players: pause row", (find(panelRows(ctx), "panel-player:spotifast:bleed") or {}).help, "Pause Spotifast")
    if pauseRow then
        pauseRow.onClick(ctx)
    end
    check("players: the row pauses Spotifast", host.calls[1] and host.calls[1][2], "mullion-player-spotifast-pause")
    -- Paused at once, before the recipe reads it again: the orb stays, dimmed.
    local dimmed = find(w.render(ctx), "background-player")
    check(
        "players: the orb stays once paused",
        dimmed and dimmed.help,
        "Spotifast: Numb is paused. Click for controls, middle-click to play"
    )
    local row = find(panelRows(ctx), "panel-player:spotifast")
    check("players: paused row", (find(panelRows(ctx), "panel-player:spotifast:bleed") or {}).help, "Play Spotifast")
    host.reset()
    if row then
        row.onClick(ctx)
    end
    check("players: the row plays it", host.calls[1] and host.calls[1][2], "mullion-player-spotifast-play")

    -- A meeting's Join pauses it too (meetings.joinCall).
    w.render(ctx)
    host.reset()
    meetings.joinCall(ctx, URL_A)
    check(
        "players: Join pauses it",
        host.calls[#host.calls] and host.calls[#host.calls][2],
        "mullion-player-spotifast-pause"
    )

    -- A later reading (still playing) wins over the click.
    local joined = find(w.render(ctx), "background-player")
    check(
        "players: paused by Join",
        joined and joined.help,
        "Spotifast: Numb is paused. Click for controls, middle-click to play"
    )
    host.now = START + 5
    ctx.data.vars = reading({ SONG })
    local reread = find(w.render(ctx), "background-player")
    check(
        "players: a later reading shows",
        reread and reread.help,
        "Spotifast: Numb is playing. Click for controls, middle-click to pause"
    )
    host.now = START

    -- Spotifast in Now Playing itself: nothing besides it.
    local front = host.widget("mullion-live")
    local frontCtx = host.ctx({
        vars = reading({ SONG }),
        media = { bundle = "rocks.spotifast.Spotifast", title = "Numb", playing = true },
        mediaState = PLAYING,
    })
    check("players: none when it is Now Playing", find(front.render(frontCtx), "background-player"), nil)
    check("players: no row then", find(panelRows(frontCtx), "panel-player:spotifast"), nil)

    -- Spotify in Now Playing and Spotifast with the same session: one song,
    -- so nothing besides it, whichever the reading lists first.
    local mirrored = host.widget("mullion-live")
    local mirroredCtx = host.ctx({
        vars = reading({ SONG, MIRROR }),
        media = { bundle = "com.spotify.client", title = "Numb", artist = "Linkin Park", playing = true },
        mediaState = PLAYING,
    })
    check("players: no orb for the song in Now Playing", find(mirrored.render(mirroredCtx), "background-player"), nil)

    -- The same song paused in the player listed first: the one that plays is
    -- the one to reach.
    local PAUSED = { id = "spotifast", playing = false, title = "Numb", artist = "Linkin Park" }
    local second = host.widget("mullion-live")
    local secondCtx = host.ctx({ vars = reading({ PAUSED, MIRROR }), media = VIBER, mediaState = PLAYING })
    local secondOrb = find(second.render(secondCtx), "background-player")
    check(
        "players: the one playing stands for the song",
        secondOrb and secondOrb.help,
        "Spotify: Numb is playing. Click for controls, middle-click to pause"
    )
    check("players: the paused one is not listed", find(panelRows(secondCtx), "panel-player:spotifast"), nil)
    -- Paused from its row, it stays the one listed once the reading has both
    -- paused, so Play starts the player that was paused.
    local secondRow = find(panelRows(secondCtx), "panel-player:spotify")
    if secondRow then
        secondRow.onClick(secondCtx)
    end
    host.now = START + 5
    local MIRROR_PAUSED = { id = "spotify", playing = false, title = "Numb", artist = "Linkin Park" }
    secondCtx.data.vars = reading({ PAUSED, MIRROR_PAUSED })
    secondOrb = find(second.render(secondCtx), "background-player")
    check(
        "players: the one paused stays",
        secondOrb and secondOrb.help,
        "Spotify: Numb is paused. Click for controls, middle-click to play"
    )
    secondRow = find(panelRows(secondCtx), "panel-player:spotify")
    host.reset()
    if secondRow then
        secondRow.onClick(secondCtx)
    end
    check("players: Play starts it again", host.calls[1] and host.calls[1][2], "mullion-player-spotify-play")
    -- The other one starts: it is the one to reach.
    host.now = START + 10
    secondCtx.data.vars = reading({ SONG, MIRROR_PAUSED })
    secondOrb = find(second.render(secondCtx), "background-player")
    check(
        "players: the other one starts",
        secondOrb and secondOrb.help,
        "Spotifast: Numb is playing. Click for controls, middle-click to pause"
    )
    host.now = START

    -- Paused behind Viber: an orb and a row to play it.
    local paused = host.widget("mullion-live")
    local pausedCtx = host.ctx({
        vars = reading({ { id = "spotifast", playing = false, title = "Numb", artist = "" } }),
        media = VIBER,
    })
    check("players: paused, a dimmed orb", find(paused.render(pausedCtx), "background-player") ~= nil, true)
    check("players: paused, a row", find(panelRows(pausedCtx), "panel-player:spotifast") ~= nil, true)

    -- Without the recipe, or with an old reading: nothing.
    local off = host.widget("mullion-live")
    local offCtx = host.ctx({ vars = FRESH, media = VIBER })
    check("players: no orb without the recipe", find(off.render(offCtx), "background-player"), nil)
    local old = host.widget("mullion-live")
    local oldCtx = host.ctx({ vars = reading({ SONG }, START - 600), media = VIBER })
    check("players: no orb from an old reading", find(old.render(oldCtx), "background-player"), nil)

    -- A middle click on the orb pauses or plays it from the bar.
    local mid = host.widget("mullion-live")
    local midCtx = host.ctx({ vars = reading({ SONG }), media = VIBER, mediaState = PLAYING })
    host.reset()
    find(mid.render(midCtx), "background-player").onClick(midCtx, { button = "middle" })
    check("players: a middle click pauses it", host.calls[1] and host.calls[1][2], "mullion-player-spotifast-pause")
    local midPaused = find(mid.render(midCtx), "background-player")
    check(
        "players: the orb stays, paused",
        midPaused and midPaused.help,
        "Spotifast: Numb is paused. Click for controls, middle-click to play"
    )
    host.reset()
    if midPaused then
        midPaused.onClick(midCtx, { button = "middle" })
    end
    check(
        "players: a second middle click plays it",
        host.calls[1] and host.calls[1][2],
        "mullion-player-spotifast-play"
    )
end

-- With a bar per display, the trigger reaches every bar: the one on the
-- display with keyboard focus opens the card, whichever is asked first.
do
    -- Two bars, "A" first, each showing its own workspace; `focused` is the
    -- workspace with keyboard focus (nil: one no bar shows).
    local function bars(at: number, focused: string?)
        local vars = alertVars(at)
        local workspaces = { { id = "A", focused = focused == "A" }, { id = "B", focused = focused == "B" } }
        local function bar(id: string)
            return host.ctx({
                settings = CARD_ON,
                vars = vars,
                workspaces = workspaces,
                bar = { style = {}, workspaces = { { id = id, focused = true, windows = {} } } },
            })
        end
        return bar("A"), bar("B")
    end
    local function toggles(widget, ctx): number
        host.reset()
        widget.trigger(ctx, { name = "alert" })
        return #host.calls
    end
    host.now += 3600
    for _, focused in { "A", "B" } do
        local two = host.widget("mullion-live")
        local start = host.now
        local a, b = bars(start, focused)
        check("focus on " .. focused .. ": bar A", toggles(two, a), if focused == "A" then 1 else 0)
        check("focus on " .. focused .. ": bar B", toggles(two, b), if focused == "B" then 1 else 0)
        -- The helper's second trigger, when the panel never drew: the same bar.
        host.now = start + 8
        check("focus on " .. focused .. ", retry: bar A", toggles(two, a), if focused == "A" then 1 else 0)
        check("focus on " .. focused .. ", retry: bar B", toggles(two, b), if focused == "B" then 1 else 0)
        host.now = start + 3600
    end
    -- No bar on the focused display: the second trigger opens it on one bar.
    local two = host.widget("mullion-live")
    local start = host.now
    local a, b = bars(start, nil)
    check("no focused bar: bar A waits", toggles(two, a), 0)
    check("no focused bar: bar B waits", toggles(two, b), 0)
    host.now = start + 8
    check("no focused bar, retry: one opens", toggles(two, a) + toggles(two, b), 1)
end

-- Now Playing orb paused state: a dark scrim over the full artwork,
-- and centered pause.fill glyph visible only while paused; playing stays clean.
do
    local liveOrb = host.widget("mullion-live")
    local timed = { duration = 200, elapsed = 50, sampledAt = host.now, rate = 1 }
    local playingTree = liveOrb.render(
        host.ctx({ vars = FRESH, media = timed, mediaState = { title = "Song", playing = true, help = "Song" } })
    )
    local playingArt = find(playingTree, "media-art-frame")
    local playingPause = find(playingTree, "media-paused")
    check("media playing: full art opacity", playingArt ~= nil and (playingArt.opacity or 1) == 1, true)
    check("media playing: pause glyph hidden", playingPause and playingPause.opacity, 0)
    check("media playing: pause glyph name", playingPause and playingPause.name, "pause.fill")
    local playingScrim = find(playingTree, "media-scrim")
    check("media playing: no scrim", playingScrim and playingScrim.opacity, 0)

    local pausedTree = liveOrb.render(
        host.ctx({ vars = FRESH, media = timed, mediaState = { title = "Song", playing = false, help = "Song" } })
    )
    local pausedArt = find(pausedTree, "media-art-frame")
    local pausedGlyph = find(pausedTree, "media-paused")
    check("media paused: art stays whole", pausedArt ~= nil and (pausedArt.opacity or 1) == 1, true)
    local pausedScrim = find(pausedTree, "media-scrim")
    check("media paused: scrim dims it", pausedScrim and pausedScrim.opacity, 1)
    check("media paused: pause glyph visible", pausedGlyph and pausedGlyph.opacity > 0, true)
    check("media paused: pause glyph opacity", pausedGlyph and pausedGlyph.opacity, 1)
    -- A dark disc seats the glyph over bright covers; hidden while playing.
    local pausedDisc = find(pausedTree, "media-paused-disc")
    check("media paused: disc behind the glyph", pausedDisc and pausedDisc.opacity, 1)
    check(
        "media playing: no disc",
        find(playingTree, "media-paused-disc") and find(playingTree, "media-paused-disc").opacity,
        0
    )
    -- Paused, the ring's track fades so it doesn't read as a second rim.
    local pausedTrack = find(pausedTree, "media-perim-track")
    check("media paused: faint track", pausedTrack and pausedTrack.border, "foreground/0.10")
    check(
        "media paused: arc",
        find(pausedTree, "media-perim-fill") and find(pausedTree, "media-perim-fill").fill,
        "foreground/0.65"
    )
end

-- Horizontal meeting tile parity: live call with a link uses accent + alert
-- fill and people, never a camera (the mullion-privacy widget's camera is the one in use), hot without a link uses warning + alert fill, upcoming with a link uses
-- accent tint without fill; clicks still open the meeting card.
do
    local hLive = host.widget("mullion-live")
    local function hMeeting(offset: number, url: string?)
        local t0 = later(3600)
        local vars: { [string]: any } = { ["mullion.menubar"] = FRESH["mullion.menubar"] }
        if url then
            vars["mullion.meetings"] = host.encode({
                at = t0,
                meetings = {
                    { start = t0 + offset, finish = t0 + offset + 1800, title = "Sync", url = url },
                },
            })
        end
        local ctx = host.ctx({
            bar = { style = { vertical = false } },
            calendar = calendar({ event("H@" .. t0 + offset, "Sync", t0 + offset) }),
            vars = vars,
        })
        local meetingTile = find(hLive.render(ctx), "meeting")
        local glyphColor = meetingTile and meetingTile[2] and meetingTile[2][1] and meetingTile[2][1].color
        local textColor = meetingTile and meetingTile[3] and meetingTile[3].color
        return ctx, meetingTile, glyphColor, textColor
    end

    local liveCtx, liveTile, liveGlyph, liveText = hMeeting(0, URL_A)
    local liveSymbol = liveTile and liveTile[2] and liveTile[2][1] and liveTile[2][1].name
    check("horizontal live call: people, not a camera", liveSymbol, "person.2.fill")
    check("horizontal live call: glyph tint", liveGlyph, "accent")
    check("horizontal live call: text tint", liveText, "accent")
    check("horizontal live call: alert fill", liveTile and liveTile.fill, "accent/0.14")
    check("horizontal live call: hover", liveTile and liveTile.hover, "accent/0.22")
    check("horizontal live call: pressFill", liveTile and liveTile.pressFill, "accent/0.28")
    liveTile.onClick(liveCtx)
    check("horizontal live call: click opens meeting card", liveCtx.state.panel, "meeting")

    local hotCtx, hotTile, hotGlyph, hotText = hMeeting(3 * 60, nil)
    check("horizontal hot meeting: glyph tint", hotGlyph, "warning")
    check("horizontal hot meeting: text tint", hotText, "warning")
    check("horizontal hot meeting: alert fill", hotTile and hotTile.fill, "warning/0.14")
    check("horizontal hot meeting: hover", hotTile and hotTile.hover, "warning/0.22")
    check("horizontal hot meeting: pressFill", hotTile and hotTile.pressFill, "warning/0.28")
    hotTile.onClick(hotCtx)
    check("horizontal hot meeting: click opens meeting card", hotCtx.state.panel, "meeting")

    local upCtx, upTile, upGlyph, upText = hMeeting(10 * 60, URL_A)
    check("horizontal upcoming link: glyph tint", upGlyph, "accent")
    check("horizontal upcoming link: text tint", upText, "accent")
    check("horizontal upcoming link: no fill", upTile and upTile.fill, nil)
    check("horizontal upcoming link: default hover", upTile and upTile.hover, "foreground/0.08")
    check("horizontal upcoming link: default pressFill", upTile and upTile.pressFill, "foreground/0.15")
    upTile.onClick(upCtx)
    check("horizontal upcoming link: click opens meeting card", upCtx.state.panel, "meeting")

    -- Light Mode status contrast: privacy/alert tiles use solid semantic discs
    -- with white ink so orange/green/red glyphs stay crisp over warm wallpapers.
    local function drawMic(appearance: string): any
        local ctx =
            host.ctx({ appearance = appearance, privacy = { microphone = true }, microphone = { muted = false } })
        ctx.instance = { options = {} }
        return host.widget("mullion-privacy").render(ctx)
    end
    local function findGlyph(node: any, name: string): any
        if type(node) ~= "table" then
            return nil
        end
        if node.name == name then
            return node
        end
        for k, child in node do
            if k ~= "kind" then
                local found = findGlyph(child, name)
                if found then
                    return found
                end
            end
        end
        return nil
    end
    local lightMicTree = drawMic("light")
    local lightMic = find(lightMicTree, "mic")
    local lightGlyph = findGlyph(lightMicTree, "mic.fill")
    check("light mode mic: warning wash", lightMic and lightMic.fill, "warning/0.20")
    check("light mode mic: amber glyph ink", lightGlyph and lightGlyph.color, "#8F2500")
    local darkMicTree = drawMic("dark")
    local darkMic = find(darkMicTree, "mic")
    local darkGlyph = findGlyph(darkMicTree, "mic.fill")
    check("dark mode mic: translucent warning fill", darkMic and darkMic.fill, "warning/0.16")
    check("dark mode mic: warning glyph ink", darkGlyph and darkGlyph.color, "warning")
end

-- "shell trigger mullion-live media" opens the panel on the display with focus,
-- whichever bar hears of it first.
do
    local function bar(focused: boolean): any
        return host.ctx({
            bar = { style = {}, workspaces = { { id = "1", focused = true } } },
            workspaces = { { id = "1", focused = focused } },
        })
    end
    host.clock += 10
    host.reset()
    live.trigger(bar(false), { name = "media" })
    -- The displays hear of a press a moment apart.
    host.fire(0.02)
    check("media trigger: not on the other display", #host.calls, 0)
    live.trigger(bar(true), { name = "media" })
    check("media trigger: on the focused one", host.calls[1] and host.calls[1][2], "shell toggle mullion-live")
    host.fire()
    check("media trigger: once", #host.calls, 1)
end

-- Two meetings due together share the card: it names the other, Hide goes
-- on to it in the open panel, and the second Hide closes the panel.
do
    local t = later(600)
    local function due(name: string, url: string)
        return { title = name, start = t + 60, finish = t + 1800, url = url }
    end
    local alert: any = due("Standup", URL_A)
    alert.at, alert.others = t, { due("Review", URL_B) }
    local ctx = host.ctx({ settings = CARD_ON, vars = { ["mullion.alert"] = host.encode(alert) } })
    host.reset()
    live.trigger(ctx, { name = "alert" })
    local shared = live.popout(ctx)
    check("due together: first card", find(shared, "title").text, "Standup")
    check("due together: names the other", find(shared, "also").text, "Also starting: Review")
    table.clear(host.calls)
    find(shared, "dismiss").onClick(ctx)
    check("due together: the panel stays", #host.calls, 0)
    shared = live.popout(ctx)
    check("due together: second card", find(shared, "title").text, "Review")
    check("due together: nothing else", find(shared, "also"), nil)
    find(shared, "dismiss").onClick(ctx)
    check("due together: closes", host.calls[1] and host.calls[1][2], "shell toggle mullion-live")
    host.reset()
end

-- The join shortcut skips an ignored meeting.
do
    local t = later(600)
    local ctx = host.ctx({
        vars = {
            ["mullion.meetings"] = host.encode({
                at = t,
                meetings = { { start = t + 60, finish = t + 1800, title = "Standup", url = URL_A } },
            }),
        },
    })
    host.reset()
    meetings.ignore({ title = "Standup", start = t + 60, finish = t + 1800, url = URL_A })
    live.trigger(ctx, { name = "join" })
    check("join: not an ignored meeting", host.calls[1] and host.calls[1][1], "log")
    host.reset()
end

-- Three overlapping events: the tile and the card are about the alerted one,
-- also when one without a call starts at the same time and is listed first.
do
    local t = later(600)
    local ctx = host.ctx({
        settings = CARD_ON,
        calendar = calendar({
            event("A", "Workshop", t - 900),
            event("C", "Lunch", t + 60),
            event("B", "Standup", t + 60),
        }),
        vars = {
            ["mullion.meetings"] = host.encode({
                at = t,
                meetings = {
                    { start = t + 60, finish = t + 1860, title = "Standup", url = URL_B },
                },
            }),
            ["mullion.alert"] = host.encode({
                at = t,
                title = "Standup",
                start = t + 60,
                finish = t + 1860,
                url = URL_B,
            }),
        },
    })
    local shown = meetings.shown(ctx)
    check("overlapping: the alerted meeting", shown and shown.title, "Standup")
    check("overlapping: its alert", shown and shown.alertAt, t)
end

host.done("live-widget")
