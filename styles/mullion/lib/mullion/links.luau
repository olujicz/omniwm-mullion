--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Video-call links: which service a link belongs to, which helper
-- meeting's link goes with one of OmniWM's calendar events, and when a
-- helper meeting is over. Plain Luau with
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
    if not host or not rest then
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

-- The one link a set of helper meetings shares: the link, or nil and
-- true when they hold more than one (nil and false when there are none).
local function sole(found: { any }): (string?, boolean)
    local url: string? = nil
    for _, meeting in found do
        if url == nil then
            url = meeting.url
        elseif meeting.url ~= url then
            return nil, true
        end
    end
    return url, false
end

-- The meetings of found that keep(meeting) holds for.
local function only(found: { any }, keep: (any) -> boolean): { any }
    local kept: { any } = {}
    for _, meeting in found do
        if keep(meeting) then
            table.insert(kept, meeting)
        end
    end
    return kept
end

-- The call link for one of OmniWM's calendar events: the helper meeting
-- with the same start and title. Without the title there is no telling which
-- event a link belongs to, so none is guessed. Two meetings may share both
-- (the same meeting in two calendars, say) with different links: then the
-- one in the event's calendar, or else the one with the event's identifier
-- (the helper's item; OmniWM's event id is "<identifier>@<start>"), is
-- taken, and when that still leaves more than one link, none is, so Join
-- never opens another event's call.
function links.link(list: { any }?, event: { start: number, title: string?, calendar: string?, id: string? }): string?
    if not list then
        return nil
    end
    local title = trim(event.title or "")
    local found = only(list, function(meeting): boolean
        return meeting.start == event.start and type(meeting.url) == "string"
            and links.service(meeting.url) ~= nil
            and trim(meeting.title or "") == title
    end)
    local url, ambiguous = sole(found)
    if not ambiguous then
        return url
    end
    local calendar = event.calendar
    if type(calendar) == "string" and calendar ~= "" then
        local same = only(found, function(meeting): boolean
            return meeting.calendar == calendar
        end)
        if #same > 0 then
            found = same
            url, ambiguous = sole(found)
            if not ambiguous then
                return url
            end
        end
    end
    local item = if type(event.id) == "string" then string.match(event.id, "^(.+)@[^@]*$") else nil
    if item then
        url, ambiguous = sole(only(found, function(meeting): boolean
            return meeting.item == item
        end))
        if not ambiguous then
            return url
        end
    end
    return nil
end

-- How long a helper meeting without an end counts as on, as the helper
-- counts it (ENDLESS in widgets/helper/provider.zsh and meetings.jq).
local ENDLESS = 15 * 60

-- When a helper meeting is over: its end, or ENDLESS after its start when
-- it has no end after its start, so Join stays once an open meeting starts.
function links.ends(meeting: { start: number, finish: number }): number
    return if meeting.finish > meeting.start then meeting.finish else meeting.start + ENDLESS
end

return table.freeze(links)
