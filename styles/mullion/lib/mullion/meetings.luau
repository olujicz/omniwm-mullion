--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Meetings with a video call, as the Mullion helper reads them from macOS
-- Calendar (widgets/helper, the mullion.meetings value), and the Join button
-- the calendar panel and the meeting alert share.

local look = require("../look")
local links = require("./links")
local vars = require("./vars")

local meetings = {}

-- A reading older than 10 minutes counts as gone (the helper stopped).
local STALE = 600

-- The helper's meetings, [{start, finish, title, url}], or nil.
function meetings.list(ctx)
    local value = vars.read(ctx, "mullion.meetings", STALE)
    return if value and type(value.meetings) == "table" then value.meetings else nil
end

-- Why the helper could not read the call links, as a short hint, or nil.
-- It publishes { error = "no-access" | "query-failed", at } instead of a
-- list then, so the panel can tell that apart from a day without calls.
function meetings.problem(ctx): string?
    local value = vars.read(ctx, "mullion.meetings", STALE)
    local reason = if value then value.error else nil
    if reason == "no-access" then
        return "Call links need Full Disk Access for OmniWM"
    elseif type(reason) == "string" then
        return "Could not read call links from Calendar"
    end
    return nil
end

-- Join opens from JOIN_BEFORE seconds before a meeting until it ends, as
-- the calendar panel's Join button does (it reads meetings.JOIN_BEFORE).
local JOIN_BEFORE = 30 * 60
meetings.JOIN_BEFORE = JOIN_BEFORE

-- The meeting to join now: of those with a call link that run now or start
-- within JOIN_BEFORE, the one whose start is closest. nil when none.
function meetings.current(ctx)
    local list = meetings.list(ctx)
    if not list then
        return nil
    end
    local now = os.time()
    local best, distance = nil, math.huge
    for _, meeting in list do
        if type(meeting.url) == "string" and type(meeting.start) == "number" and type(meeting.finish) == "number"
            and meeting.start - JOIN_BEFORE <= now and now < links.ends(meeting) then
            local away = math.abs(meeting.start - now)
            if away < distance then
                best, distance = meeting, away
            end
        end
    end
    return best
end

-- The call link for one of OmniWM's calendar events (see links.luau).
meetings.link = links.link

-- The video service of a call link (see links.luau).
meetings.service = links.service

-- A capsule with a camera, like the Join buttons of macOS meeting apps,
-- that opens the call in the browser. Its tooltip names the service, not
-- the link: call links often carry the meeting's passcode.
-- The Join button; compact is a 24 pt round video button for agenda rows.
function meetings.joinButton(url: string, compact: boolean?)
    local service = links.service(url)
    if compact then
        return ui.stack{ w = 24, h = 24, radius = 12, fill = "accent", hover = "accent/0.86", pressFill = "accent/0.74",
            help = if service then string.format("Join on %s", service) else "Join",
            hoverAnimate = "smooth", pressScale = 0.94, pressAnimate = look.spring, animate = look.gentle,
            onClick = function()
                omniwm.open(url)
            end,
            look.glyph{ name = "video.fill", size = 10, color = "accentForeground" } }
    end
    return ui.row{ h = 28, gap = 6, radius = 14, fill = "accent", hover = "accent/0.86", pressFill = "accent/0.74",
        help = if service then string.format("Join on %s", service) else "Join",
        hoverAnimate = "smooth", pressScale = 0.94, pressAnimate = look.spring, animate = look.gentle,
        onClick = function()
            omniwm.open(url)
        end,
        ui.box{ w = 5, h = 1 },
        look.glyph{ name = "video.fill", size = 11, color = "accentForeground" },
        look.text{ text = "Join", size = 13, weight = "semibold", color = "accentForeground" },
        ui.box{ w = 5, h = 1 } }
end

return table.freeze(meetings)
