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
local SPRING = table.freeze({ response = 0.3, bounce = 0.3 })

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
        return omniwm.l10n("Call links need Full Disk Access for OmniWM")
    elseif type(reason) == "string" then
        return omniwm.l10n("Could not read call links from Calendar")
    end
    return nil
end

-- The call link for one of OmniWM's calendar events (see links.luau).
meetings.link = links.link

-- The video service of a call link (see links.luau).
meetings.service = links.service

-- A capsule with a camera, like the Join buttons of macOS meeting apps,
-- that opens the call in the browser. Its tooltip names the service, not
-- the link: call links often carry the meeting's passcode.
function meetings.joinButton(url: string)
    local service = links.service(url)
    return ui.row{ h = 28, gap = 6, radius = 14, fill = "accent",
        help = if service then omniwm.l10n("Join on %@", service) else omniwm.l10n("Join"),
        hoverScale = 1.04, hoverAnimate = SPRING, pressScale = 0.94, pressAnimate = SPRING,
        onClick = function()
            omniwm.open(url)
        end,
        ui.box{ w = 6, h = 1 },
        ui.symbol{ name = "video.fill", size = 11, color = "accentForeground" },
        look.text{ text = omniwm.l10n("Join"), size = 13, weight = "semibold", color = "accentForeground" },
        ui.box{ w = 7, h = 1 } }
end

return table.freeze(meetings)
