--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- OmniWM's timer and store services, with their refusals handled.
-- omniwm.after returns nil and an error past OmniWM's limit of outstanding
-- jobs (32 per owner), and omniwm.store.set returns nil and an error when it
-- cannot save. Mullion keeps working without the timer or the save. Each
-- refusal is logged once, until that service works again, so a failing
-- service doesn't flood the log.

local service = {}

-- The services that refused last time, by name.
local refused: { [string]: boolean } = {}

local function report(what: string, ok: boolean, err: any)
    if ok then
        refused[what] = nil
    elseif not refused[what] then
        refused[what] = true
        omniwm.log("mullion: OmniWM refused " .. what .. ": " .. tostring(err))
    end
end

-- Runs `fn` after `seconds`. Returns the timer, or nil when OmniWM refused it.
function service.after(seconds: number, fn: () -> ()): any
    local handle, err = omniwm.after(seconds, fn)
    report("a timer", handle ~= nil, err)
    return handle
end

-- service.after with one timer per state[key]: a newer call cancels the one
-- still waiting, so quick repeated clicks leave a single wake-up.
function service.rearm(state: { [string]: any }, key: string, seconds: number, fn: () -> ())
    local old = state[key]
    if old ~= nil then
        old:cancel()
    end
    local handle
    handle = service.after(seconds, function()
        if state[key] == handle then
            state[key] = nil
        end
        fn()
    end)
    state[key] = handle
end

-- omniwm.store.set. Returns whether OmniWM saved the value.
function service.save(key: string, value: any): boolean
    local ok, err = omniwm.store.set(key, value)
    report("saving " .. key, ok == true, err)
    return ok == true
end

return table.freeze(service)
