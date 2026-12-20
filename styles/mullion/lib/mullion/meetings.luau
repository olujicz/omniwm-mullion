--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Meetings with a video call, as the Mullion helper reads them from macOS
-- Calendar (widgets/helper, the mullion.meetings value), the Join button
-- the calendar panel and its agenda rows share, and the meeting card.

local look = require("../look")
local glass = require("./glass")
local agenda = require("./agenda")
local hold = require("./media-hold")
local links = require("./links")
local render = require("./workspace-render")
local service = require("./service")
local util = require("./util")
local vars = require("./vars")

local meetings = {}

-- Why the helper could not read the call links, as a short hint, or nil.
-- It publishes { error = "no-access" | "query-failed", at } instead of a
-- list then, so the panel can tell that apart from a day without calls.
function meetings.problem(ctx): string?
    local value = vars.read(ctx, "mullion.meetings", links.STALE)
    local reason = if value then value.error else nil
    if reason == "no-access" then
        return "Call links need Full Disk Access for OmniWM"
    elseif type(reason) == "string" then
        return "Could not read call links from Calendar"
    end
    return nil
end

-- Opens the call `url`, then pauses what plays in Now Playing (music, or a
-- video in the browser): the call needs the sound. The call comes first, so
-- nothing that goes wrong with the music can keep it shut. "media pause" only
-- while something plays, as without a player that answers it OmniWM sends
-- the play/pause key, which would start it. Music playing in another app
-- behind it (hold.behind) is paused too, read here rather than from the
-- Live Activity's state, which the calendar panel's Join cannot see; only
-- from a click, though, not from "shell trigger live join" (hold.pausePlayers).
function meetings.joinCall(ctx: Context, url: string)
    omniwm.open(url)
    if ctx.select("media", "playing") == true then
        omniwm.run("media pause")
    end
    hold.pausePlayers(
        ctx.state,
        hold.behind(ctx.state, vars.read(ctx, "mullion.players", hold.PLAYERS_STALE), ctx.select("media", "bundle"))
    )
end

-- A click handler that joins the call `url` (meetings.joinCall).
local function joiner(url: string): (Context, any) -> ()
    return function(ctx: Context)
        meetings.joinCall(ctx, url)
    end
end

-- A capsule with a camera, like the Join buttons of macOS meeting apps,
-- that opens the call in the browser. Its tooltip names the service, not
-- the link: call links often carry the meeting's passcode.
-- The Join button; compact is a 24 pt round video button for agenda rows.
function meetings.joinButton(url: string, compact: boolean?)
    local serviceName = links.service(url)
    if compact then
        return ui.stack(glass.raised(glass.circle(24, {
            fill = "accent",
            help = if serviceName then string.format("Join on %s", serviceName) else "Join",
            hoverAnimate = "smooth",
            pressScale = glass.PRESS,
            pressAnimate = look.spring,
            animate = look.gentle,
            onClick = joiner(url),
            look.glyph { name = "video.fill", size = 10, color = "accentForeground" },
        })))
    end
    return ui.row(glass.raised {
        h = 28,
        gap = 6,
        radius = 14,
        fill = "accent",
        help = if serviceName then string.format("Join on %s", serviceName) else "Join",
        hoverAnimate = "smooth",
        pressScale = glass.PRESS,
        pressAnimate = look.spring,
        animate = look.gentle,
        onClick = joiner(url),
        ui.box { w = 10, h = 1 },
        look.glyph { name = "video.fill", size = 11, color = "accentForeground" },
        look.rowTitle { text = "Join", color = "accentForeground" },
        ui.box { w = 10, h = 1 },
    })
end

-- The meeting card: a minute before a meeting with a call, the Live
-- Activity capsule (widgets/live) opens it beside its meeting tile, like a
-- macOS Calendar notification with Join and Dismiss. When it shows and
-- what it says: "The meeting alert" in links.luau. Like any popover, a
-- click elsewhere closes it; the meeting tile keeps the countdown, and a
-- click on it opens the card again (meetings.cardOf). Dismiss ignores the
-- meeting: no tile and no alert for it any more (meetings.ignore).
--
-- Sizes from the macOS 27 UI Kit's notification: 344 pt wide, 20 pt
-- corners, a 32 pt app icon 14 pt in, the text 58 pt in, the title SF Pro
-- Bold 13 and the body Regular 13. Its buttons are the kit's over-glass
-- push buttons (24 pt, a 12 % fill), the default one in solid accent.
local WIDTH = 344 - 2 * 14 -- the notification's width inside look.panel's padding
local ICON = 32
local GAP = 12
local TEXT = WIDTH - ICON - GAP
local BUTTON_H = 24
local BUTTON_GAP = 8
local BUTTON_W = (WIDTH - BUTTON_GAP) / 2
local BUTTON_W3 = (WIDTH - 2 * BUTTON_GAP) / 3 -- with three in the row

-- The store key that remembers the last alert answered (its `at`), so the
-- panel goes back to Now Playing once Join or Dismiss was clicked.
meetings.ALERT_ANSWERED = "meetingAnswered"

-- The store key of the meetings Dismiss was clicked for, [{title, start,
-- finish, url}], kept until they end, so a reload does not bring them back.
meetings.IGNORED = "meetingsIgnored"

type Meeting = { read title: string, read start: number, read url: string? }

-- Whether two readings (a calendar event, the helper's alert) are the same
-- meeting: one start, and one call link or, when either has none, one title.
local function sameMeeting(a: Meeting, b: Meeting): boolean
    if a.start ~= b.start then
        return false
    end
    return if a.url ~= nil and b.url ~= nil then a.url == b.url else a.title == b.title
end

-- Whether Dismiss was clicked for `m`. A meeting moved to another time
-- counts as new.
function meetings.ignored(m: Meeting): boolean
    for _, one in omniwm.store.get(meetings.IGNORED) or {} do
        if sameMeeting(one, m) then
            return true
        end
    end
    return false
end

-- The meeting to join now: the one the card and the live tile show, else
-- one still on (see links.luau, and "The current meeting" in agenda.luau),
-- never an ignored one.
function meetings.current(ctx: Context): any
    return links.current(ctx, nil, meetings.ignored)
end

-- Ignores `m` until it ends: the Live Activity shows no tile and no card for
-- it. The calendar panel still lists it, with Join.
function meetings.ignore(m: { read title: string, read start: number, read finish: number, read url: string? })
    local now = os.time()
    local list = { { title = m.title, start = m.start, finish = links.ends(m :: any), url = m.url } }
    for _, one in omniwm.store.get(meetings.IGNORED) or {} do
        if one.finish > now and not sameMeeting(one, m) then
            list[#list + 1] = one
        end
    end
    service.save(meetings.IGNORED, list)
end

-- "15:00–15:45" in the user's 12- or 24-hour clock ("jmm" follows it).
function meetings.timeRange(ctx: Context, m: { start: number, finish: number }): string?
    local from = ctx.format.date(m.start, "jmm")
    local to = ctx.format.date(m.finish, "jmm")
    if from and to then
        return from .. "–" .. to
    end
    return from
end

local function cardButton(
    key: string,
    label: string,
    symbol: string?,
    primary: boolean,
    width: number,
    onClick: any,
    help: string?
)
    local color = if primary then "accentForeground" else "foreground"
    local props = {
        key = key,
        w = width,
        h = BUTTON_H,
        gap = 6,
        radius = BUTTON_H / 2,
        help = help,
        fill = if primary then "accent" else glass.FILL.strong,
        onClick = onClick,
        ui.box { key = "lead", grow = 1, h = 1 },
    }
    if symbol then
        props[#props + 1] = look.glyph { name = symbol, size = 11, color = color }
    end
    props[#props + 1] = look.rowTitle { text = label, color = color, lines = 1, maxWidth = width - 24 }
    -- Spacers on both sides centre the label, as in a push button.
    props[#props + 1] = ui.box { key = "trail", grow = 1, h = 1 }
    return ui.row(look.pressable(glass.raised(props), glass.PRESS_BUTTON))
end

-- What the Live Activity's meeting tile shows: the meeting the tile counts
-- down to, which `join` and the tile's card act on.
export type Shown = {
    title: string,
    start: number,
    finish: number,
    url: string?,
    eventId: string?, -- OmniWM's calendar event, for "calendar open"
    alertAt: number?, -- the fresh alert (freshAlert) of this meeting
}

-- The meeting the Live Activity's tile shows, or nil for no tile:
-- 1. with Live's meetingMinutes above 0 and full calendar access, the first
--    calendar event the agenda's rule accepts (agenda.isNext, see "The
--    current meeting" in agenda.luau), looking meetingMinutes ahead;
-- 2. else, with Live's meetingCard on, the fresh helper alert (freshAlert),
--    so the card has a tile.
-- Either way, not a meeting Dismiss was clicked for (meetings.ignored).
function meetings.shown(ctx: Context): Shown?
    local minutes = util.setting(ctx, "meetingMinutes", 15)
    local cardOn = util.setting(ctx, "meetingCard", true)
    local fresh = if cardOn then meetings.freshAlert(ctx) else nil
    local data = vars.demo.calendar(ctx, ctx.data.calendar)
    if minutes > 0 and data and data.access == "full" then
        local now = os.time()
        local list = links.list(ctx)
        local first, firstUrl = nil, nil
        for _, event in data.events do
            local url = nil
            local candidate = agenda.isNext(event, now, minutes * 60, links.JOIN_BEFORE)
            if candidate then
                url = links.link(list, event :: any)
                candidate = not meetings.ignored({ title = event.title, start = event.start, url = url })
            end
            if candidate then
                if fresh and sameMeeting(fresh :: any, { title = event.title, start = event.start, url = url }) then
                    -- Events tied at one start: the one the alert is about.
                    return {
                        title = event.title,
                        start = event.start,
                        finish = event["end"],
                        url = url,
                        eventId = event.id,
                        alertAt = fresh.at,
                    }
                end
                if first == nil then
                    first, firstUrl = event, url
                elseif not fresh or event.start > fresh.start then
                    -- Past the alert's start too: its event is not here.
                    break
                end
            end
        end
        if first then
            return {
                title = first.title,
                start = first.start,
                finish = first["end"],
                url = firstUrl,
                eventId = first.id,
                alertAt = nil,
            }
        end
    end
    if fresh then
        return {
            title = fresh.title,
            start = fresh.start,
            finish = fresh.finish,
            url = fresh.url,
            alertAt = fresh.at,
        }
    end
    return nil
end

-- What the meeting card shows: a links.Alert (`at` set: the card answers
-- that alert), or a meeting opened by hand from the tile (meetings.cardOf).
export type Card = {
    title: string,
    start: number,
    finish: number,
    url: string?,
    service: string?,
    at: number?,
    eventId: string?,
    also: string?, -- the titles of the meetings due with the alert's
}

-- The card of the meeting the tile shows. Its `at` is the meeting's fresh
-- alert, so answering the card by hand answers that alert too.
function meetings.cardOf(shown: Shown): Card
    return {
        title = shown.title,
        start = shown.start,
        finish = shown.finish,
        url = shown.url,
        service = if shown.url then links.service(shown.url) else nil,
        at = shown.alertAt,
        eventId = shown.eventId,
    }
end

-- The store key that remembers the last alert opened (its `at`), so a
-- reload does not open it again.
meetings.ALERT_OPENED = "meetingOpened"

-- The Opener (links.opener), one for all the live widget's bars.
local opener: links.Opener? = nil
local function cardOpener(): links.Opener
    if not opener then
        opener = links.opener(omniwm.store.get(meetings.ALERT_OPENED))
    end
    return opener :: links.Opener
end

-- The published alert, or nil when there is none or all its meetings are
-- ignored.
local function liveAlert(ctx: Context): links.Alert?
    return links.alert(ctx, meetings.ignored :: any)
end

-- Opens the card for the published alert when it is due and not open yet
-- (links.cardToggle), with `toggle`, the command that toggles the panel, on
-- the display with keyboard focus (links.cardTurn).
-- From the widget's trigger: omniwm.run needs a handler.
function meetings.openCard(ctx: Context, toggle: string)
    local o = cardOpener()
    local alert, now = liveAlert(ctx), os.time()
    if not links.cardTurn(o, alert, now, render.barDisplayFocused(ctx)) then
        return
    end
    local opened = o.at
    if links.cardToggle(o, alert, now, omniwm.store.get(meetings.ALERT_ANSWERED)) then
        omniwm.run(toggle)
    end
    if o.at ~= opened then
        service.save(meetings.ALERT_OPENED, o.at)
    end
end

-- The alert the panel shows the card of, or nil for Now Playing
-- (links.panelAlert). Call it from the popout, on every draw: the draws
-- tell whether the panel is open.
function meetings.panelAlert(ctx: Context): links.Alert?
    return links.panelAlert(cardOpener(), liveAlert(ctx), os.time(), omniwm.store.get(meetings.ALERT_ANSWERED))
end

-- The published alert while its card is due (links.alertFresh), or nil:
-- the live widget draws a meeting tile for it, so the card's panel has a
-- tile to open from when nothing else shows.
function meetings.freshAlert(ctx: Context): links.Alert?
    local a = liveAlert(ctx)
    if a and links.alertFresh(a, os.time(), omniwm.store.get(meetings.ALERT_ANSWERED)) then
        return a
    end
    return nil
end

-- The card for `a`. `close` is the command that closes the panel it sits
-- in ("shell toggle live"). Dismiss ignores the meeting (meetings.ignore);
-- Join opens the call and pauses what plays (meetings.joinCall). For an
-- alert (`a.at` set) both answer it; both then run `close`. A card opened by
-- hand also has Open in Calendar for a calendar event.
function meetings.alertCard(ctx: Context, a: Card, close: string)
    local now = os.time()
    local detail = meetings.timeRange(ctx, a) or ""
    if a.service then
        detail = if detail ~= "" then detail .. " · " .. a.service else a.service
    end
    local at = a.at
    local function answer(open: string?)
        return function(clicked: Context)
            if at ~= nil then
                service.save(meetings.ALERT_ANSWERED, at)
            end
            if open then
                meetings.joinCall(clicked, open)
            end
            omniwm.run(close)
        end
    end

    -- alertLead reads only `start`; a Card's optional `at` keeps it from
    -- passing as an Alert (Luau's tables are invariant).
    local lead = links.alertLead(a :: any, now)
    local text = {
        key = "text",
        w = TEXT,
        gap = 1,
        center = false,
        look.text { key = "title", text = a.title, size = 13, weight = "bold", lines = 2, maxWidth = TEXT },
        look.text { key = "lead", text = lead, size = 13, maxWidth = TEXT },
    }
    if detail ~= "" then
        text[#text + 1] = look.text {
            key = "detail",
            text = detail,
            size = 13,
            color = "secondaryForeground",
            lines = 1,
            maxWidth = TEXT,
        }
    end
    if a.also then
        text[#text + 1] = look.text {
            key = "also",
            text = "Also starting: " .. a.also,
            size = 13,
            color = "secondaryForeground",
            lines = 1,
            maxWidth = TEXT,
        }
    end

    local buttons: { [any]: any } = { key = "buttons", w = WIDTH, gap = BUTTON_GAP }
    local eventId = a.eventId
    local three = eventId ~= nil and a.url ~= nil
    local width = if three then BUTTON_W3 else BUTTON_W
    local dismiss = answer()
    buttons[1] = cardButton("dismiss", "Hide", nil, false, width, function(clicked: Context)
        meetings.ignore(a)
        local other = if at ~= nil then liveAlert(clicked) else nil
        if other and other.at == at then
            return -- due with it: the open panel goes on to its card
        end
        dismiss(clicked)
    end, "Hide this meeting: its tile and alert, until it ends")
    if eventId then
        -- The full label does not fit a third of the row.
        buttons[2] = cardButton(
            "open-event",
            if three then "Calendar" else "Open in Calendar",
            nil,
            false,
            width,
            function()
                omniwm.run("calendar open " .. eventId)
                omniwm.run(close)
            end,
            "Open in Calendar"
        )
    end
    if a.url then
        buttons[#buttons + 1] = cardButton(
            "join",
            "Join",
            "video.fill",
            true,
            width,
            answer(a.url),
            if a.service then string.format("Join on %s", a.service) else "Join"
        )
    end
    if #buttons == 1 then
        -- One button sits on the right, where the default button would be.
        table.insert(buttons, 1, ui.box { key = "space", grow = 1, h = 1 })
    end

    return look.panel(ctx, {
        w = WIDTH + 28,
        gap = 12,
        ui.row {
            key = "body",
            w = WIDTH,
            gap = GAP,
            center = false,
            ui.icon { app = "com.apple.iCal", w = ICON, h = ICON, placeholder = "calendar" },
            ui.column(text),
        },
        ui.row(buttons),
    })
end

return table.freeze(meetings)
