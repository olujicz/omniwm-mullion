-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- A fake Dimmerly for tests: answers the requests the fake host recorded the
-- way Dimmerly's Local Control does. The statuses and fields are the ones its
-- API description lists (Dimmerly/Services/LocalControlServer.swift in
-- github.com/olujicz/Dimmerly), which Dimmerly's own tests check too.
--
--   local server = require("./dimmerly").new(host)
--   server.serve()         -- answers every request not answered yet
--   server.decide(true)    -- the user's click on Allow (false: Don't Allow)

local dimmerly = {}

local BASE = "http://127.0.0.1:47321"

function dimmerly.new(host)
    local server = {
        displays = {} :: { any },
        keys = {} :: { [string]: boolean },
        pairing = nil :: any,
        pausedFor = nil :: number?,
        running = true,
        -- Whether macOS can check OmniWM's signature. Dimmerly checks it only
        -- for a request or key it knows, and then changes nothing.
        checkable = true,
        -- OmniWM's own refusal (network_not_approved), before any request leaves.
        refusal = nil :: string?,
        answered = 0,
        -- How many replies to lose on the way back, after Dimmerly has acted.
        lost = 0,
    }
    local issued = 0

    -- A new 64-digit hex token.
    local function token(): string
        issued += 1
        return string.format("%064x", 0xABC000 + issued)
    end

    local function reply(status: number, json: any)
        local ok = status >= 200 and status < 300
        return { ok = ok, status = status, headers = {}, json = json, error = if ok then nil else "http_status" }
    end

    local function respond(request): any
        local method = request.method or "GET"
        local path = string.sub(request.url, #BASE + 1)
        if path == "/v1/pairings" and method == "POST" then
            if request.body ~= '{"name":"Mullion"}' then
                return reply(400, { error = "invalid_name" })
            elseif server.pairing and server.pairing.status == "pending" then
                return reply(409, { error = "pairing_in_progress", retryAfter = 90 })
            elseif server.pausedFor then
                return reply(429, { error = "pairing_paused", retryAfter = server.pausedFor })
            end
            if not server.checkable then
                return reply(503, { error = "program_not_checked" })
            end
            server.pairing = { id = token(), status = "pending" }
            return reply(201, { id = server.pairing.id, status = "pending", expiresIn = 120 })
        end
        local id = string.match(path, "^/v1/pairings/(%x+)$")
        if id and method == "GET" then
            local pairing = server.pairing
            if not pairing or pairing.id ~= id then
                return reply(404, { error = "unknown_pairing" })
            elseif not server.checkable then
                return reply(503, { error = "program_not_checked" })
            elseif pairing.status == "pending" then
                return reply(200, { status = "pending", expiresIn = 118 })
            elseif pairing.status == "approved" then
                -- The same key when asked again (for a minute, not timed here).
                pairing.key = pairing.key or token()
                server.keys[pairing.key] = true
                return reply(200, { status = "approved", key = pairing.key })
            end
            return reply(200, { status = pairing.status })
        end
        if string.find(path, "^/v1/displays") then
            local authorization = (request.headers or {}).Authorization or ""
            if not server.keys[string.match(authorization, "^Bearer (%x+)$") or ""] then
                return reply(401, { error = "unauthorized" })
            elseif not server.checkable then
                return reply(503, { error = "program_not_checked" })
            end
            if path == "/v1/displays" and method == "GET" then
                return reply(200, { version = 1, displays = server.displays })
            end
            for _, display in server.displays do
                if path == "/v1/displays/" .. display.uuid and method == "PUT" then
                    display.brightness =
                        math.max(10, tonumber(string.match(request.body, '"brightness":(%d+)')) :: number)
                    return reply(200, display)
                end
            end
            return reply(404, { error = "unknown_display" })
        end
        return reply(404, { error = "not_found" })
    end

    function server.serve()
        while server.answered < #host.http do
            server.answered += 1
            local result
            if server.refusal then
                result = { ok = false, status = 0, headers = {}, error = server.refusal }
            elseif not server.running then
                result = { ok = false, status = 0, headers = {}, error = "network" }
            else
                result = respond(host.requests[server.answered])
                if server.lost > 0 then
                    server.lost -= 1
                    result = { ok = false, status = 0, headers = {}, error = "network" }
                end
            end
            host.http[server.answered](result)
        end
    end

    function server.decide(allowed: boolean)
        server.pairing.status = if allowed then "approved" else "denied"
        server.pausedFor = if allowed then nil else 60
    end

    return server
end

return dimmerly
