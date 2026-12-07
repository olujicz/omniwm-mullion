-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Meetings with a video call, as the Mullion helper reads them from macOS
-- Calendar (widgets/helper, the mullion.meetings value), and the Join button
-- the calendar panel and the meeting alert share.

local look = require("../look")
local links = require("./links")

local meetings = {}

-- A reading older than 10 minutes counts as gone (the helper stopped).
local STALE = 600
local SPRING = table.freeze({ response = 0.3, bounce = 0.3 })

-- The helper's meetings, [{start, finish, title, url}], or nil.
function meetings.list(ctx)
    local text = (ctx.data.vars or {})["mullion.meetings"]
    if type(text) ~= "string" then
        return nil
    end
    local ok, value = pcall(json.decode, text)
    if not ok or type(value) ~= "table" or type(value.meetings) ~= "table" then
        return nil
    end
    if type(value.at) == "number" and ctx.data.seconds - value.at > STALE then
        return nil
    end
    return value.meetings
end

-- The call link for one of OmniWM's calendar events (see links.luau).
meetings.link = links.link

-- The video service of a call link (see links.luau).
meetings.service = links.service

-- A capsule with a camera, like the Join buttons of macOS meeting apps,
-- that opens the call in the browser.
function meetings.joinButton(url: string)
    return ui.row{ h = 28, gap = 6, radius = 14, fill = "accent", help = url,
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
