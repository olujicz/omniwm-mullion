-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Video-call links: which service a link belongs to, and which helper
-- meeting's link goes with one of OmniWM's calendar events. Plain Luau with
-- no requires, so tests/links.test.luau can run it without OmniWM.

local links = {}

local function trim(text: string): string
    return (string.gsub(text, "^%s*(.-)%s*$", "%1"))
end

-- The video service of a call link: "Google Meet", "Zoom" or "Microsoft
-- Teams". Judged by the link's host, so a lookalike such as evilzoom.us or
-- zoom.us.example.com is not one; nil for anything else, http included.
-- The scheme is matched in any case, as the helper finds links. The host may
-- end the link (https://meet.google.com) or carry a port (zoom.us:443); a
-- "@" after it (zoom.us@evil.com, zoom.us:x@evil.com) makes it user info, so
-- the link is not one.
function links.service(url: string): string?
    local host, rest = string.match(url, "^[hH][tT][tT][pP][sS]://([^/?#:@]+)(.*)$")
    if not host then
        return nil
    end
    if not (rest == "" or string.find(rest, "^[/?#]") or string.find(rest, "^:%d+[/?#]")
        or string.find(rest, "^:%d+$")) then
        return nil
    end
    host = string.lower(host)
    if host == "meet.google.com" then
        return "Google Meet"
    elseif host == "zoom.us" or string.sub(host, -8) == ".zoom.us" then
        return "Zoom"
    elseif host == "teams.microsoft.com" or host == "teams.live.com" then
        return "Microsoft Teams"
    end
    return nil
end

-- The call link for one of OmniWM's calendar events: the helper meeting
-- with the same start and title. Without the title there is no telling which
-- event a link belongs to, so none is guessed.
function links.link(list, event): string?
    if not list then
        return nil
    end
    local title = trim(event.title or "")
    for _, meeting in list do
        if meeting.start == event.start and type(meeting.url) == "string"
            and links.service(meeting.url) ~= nil
            and trim(meeting.title or "") == title then
            return meeting.url
        end
    end
    return nil
end

return table.freeze(links)
