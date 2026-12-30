-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for joining a call and the meeting card's buttons
-- (styles/mullion/lib/mullion/meetings.luau), and the live widget's
-- "join" trigger, with the fake host (tests/host.luau). Run: just test, or
-- zsh tests/sources.zsh && luau tests/meetings-ui.test.luau

local host = require("./host")
local check, find = host.check, host.find

local meetings = host.lib("mullion/meetings")
local NOW = host.now
local URL = "https://meet.google.com/aaa-bbbb-ccc"

local function commands(): string
    local list = {}
    for _, call in host.calls do
        table.insert(list, call[1] .. " " .. tostring(call[2]))
    end
    return table.concat(list, ", ")
end

-- Join opens the call, then pauses what plays, and only then: without a player that answers,
-- "media pause" would send the play/pause key and start the music.
host.reset()
meetings.joinCall(host.ctx({ media = { playing = true } }), URL)
check("join while playing", commands(), "open " .. URL .. ", run media pause")
host.reset()
meetings.joinCall(host.ctx({ media = { playing = false } }), URL)
check("join while paused", commands(), "open " .. URL)
host.reset()
meetings.joinCall(host.ctx({}), URL)
check("join without a player", commands(), "open " .. URL)

-- Why there are no call links: the panel's hint for each error of the
-- helper's (meetings.zsh).
for reason, want in
    {
        ["no-access"] = "Call links need Full Disk Access for OmniWM, or mullion-helper 0.2.0",
        ["no-calendar"] = "Call links need Calendars access for OmniWM",
        ["query-failed"] = "Could not read call links from Calendar",
    }
do
    local reading = host.encode({ at = NOW, error = reason, meetings = {} })
    check("problem: " .. reason, meetings.problem(host.ctx({ vars = { ["mullion.meetings"] = reading } })), want)
end
local fine = host.encode({ at = NOW, meetings = {} })
check("problem: none", meetings.problem(host.ctx({ vars = { ["mullion.meetings"] = fine } })), nil)

-- Music behind a video is paused from any widget's Join: the calendar
-- panel's has none of the Live Activity's state.
host.reset()
local behind = {
    ["mullion.players"] = host.encode({
        at = NOW,
        players = {
            { id = "spotify", playing = true, title = "Numb", artist = "Linkin Park" },
            { id = "music", playing = false, title = "Creep", artist = "Radiohead" },
        },
    }),
}
meetings.joinButton(URL).onClick(host.ctx({ vars = behind, media = { playing = true, bundle = "com.viber.osx" } }))
check(
    "join with music behind a video",
    commands(),
    "open " .. URL .. ", run media pause, flex mullion-player-spotify-pause"
)

-- OmniWM refuses the recipe's command outside a click (the join shortcut),
-- and a click's second one: the call opens all the same, and a player that
-- was not paused still shows as playing.
local hold = host.lib("mullion/media-hold")
local two = {
    at = NOW,
    players = {
        { id = "spotify", playing = true, title = "Numb", artist = "Linkin Park" },
        { id = "music", playing = true, title = "Creep", artist = "Radiohead" },
    },
}
for left, want in { [0] = "spotify music", [1] = "music" } do
    host.reset()
    host.flexLeft = left
    local ctx = host.ctx({ vars = { ["mullion.players"] = host.encode(two) } })
    check("join, " .. left .. " recipe commands: no error", (pcall(meetings.joinCall, ctx, URL)), true)
    check("join, " .. left .. " recipe commands: opens", host.calls[1] and host.calls[1][2], URL)
    local playing = {}
    for _, p in hold.behind(ctx.state, two, nil) do
        if p.playing then
            table.insert(playing, p.id)
        end
    end
    check("join, " .. left .. " recipe commands: still playing", table.concat(playing, " "), want)
end

-- The card's buttons answer the alert, then close the panel.
local alert =
    { at = NOW, title = "Standup", start = NOW + 120, finish = NOW + 1800, url = URL, service = "Google Meet" }
local card = meetings.alertCard(host.ctx({}), alert, "shell toggle mullion-live")
local join, dismiss = find(card, "join"), find(card, "dismiss")
check("card: join button", type(join and join.onClick), "function")
check("card: ignore button", type(dismiss and dismiss.onClick), "function")
-- "Hide", not "Ignore": the button hides the tile too, until the meeting ends.
check("card: hide label", dismiss and dismiss[2] and dismiss[2][1] and dismiss[2][1].text, "Hide")
check("card: hide tooltip", dismiss and dismiss.help, "Hide this meeting: its tile and alert, until it ends")

host.reset()
join.onClick(host.ctx({ media = { playing = true } }))
check("join: open, pause, close", commands(), "open " .. URL .. ", run media pause, run shell toggle mullion-live")
check("join: answered", host.store[meetings.ALERT_ANSWERED], NOW)

host.reset()
dismiss.onClick(host.ctx({ media = { playing = true } }))
check("dismiss: only closes", commands(), "run shell toggle mullion-live")
check("dismiss: answered", host.store[meetings.ALERT_ANSWERED], NOW)
check("dismiss: ignored", meetings.ignored(alert), true)
check("dismiss: another start is not", meetings.ignored({ title = "Standup", start = NOW + 86520, url = URL }), false)
check(
    "dismiss: another call at that time is not",
    meetings.ignored({ title = "Standup", start = NOW + 120, url = "https://meet.google.com/ddd-eeee-fff" }),
    false
)
check("dismiss: without a link, by title", meetings.ignored({ title = "Standup", start = NOW + 120 }), true)

-- A second dismissal keeps the first; one over is dropped.
meetings.ignore({ title = "Over", start = NOW - 3600, finish = NOW - 60 })
meetings.ignore({ title = "Other", start = NOW + 300, finish = NOW + 900 })
check("dismiss two: first kept", meetings.ignored(alert), true)
check("dismiss two: ended one dropped", #host.store[meetings.IGNORED], 2)

-- No call link: no Join button.
local noLink =
    meetings.alertCard(host.ctx({}), { at = NOW, title = "1:1", start = NOW + 120, finish = NOW + 1800 }, "x")
check("card without link: no join", find(noLink, "join"), nil)

-- A card opened by hand (no `at`): Open in Calendar too.
local byHand = meetings.alertCard(
    host.ctx({}),
    { title = "Review", start = NOW + 600, finish = NOW + 2400, url = URL, service = "Google Meet", eventId = "R@1" },
    "shell toggle mullion-live"
)
check("card by hand: dismiss", find(byHand, "dismiss") ~= nil, true)
check("card by hand: open in Calendar", find(byHand, "open-event") ~= nil, true)
check("card by hand: join", find(byHand, "join") ~= nil, true)

-- freshAlert: the published alert while its card is due.
local function alertCtx(value)
    return host.ctx({ vars = { ["mullion.alert"] = host.encode(value) } })
end
local published = { at = NOW, title = "Standup", start = NOW + 120, finish = NOW + 1800, url = URL }
host.reset()
check("fresh: due", meetings.freshAlert(alertCtx(published)) ~= nil, true)
check("fresh: none published", meetings.freshAlert(host.ctx({})), nil)
check(
    "fresh: too old",
    meetings.freshAlert(alertCtx({ at = NOW - 600, title = "x", start = NOW - 480, finish = NOW + 1800 })),
    nil
)
check(
    "fresh: meeting over",
    meetings.freshAlert(alertCtx({ at = NOW - 60, title = "x", start = NOW - 1800, finish = NOW - 1 })),
    nil
)
host.store[meetings.ALERT_ANSWERED] = NOW
check("fresh: answered", meetings.freshAlert(alertCtx(published)), nil)

-- openCard: toggles the panel once per alert and remembers it.
host.reset()
local due = alertCtx(published)
meetings.openCard(due, "shell toggle mullion-live")
check("open: toggles", commands(), "run shell toggle mullion-live")
check("open: remembered", host.store[meetings.ALERT_OPENED], NOW)
host.reset()
meetings.openCard(
    alertCtx({ at = NOW, title = "x", start = NOW - 1800, finish = NOW - 1 }),
    "shell toggle mullion-live"
)
check("open: not for a meeting over", commands(), "")

-- "omniwmctl shell trigger mullion-live join" pauses like the Join button.
local live = host.widget("mullion-live")
local meetingsVar =
    host.encode({ at = NOW, meetings = { { start = NOW + 60, finish = NOW + 1800, title = "Standup", url = URL } } })
host.reset()
live.trigger(host.ctx({ vars = { ["mullion.meetings"] = meetingsVar }, media = { playing = true } }), { name = "join" })
check("live join: opens then pauses", commands(), "open " .. URL .. ", run media pause")

host.done("meetings-ui")
