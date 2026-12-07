-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Shell values the Mullion providers publish as JSON objects (widgets/helper:
-- mullion.menubar, mullion.meetings, mullion.idevices, mullion.logitech).

local vars = {}

-- The value `key` decoded, or nil when it is unset or not a JSON object.
-- With `stale` given, a value whose `at` (Unix seconds) is more than
-- `stale` seconds old is nil too, and the second result is true: the
-- provider stopped or died without saying so.
function vars.read(ctx, key: string, stale: number?): (any, boolean)
    local text = (ctx.data.vars or {})[key]
    if type(text) ~= "string" then
        return nil, false
    end
    local ok, value = pcall(json.decode, text)
    if not ok or type(value) ~= "table" then
        return nil, false
    end
    if stale and type(value.at) == "number" and ctx.data.seconds - value.at > stale then
        return nil, true
    end
    return value, false
end

return table.freeze(vars)
