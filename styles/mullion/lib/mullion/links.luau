--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Video-call links: which service a link belongs to, which helper
-- meeting's link goes with one of OmniWM's calendar events, when a helper
-- meeting is over, which one to join now, and the meeting alert
-- (meetings.luau hands these on). Plain Luau that requires only vars.luau and agenda.luau (plain
-- too), so tests/links.test.luau and tests/meetings.test.luau can run it
-- without OmniWM.

local agenda = require("./agenda")
local vars = require("./vars")

local links = {}

local function trim(text: string): string
    return (string.gsub(text, "^%s*(.-)%s*$", "%1"))
end

-- The video service of a call link: "Google Meet", "Zoom", "Microsoft
-- Teams" or "Webex". Judged by the link's host, so a lookalike such as evilzoom.us or
-- zoom.us.example.com is not one; nil for anything else, http included.
-- The scheme is matched in any case, as the helper finds links. The host may
-- end the link (https://meet.google.com) or carry a port (zoom.us:443); a
-- "@" after it (zoom.us@evil.com, zoom.us:x@evil.com) makes it user info, so
-- the link is not one. Only letters, digits, dots and hyphens make a host, so
-- evil.com\.zoom.us or evil.com%5C.zoom.us is not Zoom's, however a browser
-- would read it.
function links.service(url: string): string?
    local host, rest = string.match(url, "^[hH][tT][tT][pP][sS]://([%w%.%-]+)(.*)$")
    if not host or not rest then
        return nil
    end
    if
        not (
            rest == ""
            or string.find(rest, "^[/?#]")
            or string.find(rest, "^:%d+[/?#]")
            or string.find(rest, "^:%d+$")
        )
    then
        return nil
    end
    host = string.lower(host)
    if host == "meet.google.com" then
        return "Google Meet"
    elseif host == "zoom.us" or string.sub(host, -8) == ".zoom.us" then
        return "Zoom"
    elseif host == "teams.microsoft.com" or host == "teams.live.com" or host == "teams.cloud.microsoft" then
        return "Microsoft Teams"
    elseif host == "webex.com" or string.sub(host, -10) == ".webex.com" then
        return "Webex"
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
-- event a link belongs to, so none is guessed. When the event has an id
-- (OmniWM's is "<identifier>@<start>") and the helper read identifiers (its
-- item), only the meeting with the event's identifier counts: an event
-- without a call (an in-person meeting, which the helper leaves out) never
-- gets the link of another at the same time with the same title. Two
-- meetings may still share start and title (without identifiers, the same
-- meeting in two calendars, say) with different links: then the one in the
-- event's calendar is taken, and when that still leaves more than one link,
-- none is, so Join never opens another event's call. The identifier is
-- tried before the title: the helper cuts titles at 200 characters, so a
-- longer one would never match.
function links.link(list: { any }?, event: { start: number, title: string?, calendar: string?, id: string? }): string?
    if not list then
        return nil
    end
    local calls = only(list, function(meeting): boolean
        return meeting.start == event.start and type(meeting.url) == "string" and links.service(meeting.url) ~= nil
    end)
    local item = if type(event.id) == "string" then string.match(event.id, "^(.+)@[^@]*$") else nil
    local found = if item
        then only(calls, function(meeting): boolean
            return meeting.item == item
        end)
        else {}
    if #found == 0 then
        local title = trim(event.title or "")
        found = only(calls, function(meeting): boolean
            return trim(meeting.title or "") == title
        end)
        -- An identified event never takes the link of a same-titled one
        -- whose identifier is another's.
        if item then
            local identified = only(found, function(meeting): boolean
                return type(meeting.item) == "string" and meeting.item ~= ""
            end)
            if #identified > 0 then
                found = {}
            end
        end
    end
    local url, ambiguous = sole(found)
    if not ambiguous then
        return url
    end
    local calendar = event.calendar
    if type(calendar) == "string" and calendar ~= "" then
        url, ambiguous = sole(only(found, function(meeting): boolean
            return meeting.calendar == calendar
        end))
        if not ambiguous then
            return url
        end
    end
    return nil
end

-- How long a helper meeting without an end counts as on, as the helper
-- counts it (ENDLESS in widgets/mullion-helper/meetings.zsh and meetings.jq).
local ENDLESS = 15 * 60

-- When a helper meeting is over: its end, or ENDLESS after its start when
-- it has no end after its start, so Join stays once an open meeting starts.
function links.ends(meeting: { start: number, finish: number }): number
    return if meeting.finish > meeting.start then meeting.finish else meeting.start + ENDLESS
end

-- A reading older than 10 minutes counts as gone (the helper stopped; it
-- sends an unchanged reading again every 5 minutes).
links.STALE = 600

-- The helper's meetings (the mullion.meetings value), [{start, finish,
-- title, url, ...}], or nil when there is none or it is stale.
function links.list(ctx): { any }?
    local value = vars.read(ctx, "mullion.meetings", links.STALE)
    return if value and type(value.meetings) == "table" then value.meetings else nil
end

-- Join opens from JOIN_BEFORE seconds before a meeting until it ends, as
-- the calendar panel's Join button does.
local JOIN_BEFORE = 30 * 60
links.JOIN_BEFORE = JOIN_BEFORE

-- The meeting to join now (now: Unix seconds, os.time() when not given), by
-- the rule under "The current meeting" in agenda.luau: of the helper's
-- meetings whose call link is of a known service (links.service, as
-- links.link takes only such links) and that are in their join window
-- (JOIN_BEFORE before the start until the end), the earliest that
-- agenda.isNext shows, so the shortcut joins the meeting the card and the
-- live tile show; failing that, the latest-starting one still on. nil when
-- none. `skip` says which meetings to leave out (meetings.current).
function links.current(ctx, now: number?, skip: ((any) -> boolean)?): any
    local list = links.list(ctx)
    if not list then
        return nil
    end
    local at = now or os.time()
    local shown, running = nil, nil
    for _, meeting in list do
        if
            type(meeting.url) == "string"
            and type(meeting.start) == "number"
            and type(meeting.finish) == "number"
            and links.service(meeting.url) ~= nil
            and not (skip and skip(meeting))
            and meeting.start - JOIN_BEFORE <= at
            and at < links.ends(meeting)
        then
            if
                agenda.isNext({ start = meeting.start, ["end"] = links.ends(meeting) }, at, JOIN_BEFORE, JOIN_BEFORE)
            then
                if shown == nil or meeting.start < shown.start then
                    shown = meeting
                end
            elseif running == nil or meeting.start > running.start then
                running = meeting
            end
        end
    end
    return shown or running
end

-- The meeting alert: when the meeting card (meetings.alertCard) shows and
-- what it says. A minute before a meeting with a call, the helper
-- (widgets/mullion-helper, meeting_card in meetings.zsh) publishes the meeting as
-- the shell value mullion.alert, { at, title, start, finish, url, others }
-- (others: the meetings due with it, [{ title, start, finish, url }]), then
-- runs "shell trigger mullion-live alert": the Live Activity capsule's panel opens
-- beside it (see "Opening the card" below), and shows the card instead of
-- Now Playing while the alert is fresh. Tested by
-- tests/meeting-alert.test.luau. (Here and not in a file of its
-- own: every widget loads every lib file, up to OmniWM's 64.)

export type Alert = {
    at: number, -- when the helper first published it: which alert this is
    title: string,
    start: number,
    finish: number, -- when it is over: its end, or 15 minutes in without one (links.ends)
    url: string?, -- a call link of a known service (links.service), else nil
    service: string?, -- as links.service names it
    also: string?, -- the titles of the meetings due with it
}

-- One meeting of the alert published `at`, or nil when it is not one. A
-- link of an unknown service is dropped, as everywhere else: Join opens only
-- the calls the calendar panel would.
local function alertOf(value: any, at: number): Alert?
    if type(value) ~= "table" or type(value.start) ~= "number" or type(value.finish) ~= "number" then
        return nil
    end
    local title = if type(value.title) == "string" and value.title ~= "" then value.title else "Meeting"
    local url = if type(value.url) == "string" then value.url else nil
    local service = if url then links.service(url) else nil
    return {
        at = at,
        title = title,
        start = value.start,
        finish = links.ends({ start = value.start, finish = value.finish }),
        url = if service then url else nil,
        service = service,
        also = nil,
    }
end

-- The alert the helper published, or nil when there is none. Of meetings due
-- together it is the first that `skip` (the ignored ones) does not leave out.
function links.alert(ctx, skip: ((Alert) -> boolean)?): Alert?
    local value = vars.read(ctx, "mullion.alert")
    if not value or type(value.at) ~= "number" then
        return nil
    end
    local due = { value }
    if type(value.others) == "table" then
        table.move(value.others, 1, #value.others, 2, due)
    end
    local first: Alert? = nil
    local also = {}
    for _, one in due do
        local alert = alertOf(one, value.at)
        if alert and not (skip and skip(alert)) then
            if first then
                also[#also + 1] = alert.title
            else
                first = alert
            end
        end
    end
    if first and #also > 0 then
        first.also = table.concat(also, ", ")
    end
    return first
end

-- How long after the helper published it the card is still what the Live
-- Activity panel shows, unless answered or closed (panelAlert): long enough
-- for the helper's passes to open it, while an open card left alone stays.
links.ALERT_FRESH = 180

-- Whether the Live Activity panel shows the card at `now` (Unix seconds):
-- an alert published under ALERT_FRESH seconds ago, for a meeting not yet over,
-- that Join or Hide has not answered (`answered`: the `at` of the last
-- alert answered).
function links.alertFresh(a: Alert, now: number, answered: any): boolean
    return answered ~= a.at and now - a.at < links.ALERT_FRESH and now >= a.at - 5 and now < a.finish
end

-- The line under the title at `now`, as macOS Calendar words its alerts.
-- Minutes are rounded, so a card shown 61 seconds early says "in 1 min".
-- (The card is gone by the meeting's end: see alertFresh.)
function links.alertLead(a: Alert, now: number): string
    local minutes = math.floor((a.start - now) / 60 + 0.5)
    if minutes >= 1 then
        return string.format("Starts in %d min", minutes)
    elseif minutes <= -1 then
        return string.format("Started %d min ago", -minutes)
    end
    return "Starting now"
end

-- Opening the card. OmniWM can only toggle a panel, which closes it when it
-- is open already (Now Playing, or the card of a meeting just before), and
-- does not say whether it is. The Live Activity panel reads the clock, so it
-- redraws at every timed pass (5 s apart) while it is open: an Opener
-- remembers when it last drew (panelDrawn) and decides from that.
export type Opener = {
    at: any, -- the alert opened last, so each is opened once
    panelAt: number, -- when the panel last drew
    draws: number, -- how many times it drew
    since: number, -- when `at` was opened
    drawsThen: number, -- `draws` then
    checked: boolean, -- whether that opening was checked (cardToggle)
    toggled: number, -- when cardToggle last toggled the panel
    shown: any, -- the alert the panel last showed the card of
    dismissed: any, -- the alert whose card was closed unanswered (panelAlert)
    waiting: any, -- the alert a bar without keyboard focus left to another (cardTurn)
    waitingSince: number, -- when it did
}

-- A panel that drew this recently (seconds) is open.
links.PANEL_OPEN = 7
-- How long after opening a card cardToggle checks that the panel drew.
links.CARD_CHECK = 5

-- An Opener; `opened` is the alert opened last, as the store remembers it
-- across reloads, which is not opened again.
function links.opener(opened: any): Opener
    return {
        at = opened,
        panelAt = -math.huge,
        draws = 0,
        since = 0,
        drawsThen = 0,
        checked = true,
        toggled = -math.huge,
        shown = nil,
        dismissed = nil,
        waiting = nil,
        waitingSince = 0,
    }
end

-- The panel drew at `now`.
function links.panelDrawn(o: Opener, now: number)
    o.panelAt = now
    o.draws += 1
end

-- Whether the bar asked at `now` is the one to open `a`'s card. The trigger
-- reaches the bar of every display, in no set order, and a panel opens on
-- the display of the bar that toggles it: so the bar on the display with
-- keyboard focus (`focused`) does. When none has it (that display shows no
-- bar), any bar does at the helper's second trigger, CARD_CHECK later.
function links.cardTurn(o: Opener, a: Alert?, now: number, focused: boolean): boolean
    if focused or not a then
        return true
    elseif o.at == a.at then
        return false
    elseif o.waiting ~= a.at then
        o.waiting = a.at
        o.waitingSince = now
        return false
    end
    return now - o.waitingSince >= links.CARD_CHECK
end

-- Whether to toggle the panel at `now` for `a` (nil: no alert). A new fresh
-- alert toggles it unless it is open: open, it shows the card already. Asked
-- again CARD_CHECK seconds later (the helper triggers twice), it toggles once
-- more if the panel has not drawn since: then it was closed after all, or
-- the toggle closed it.
function links.cardToggle(o: Opener, a: Alert?, now: number, answered: any): boolean
    if not a or not links.alertFresh(a, now, answered) or o.dismissed == a.at then
        return false
    end
    local toggle = false
    if o.at ~= a.at then
        o.at = a.at
        o.since = now
        o.drawsThen = o.draws
        o.checked = false
        toggle = now - o.panelAt > links.PANEL_OPEN
    elseif not o.checked and now - o.since >= links.CARD_CHECK then
        o.checked = true
        toggle = o.draws == o.drawsThen
    end
    if toggle then
        o.toggled = now
    end
    return toggle
end

-- How long after cardToggle toggled the panel an opening counts as its own,
-- not the user's (panelAlert).
local TOGGLE_OWN = 3

-- The alert the panel shows the card of as it draws at `now` (`a`: the one
-- published, nil: none), or nil for Now Playing; records the draw. A card
-- closed unanswered, by a click elsewhere, counts as dismissed once the
-- user opens the panel again (it had not drawn for PANEL_OPEN seconds, and
-- cardToggle did not just open it): that click asks for Now Playing.
function links.panelAlert(o: Opener, a: Alert?, now: number, answered: any): Alert?
    local reopened = now - o.panelAt > links.PANEL_OPEN and now - o.toggled > TOGGLE_OWN
    links.panelDrawn(o, now)
    if not a or not links.alertFresh(a, now, answered) or o.dismissed == a.at then
        return nil
    end
    if reopened and o.shown == a.at then
        o.dismissed = a.at
        return nil
    end
    o.shown = a.at
    return a
end

return table.freeze(links)
