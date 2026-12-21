-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for styles/mullion/lib/mullion/links.luau. Run: luau tests/links.test.luau
local test = require("./check")
local links = require("../styles/mullion/lib/mullion/links")

local check = test.check

-- service: by host, whole
check("meet", links.service("https://meet.google.com/abc-defg-hij"), "Google Meet")
check("zoom", links.service("https://zoom.us/j/1"), "Zoom")
check("zoom subdomain", links.service("https://acme.zoom.us/j/1?pwd=x"), "Zoom")
check("zoom upper", links.service("https://ACME.ZOOM.US/j/1"), "Zoom")
check("teams", links.service("https://teams.microsoft.com/l/meetup-join/x"), "Microsoft Teams")
check("teams live", links.service("https://teams.live.com/meet/1"), "Microsoft Teams")
check("teams cloud", links.service("https://teams.cloud.microsoft/meet/1"), "Microsoft Teams")
check("webex", links.service("https://acme.webex.com/meet/someone"), "Webex")
check("webex lookalike", links.service("https://evilwebex.com/meet/1"), nil)
check("teams cloud lookalike", links.service("https://teams.cloud.microsoft.evil.com/meet/1"), nil)
check("lookalike prefix", links.service("https://evilzoom.us/j/1"), nil)
check("lookalike suffix", links.service("https://zoom.us.evil.com/j/1"), nil)
check("userinfo", links.service("https://zoom.us@evil.com/j/1"), nil)
check("backslash host", links.service("https://evil.com\\.zoom.us/j/1"), nil)
check("escaped backslash host", links.service("https://evil.com%5C.zoom.us/j/1"), nil)
check("space host", links.service("https://evil.com .zoom.us/j/1"), nil)
check("upper scheme", links.service("HTTPS://zoom.us/j/1"), "Zoom")
check("http", links.service("http://zoom.us/j/1"), nil)
check("no path", links.service("https://meet.google.com"), "Google Meet")
check("no path zoom", links.service("https://zoom.us"), "Zoom")
check("port", links.service("https://zoom.us:443/j/1"), "Zoom")
check("port only", links.service("https://zoom.us:443"), "Zoom")
check("port query", links.service("https://zoom.us:443?x=1"), "Zoom")
check("query", links.service("https://meet.google.com?authuser=0"), "Google Meet")
check("port userinfo", links.service("https://zoom.us:x@evil.com/j/1"), nil)
check("port digits userinfo", links.service("https://zoom.us:443@evil.com/j/1"), nil)
check("bad port", links.service("https://zoom.us:x/j/1"), nil)

-- link: same start and title only
local list = {
    { start = 100, title = "Standup", url = "https://zoom.us/j/1" },
    { start = 200, title = "Review ", url = "https://meet.google.com/abc-defg-hij" },
    { start = 300, title = "Phish", url = "https://evilzoom.us/j/1" },
}
check("match", links.link(list, { start = 100, title = "Standup" }), "https://zoom.us/j/1")
check("trimmed title", links.link(list, { start = 200, title = " Review" }), "https://meet.google.com/abc-defg-hij")
check("other event same start", links.link(list, { start = 100, title = "Lunch" }), nil)
check("other start", links.link(list, { start = 101, title = "Standup" }), nil)
check("bad host", links.link(list, { start = 300, title = "Phish" }), nil)
check("no list", links.link(nil, { start = 100, title = "Standup" }), nil)

-- link: two meetings sharing a start and title (the same meeting in two
-- calendars, say) with different links: told apart by the event's
-- identifier, else by calendar; never a guess.
local pair = {
    { start = 100, title = "Sync", calendar = "Work", item = "A", url = "https://zoom.us/j/1" },
    { start = 100, title = "Sync", calendar = "Home", item = "B", url = "https://zoom.us/j/2" },
}
check("pair by calendar", links.link(pair, { start = 100, title = "Sync", calendar = "Home" }), "https://zoom.us/j/2")
-- An identifier the helper did not read is no other event's, whatever
-- the calendar.
check(
    "pair, unknown id in a known calendar",
    links.link(pair, { start = 100, title = "Sync", calendar = "Home", id = "X@100" }),
    nil
)
check(
    "pair by id",
    links.link(pair, { start = 100, title = "Sync", calendar = "Other", id = "A@100" }),
    "https://zoom.us/j/1"
)
check(
    "pair, id with @",
    links.link({
        { start = 100, title = "Sync", item = "a@b", url = "https://zoom.us/j/1" },
        { start = 100, title = "Sync", item = "c@d", url = "https://zoom.us/j/2" },
    }, { start = 100, title = "Sync", id = "c@d@100" }),
    "https://zoom.us/j/2"
)
-- The helper cuts titles at 200 characters: the identifier still finds it.
check(
    "long title by id",
    links.link(
        { { start = 100, title = string.rep("a", 200), item = "L", url = "https://zoom.us/j/9" } },
        { start = 100, title = string.rep("a", 201), id = "L@100" }
    ),
    "https://zoom.us/j/9"
)
check("pair, unknown event", links.link(pair, { start = 100, title = "Sync", calendar = "Other", id = "C@100" }), nil)
check("pair, no calendar or id", links.link(pair, { start = 100, title = "Sync" }), nil)
local same = {
    { start = 100, title = "Sync", calendar = "Work", item = "A", url = "https://zoom.us/j/1" },
    { start = 100, title = "Sync", calendar = "Work", item = "B", url = "https://zoom.us/j/2" },
}
check(
    "same calendar, by id",
    links.link(same, { start = 100, title = "Sync", calendar = "Work", id = "B@100" }),
    "https://zoom.us/j/2"
)
check("same calendar, no id", links.link(same, { start = 100, title = "Sync", calendar = "Work" }), nil)
check(
    "same calendar, wrong id",
    links.link(same, { start = 100, title = "Sync", calendar = "Work", id = "C@100" }),
    nil
)
-- Two events at once with the same title, one in person (the helper leaves
-- it out: no link) and one on Zoom: the in-person event gets no Join.
local review = {
    { start = 100, title = "Review", calendar = "Work", item = "Z", url = "https://zoom.us/j/9" },
}
check(
    "unlinked event, same title and start",
    links.link(review, { start = 100, title = "Review", calendar = "Work", id = "P@100" }),
    nil
)
check(
    "linked event, same title and start",
    links.link(review, { start = 100, title = "Review", calendar = "Work", id = "Z@100" }),
    "https://zoom.us/j/9"
)
-- Without identifiers from the helper (an older Calendar database), the
-- title and start still match.
check("no items, by title", links.link(list, { start = 100, title = "Standup", id = "Q@100" }), "https://zoom.us/j/1")
-- One link for both: no doubt which call it is.
check(
    "pair, one link",
    links.link({
        { start = 100, title = "Sync", calendar = "Work", url = "https://zoom.us/j/1" },
        { start = 100, title = "Sync", calendar = "Home", url = "https://zoom.us/j/1" },
    }, { start = 100, title = "Sync" }),
    "https://zoom.us/j/1"
)

-- ends: a helper meeting's end, or 15 minutes after its start without one.
check("ends: at its end", links.ends({ start = 1000, finish = 4600 }), 4600)
check("ends: no end", links.ends({ start = 1000, finish = 1000 }), 1900)
check("ends: end before start", links.ends({ start = 1000, finish = 500 }), 1900)

test.done("links")
