-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Dimmerly (optional): brightness for displays macOS can't dim itself, such
-- as DDC monitors, through Dimmerly's Local Control on 127.0.0.1. The API is
-- described in Dimmerly's Dimmerly/Services/LocalControlServer.swift; the
-- fake in tests/dimmerly.luau answers as it says.
--
-- Dimmerly gives its displays only to apps the user approved. Mullion asks
-- for that when the user clicks Connect in Control Center, never by itself,
-- and keeps the key it gets in omniwm.store. OmniWM writes that store
-- unencrypted under ~/.local/state/omniwm/shell. Dimmerly knows
-- the OmniWM the user approved by its code signature, so a copied key alone
-- doesn't work from another program. That doesn't stop software in the
-- account that changes Dimmerly's saved settings or gets OmniWM to act for
-- it (every widget in OmniWM counts as OmniWM), nor administrator rights. An
-- OmniWM without a developer signature (a build of your own) has only the
-- key. Never log the key or a request's id.
--
-- Polls (reading the displays, or how a request is coming along) happen only
-- while Control Center is drawn: one at a time and at most every POLL
-- seconds, and none at all without a key or a request the user started. The
-- limit is for polls only: a click on Connect and a set level don't wait for
-- them. Set levels have a limit of their own (SPACING).

local service = require("./service")

local dimmerly = {}

local URL = "http://127.0.0.1:47321/v1/"
local POLL, STALE = 2, 10
local MAX_DISPLAYS = 16
-- The least time between two levels for one display. Dimmerly writes a level
-- to the monitor only once none has come for 0.1 s, so a drag sent faster
-- would show nothing until it stops.
local SPACING = 0.15
-- How long Dimmerly keeps an approved key for the app to collect.
local COLLECT = 300
-- How long a level that could not be set is reported.
local FAILED = 10
local STORE_KEY = "dimmerlyKey"

-- Keys and request ids: 64 hex digits.
local function isToken(value): boolean
    return type(value) == "string" and #value == 64 and string.find(value, "%X") == nil
end

-- A key Dimmerly refused that OmniWM could not delete: as good as deleted.
local undeleted: string? = nil

local function savedKey(): string?
    local key = omniwm.store.get(STORE_KEY)
    return if isToken(key) and key ~= undeleted then key else nil
end

-- A display as Dimmerly last reported it, and the number of the request
-- (nextRequest) that answer belongs to.
export type Display = { uuid: string, name: string, value: number, request: number? }

-- Numbers requests for displays in the order they go out. Polls and set
-- levels overlap, so an answer can come after the one to a later request;
-- it is older then, and must not replace it.
local function nextRequest(state): number
    state.dimmerlyRequests = (state.dimmerlyRequests or 0) + 1
    return state.dimmerlyRequests
end

-- Dimmerly's displays by upper-cased UUID, or nil for an answer that isn't
-- a list of displays. A uuid that isn't one is left out: it goes into the
-- path of later requests, and whatever answers on the port may not be
-- Dimmerly.
local function parse(list): { [string]: Display }?
    if type(list) ~= "table" then
        return nil
    end
    local displays = {}
    for index, display in ipairs(list) do
        if index > MAX_DISPLAYS then
            break
        end
        if
            type(display) == "table"
            and type(display.uuid) == "string"
            and type(display.brightness) == "number"
            and string.find(display.uuid, "^%x+%-%x+%-%x+%-%x+%-%x+$")
        then
            displays[string.upper(display.uuid)] = {
                uuid = display.uuid,
                name = if type(display.name) == "string" then display.name else "Display",
                value = math.clamp(display.brightness, 0, 100),
            }
        end
    end
    return displays
end

-- What a request without an answer from Dimmerly means: OmniWM doesn't let
-- Control Center connect to 127.0.0.1, or Dimmerly isn't there.
local function unanswered(result): string?
    if result.error == "network_not_approved" or result.error == "network_denied" then
        return "permission"
    elseif result.error == "network_blocked" then
        return "blocked"
    end
    return if result.status == 0 then "offline" else nil
end

-- A 401: Dimmerly doesn't accept the key (any more), usually because the user
-- removed Mullion there. Only the key that was refused is dropped, not one
-- saved since the request went out.
local function refused(state, result, key: string): boolean
    if result.status ~= 401 then
        return false
    end
    if savedKey() == key then
        if not service.save(STORE_KEY, nil) then
            undeleted = key
        end
        state.dimmerlyDisplays = nil
        state.dimmerlyNote = "removed"
    end
    return true
end

local function pollDisplays(state, key: string)
    local request = nextRequest(state)
    state.dimmerlyRequest = omniwm.http({
        url = URL .. "displays",
        headers = { Authorization = "Bearer " .. key },
        response = "json",
        timeout = 2,
        maxBytes = 65536,
    }, function(result)
        state.dimmerlyRequest = nil
        if refused(state, result, key) or savedKey() ~= key then
            return
        end
        local displays = result.ok and type(result.json) == "table" and parse(result.json.displays)
        if displays then
            local shown = state.dimmerlyDisplays or {}
            for id, display in displays do
                display.request = request
                -- A level set since this went out, and already answered.
                if shown[id] and shown[id].request > request then
                    displays[id] = shown[id]
                end
            end
            state.dimmerlyDisplays = displays
            state.dimmerlySeenAt = os.clock()
            state.dimmerlyNote = nil
        else
            state.dimmerlyNote = unanswered(result) or "error"
        end
    end)
end

local function pollPairing(state, pairing)
    local function finish(note: string?)
        state.dimmerlyPairing = nil
        state.dimmerlyNote = note
    end
    if os.clock() >= pairing.untilClock then
        finish("expired")
        return
    end
    state.dimmerlyRequest = omniwm.http(
        { url = URL .. "pairings/" .. pairing.id, response = "json", timeout = 2, maxBytes = 4096 },
        function(result)
            state.dimmerlyRequest = nil
            local current = state.dimmerlyPairing
            if not current or current.id ~= pairing.id then
                return
            end
            local answer = if type(result.json) == "table" then result.json else {}
            if result.ok and answer.status == "approved" then
                -- Not asked for again: unsaved, the key is lost, so connect again.
                finish(if isToken(answer.key) and service.save(STORE_KEY, answer.key) then nil else "error")
            elseif result.ok and (answer.status == "denied" or answer.status == "expired") then
                finish(answer.status)
            elseif result.status == 404 then
                finish("expired")
            elseif result.status == 503 then
                -- Dimmerly couldn't check OmniWM's signature (program_not_checked):
                -- the request is still there, so keep asking until it runs out.
                return
            elseif result.error == "timeout" or result.error == "network" then
                -- A dropped connection, maybe with the key on its way: Dimmerly
                -- hands it to the same program again for a minute, so keep
                -- asking until the request runs out. If Local Control was
                -- switched off or Dimmerly quit, it no longer knows the request.
                return
            elseif not (result.ok and answer.status == "pending") then
                finish(unanswered(result) or "error")
            end
        end
    )
end

-- One request when one is due: how the user's answer is coming along, or
-- the displays.
local function poll(state)
    local key, pairing = savedKey(), state.dimmerlyPairing
    if not key and not pairing then
        return
    end
    local now = os.clock()
    local polled = state.dimmerlyPolledAt
    if state.dimmerlyRequest or (type(polled) == "number" and now - polled < POLL) then
        return
    end
    state.dimmerlyPolledAt = now
    if key then
        state.dimmerlyPairing = nil
        pollDisplays(state, key)
    else
        pollPairing(state, pairing)
    end
end

-- Dimmerly's displays, or nil when it isn't connected or hasn't answered for
-- STALE seconds. Called while Control Center is drawn, which is what polls.
function dimmerly.displays(state): { [string]: Display }?
    poll(state)
    local seen = state.dimmerlySeenAt
    if not savedKey() or type(seen) ~= "number" or os.clock() - seen > STALE then
        return nil
    end
    return state.dimmerlyDisplays
end

-- Asks Dimmerly to let the user approve Mullion. Only from a click.
function dimmerly.connect(state)
    if state.dimmerlyAsking or state.dimmerlyPairing or savedKey() then
        return
    end
    state.dimmerlyNote = nil
    local request = omniwm.http({
        url = URL .. "pairings",
        method = "POST",
        headers = { ["Content-Type"] = "application/json" },
        body = '{"name":"Mullion"}',
        response = "json",
        timeout = 2,
        maxBytes = 4096,
    }, function(result)
        state.dimmerlyAsking = nil
        local answer = if type(result.json) == "table" then result.json else {}
        if result.status == 201 and isToken(answer.id) then
            local wait = if type(answer.expiresIn) == "number" then answer.expiresIn else 120
            state.dimmerlyPairing = { id = answer.id, untilClock = os.clock() + wait + COLLECT }
            state.dimmerlyPolledAt = os.clock()
        elseif result.status == 409 or result.status == 429 then
            local wait = if type(answer.retryAfter) == "number" then answer.retryAfter else 60
            state.dimmerlyNote = if result.status == 409 then "busy" else "paused"
            state.dimmerlyRetryAt = os.clock() + wait
        else
            state.dimmerlyNote = unanswered(result) or "error"
        end
    end)
    state.dimmerlyAsking = request
    if not request then
        state.dimmerlyNote = "error" -- OmniWM took no request
    end
end

-- Sends a display's waiting level, or plans to when SPACING is over. The
-- answer (Dimmerly keeps displays at 10 % or more) becomes its level at once,
-- so a released slider settles, unless the key has changed or a later request
-- was answered meanwhile. When it fails and no newer level is waiting,
-- dimmerly.failure says so.
local function sendLevel(state, uuid: string)
    local id = string.upper(uuid)
    local slot = state.dimmerlyLevels[id]
    if slot.waiting == nil or slot.open or slot.timer then
        return
    end
    local wait = if slot.sentAt then slot.sentAt + SPACING - os.clock() else 0
    if wait > 0 then
        slot.timer = service.after(wait, function()
            slot.timer = nil
            sendLevel(state, uuid)
        end)
        if slot.timer then
            return
        end
    end
    local value, key = slot.waiting, savedKey()
    slot.waiting = nil
    if not key then
        return
    end
    local request = nextRequest(state)
    local function settle(note: string?)
        local failed = state.dimmerlyFailed
        if slot.waiting ~= nil then
            return -- a later level is about to go out
        elseif note then
            state.dimmerlyFailed = { id = id, note = note, at = os.clock() }
        elseif failed and failed.id == id then
            state.dimmerlyFailed = nil
        end
    end
    local function answered(result)
        if refused(state, result, key) or savedKey() ~= key then
            return
        end
        local level = if result.ok and type(result.json) == "table" then result.json.brightness else nil
        if type(level) ~= "number" then
            settle(unanswered(result) or "error")
            return
        end
        settle(nil)
        local shown = type(state.dimmerlyDisplays) == "table" and state.dimmerlyDisplays[id]
        if shown and shown.request <= request then
            shown.value = math.clamp(level, 0, 100)
            shown.request = request
        end
    end
    slot.open, slot.sentAt = true, os.clock()
    local sent = omniwm.http({
        url = URL .. "displays/" .. uuid,
        method = "PUT",
        headers = { ["Content-Type"] = "application/json", Authorization = "Bearer " .. key },
        body = string.format('{"brightness":%d}', value),
        response = "json",
        timeout = 2,
        maxBytes = 4096,
    }, function(result)
        slot.open = false
        answered(result)
        sendLevel(state, uuid)
    end)
    if not sent then
        slot.open = false
        settle("refused") -- OmniWM took no request
    end
end

-- Sets a display to value (0-100): at once, or after the level before it.
-- Of the levels set meanwhile, as while a slider is dragged, only the last
-- goes out.
function dimmerly.set(state, uuid: string, value: number)
    local id = string.upper(uuid)
    state.dimmerlyLevels = state.dimmerlyLevels or {}
    state.dimmerlyLevels[id] = state.dimmerlyLevels[id] or {}
    state.dimmerlyLevels[id].waiting = value
    sendLevel(state, uuid)
end

local NOTES = table.freeze({
    denied = "Dimmerly did not allow Mullion.",
    expired = "The request ran out. Connect again.",
    removed = "Dimmerly no longer accepts Mullion's key.",
    offline = "Dimmerly isn't running, or its Local Control is off.",
    permission = "Allow 127.0.0.1 for Control Center in OmniWM: Settings > Permissions.",
    blocked = "This Mac's OmniWM policy blocks 127.0.0.1.",
    error = "Dimmerly gave an unexpected answer.",
    refused = "OmniWM is busy. Try again.",
})

-- Why the last level set failed, in the last FAILED seconds: on the display
-- `uuid`, or on any without one. Nil when it worked.
function dimmerly.failure(state, uuid: string?): string?
    local failed = state.dimmerlyFailed
    if not failed or os.clock() - failed.at > FAILED or (uuid and string.upper(uuid) ~= failed.id) then
        return nil
    end
    return NOTES[failed.note]
end

dimmerly.FAILED_TITLE = "Brightness Not Changed"

export type Status = { title: string, text: string, connect: boolean, permission: boolean }

-- What Control Center says while Dimmerly's displays aren't there or a level
-- could not be set, or nil when there is nothing to say. `connect`: a click
-- asks for approval.
function dimmerly.status(state): Status?
    local function status(title: string, text: string, connect: boolean?): Status
        return {
            title = title,
            text = text,
            connect = connect == true,
            permission = state.dimmerlyNote == "permission",
        }
    end
    local note = state.dimmerlyNote
    if savedKey() then
        local seen = state.dimmerlySeenAt
        local fresh = type(seen) == "number" and os.clock() - seen <= STALE and state.dimmerlyDisplays ~= nil
        if fresh then
            local failure = dimmerly.failure(state)
            if not failure then
                return nil
            end
            return {
                title = dimmerly.FAILED_TITLE,
                text = failure,
                connect = false,
                permission = state.dimmerlyFailed.note == "permission",
            }
        end
        local text = NOTES[note]
        return if text then status("Dimmerly", text) else nil
    elseif state.dimmerlyAsking or state.dimmerlyPairing then
        return status("Waiting for Dimmerly…", "Choose Allow in Dimmerly's window.")
    end
    if note == "busy" or note == "paused" then
        local left = (state.dimmerlyRetryAt or 0) - os.clock()
        if left > 0 then
            local minutes = math.ceil(left / 60)
            return status(
                "Dimmerly",
                (
                    if note == "busy"
                        then "Dimmerly is asking about another request."
                        else "Dimmerly takes no new requests right now."
                )
                    .. (if minutes == 1 then " Try again in a minute." else " Try again in " .. minutes .. " minutes.")
            )
        end
    end
    return status("Connect Dimmerly…", NOTES[note] or "Dimmerly asks you to allow Mullion.", true)
end

return table.freeze(dimmerly)
