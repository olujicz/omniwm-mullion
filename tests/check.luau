-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Shared by the Luau tests (host.luau too): check each assertion, then
-- done(<name>) at the end, which errors if any check failed.
--
--   local test = require("./check")
--   local check = test.check
--   check("name", got, want)
--   test.done("name")

local test = {}

local failures = 0

-- Counts a failure and says why.
function test.fail(name: string, why: string)
    failures += 1
    print(string.format("FAIL %s: %s", name, why))
end

function test.check(name: string, got: any, want: any)
    if got ~= want then
        test.fail(name, string.format("got %s, want %s", tostring(got), tostring(want)))
    end
end

-- A condition that should hold; detail says what went wrong when it doesn't.
function test.ok(name: string, cond: boolean, detail: string?)
    if not cond then
        test.fail(name, detail or "expected true")
    end
end

-- A number within 1e-6 of want.
function test.near(name: string, got: number?, want: number)
    if type(got) ~= "number" or math.abs(got - want) > 1e-6 then
        test.fail(name, string.format("got %s, want %.6f", tostring(got), want))
    end
end

function test.done(name: string)
    if failures > 0 then
        error(string.format("%s: %d failed", name, failures))
    end
    print(name .. ": ok")
end

-- A stand-in for OmniShell's json global: decode looks the text up in
-- `decoded`; anything else is malformed and throws, as a bad value would.
-- The CLI's globals are read-only, so a test hands it to the functions under
-- test through their environment (setfenv).
function test.json(decoded: { [string]: any }): any
    return {
        decode = function(text: string)
            local value = decoded[text]
            if value == nil then
                error("malformed JSON: " .. text)
            end
            return value
        end,
    }
end

return test
