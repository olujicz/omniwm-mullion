-- Tests for styles/mullion/lib/mullion/links.luau. Run: luau tests/links.test.luau
local links = require("../styles/mullion/lib/mullion/links")

local failures = 0
local function check(name: string, got, want)
    if got ~= want then
        failures += 1
        print(string.format("FAIL %s: got %s, want %s", name, tostring(got), tostring(want)))
    end
end

-- service: by host, whole
check("meet", links.service("https://meet.google.com/abc-defg-hij"), "Google Meet")
check("zoom", links.service("https://zoom.us/j/1"), "Zoom")
check("zoom subdomain", links.service("https://acme.zoom.us/j/1?pwd=x"), "Zoom")
check("zoom upper", links.service("https://ACME.ZOOM.US/j/1"), "Zoom")
check("teams", links.service("https://teams.microsoft.com/l/meetup-join/x"), "Microsoft Teams")
check("teams live", links.service("https://teams.live.com/meet/1"), "Microsoft Teams")
check("lookalike prefix", links.service("https://evilzoom.us/j/1"), nil)
check("lookalike suffix", links.service("https://zoom.us.evil.com/j/1"), nil)
check("userinfo", links.service("https://zoom.us@evil.com/j/1"), nil)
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

if failures > 0 then
    error(string.format("%d link test(s) failed", failures))
end
print("links: ok")
