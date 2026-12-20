-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for the meeting alert ("The meeting alert" in styles/mullion/lib/
-- mullion/links.luau): when the meeting card shows and what it says. Run:
-- luau tests/meeting-alert.test.luau
--
-- OmniShell's json global is stood in for, as in tests/meetings.test.luau:
-- json.decode looks the text up in DECODED.

local test = require("./check")
local vars = require("../styles/mullion/lib/mullion/vars")
local links = require("../styles/mullion/lib/mullion/links")

local DECODED = {}
-- selene: allow(global_usage) -- the stubbed environment falls back to the real globals
setfenv(
    vars.read,
    setmetatable({
        json = test.json(DECODED),
    }, { __index = _G }) :: any
)

local check = test.check

local NOW = 1796652000
local MINUTE = 60
local readings = 0

-- A context whose mullion.alert holds `value` (nil: unset).
local function context(value)
    readings += 1
    local text = "alert " .. readings
    DECODED[text] = value
    local data = { vars = { ["mullion.alert"] = if value ~= nil then text else nil } }
    return {
        select = function(key: string, name: string)
            local found = data[key]
            return if type(found) == "table" then found[name] else nil
        end,
    }
end

local function read(value)
    return links.alert(context(value))
end

-- Reading the helper's value.
check("unset", read(nil), nil)
check("no start", read({ at = NOW, title = "x", finish = NOW }), nil)
check("no at", read({ title = "x", start = NOW, finish = NOW + MINUTE }), nil)
check("start not a number", read({ at = NOW, title = "x", start = "soon", finish = NOW }), nil)
local a = read({
    at = NOW,
    title = "All-Hands",
    start = NOW + MINUTE,
    finish = NOW + 46 * MINUTE,
    url = "https://meet.google.com/abc-defg-hij",
}) :: any
check("title", a.title, "All-Hands")
check("url", a.url, "https://meet.google.com/abc-defg-hij")
check("service", a.service, "Google Meet")
check("finish", a.finish, NOW + 46 * MINUTE)
check("untitled", (read({ at = NOW, title = "", start = NOW, finish = NOW + MINUTE }) :: any).title, "Meeting")
-- Only calls Join would open elsewhere: an unknown host gets no button.
local odd = read({ at = NOW, title = "x", start = NOW, finish = NOW + MINUTE, url = "https://evilzoom.us/j/1" }) :: any
check("unknown service: no url", odd.url, nil)
check("unknown service: no name", odd.service, nil)
-- No end: on for 15 minutes after the start, as links.ends counts it.
check("no end", (read({ at = NOW, title = "x", start = NOW, finish = NOW }) :: any).finish, NOW + 15 * MINUTE)

-- Meetings due together: the first not left out, and the others' titles.
local together = {
    at = NOW,
    title = "A",
    start = NOW + MINUTE,
    finish = NOW + 30 * MINUTE,
    others = {
        { title = "B", start = NOW + MINUTE, finish = NOW + 30 * MINUTE, url = "https://zoom.us/j/2" },
        { title = "broken" },
        { title = "C", start = NOW + MINUTE, finish = NOW + 30 * MINUTE },
    },
}
local lead = read(together) :: any
check("together: first", lead.title, "A")
check("together: also", lead.also, "B, C")
local second = links.alert(context(together), function(m)
    return m.title == "A"
end) :: any
check("together: first skipped", second.title, "B")
check("together: same alert", second.at, NOW)
check("together: its own link", second.url, "https://zoom.us/j/2")
check("together: also without it", second.also, "C")
check(
    "together: all skipped",
    links.alert(context(together), function()
        return true
    end),
    nil
)

-- The line under the title.
check("61 s before", links.alertLead(a, NOW - 1), "Starts in 1 min")
check("5 min before", links.alertLead(a, NOW + MINUTE - 5 * MINUTE), "Starts in 5 min")
check("20 s before", links.alertLead(a, NOW + MINUTE - 20), "Starting now")
check("at the start", links.alertLead(a, NOW + MINUTE), "Starting now")
check("2 min in", links.alertLead(a, NOW + 3 * MINUTE), "Started 2 min ago")

-- When the Live Activity panel shows the card instead of Now Playing.
check("fresh", links.alertFresh(a, NOW + 10, nil), true)
check("answered", links.alertFresh(a, NOW + 10, NOW), false)
check("an older answer", links.alertFresh(a, NOW + 10, NOW - 3600), true)
check("stale", links.alertFresh(a, NOW + links.ALERT_FRESH, nil), false)
check("from the future", links.alertFresh(a, NOW - 60, nil), false)
local short = read({ at = NOW, title = "x", start = NOW - 30 * MINUTE, finish = NOW + 30 }) :: any
check("over", links.alertFresh(short, NOW + 30, nil), false)

-- Opening the card (links.cardToggle). A closed panel: toggle it open; the
-- same alert again: nothing, and the check later finds the panel drew.
local o = links.opener(nil)
check("closed: toggle", links.cardToggle(o, a, NOW, nil), true)
check("same alert: no toggle", links.cardToggle(o, a, NOW + 1, nil), false)
links.panelDrawn(o, NOW + 1)
check("opened: check passes", links.cardToggle(o, a, NOW + links.CARD_CHECK, nil), false)
check("checked once", o.checked, true)
-- An open panel (it drew a moment ago): it shows the card already, so no
-- toggle, which would close it.
o = links.opener(nil)
links.panelDrawn(o, NOW - 5)
check("open: no toggle", links.cardToggle(o, a, NOW, nil), false)
links.panelDrawn(o, NOW)
check("open: drew since, no toggle", links.cardToggle(o, a, NOW + links.CARD_CHECK, nil), false)
-- It looked open but had just closed, or the toggle closed it: no draw
-- since, so the check toggles it once.
o = links.opener(nil)
links.panelDrawn(o, NOW - 5)
check("closed after all: no toggle yet", links.cardToggle(o, a, NOW, nil), false)
check("too soon to check", links.cardToggle(o, a, NOW + links.CARD_CHECK - 1, nil), false)
check("closed after all: toggle", links.cardToggle(o, a, NOW + links.CARD_CHECK, nil), true)
check("toggled once", links.cardToggle(o, a, NOW + 2 * links.CARD_CHECK, nil), false)
-- A panel that drew long ago is closed.
o = links.opener(nil)
links.panelDrawn(o, NOW - links.PANEL_OPEN - 1)
check("drew long ago: toggle", links.cardToggle(o, a, NOW, nil), true)
-- No alert, an answered one, or one opened before a reload: nothing.
o = links.opener(nil)
check("no alert", links.cardToggle(o, nil, NOW, nil), false)
check("answered: no toggle", links.cardToggle(o, a, NOW, NOW), false)
o = links.opener(NOW)
check("opened before a reload", links.cardToggle(o, a, NOW, nil), false)
check("opened before a reload: no check", links.cardToggle(o, a, NOW + links.CARD_CHECK, nil), false)
-- A second meeting while the first one's card is open: no toggle.
o = links.opener(nil)
check("first card", links.cardToggle(o, a, NOW, nil), true)
links.panelDrawn(o, NOW + 1)
local b = read({ at = NOW + 2, title = "Next", start = NOW + 2 * MINUTE, finish = NOW + 30 * MINUTE }) :: any
check("second card: panel open, no toggle", links.cardToggle(o, b, NOW + 2, nil), false)

-- What the panel shows (links.panelAlert). Opened for the card: the card,
-- while it stays open.
o = links.opener(nil)
check("toggled open", links.cardToggle(o, a, NOW, nil), true)
check("card shows", links.panelAlert(o, a, NOW, nil), a)
check("card stays", links.panelAlert(o, a, NOW + 5, nil), a)
check("card stays a while", links.panelAlert(o, a, NOW + 10, nil), a)
-- Closed by a click elsewhere, then opened from the capsule: Now Playing,
-- and the card does not come back, nor does the helper's check open it.
check("reopened: now playing", links.panelAlert(o, a, NOW + 30, nil), nil)
check("reopened: still now playing", links.panelAlert(o, a, NOW + 35, nil), nil)
check("dismissed: no toggle", links.cardToggle(o, a, NOW + 40, nil), false)
-- Opened by cardToggle a moment ago (its check), after the card drew in a
-- panel the first toggle closed: that is not the user, so the card shows.
o = links.opener(nil)
links.panelDrawn(o, NOW - 2)
check("looked open", links.cardToggle(o, a, NOW, nil), false)
check("card drew", links.panelAlert(o, a, NOW, nil), a)
check("check toggles", links.cardToggle(o, a, NOW + 10, nil), false)
o.drawsThen = o.draws
o.checked = false
check("check toggles again", links.cardToggle(o, a, NOW + 10, nil), true)
check("own opening: card", links.panelAlert(o, a, NOW + 11, nil), a)
-- Now Playing open as the alert comes: the card replaces it in place.
o = links.opener(nil)
check("now playing", links.panelAlert(o, nil, NOW - 3, nil), nil)
check("open: no toggle for it", links.cardToggle(o, a, NOW, nil), false)
check("open: card in place", links.panelAlert(o, a, NOW, nil), a)
-- A new alert after one dismissed still shows.
check("next alert shows", links.panelAlert(o, b, NOW + 2, nil), b)

test.done("meeting-alert")
