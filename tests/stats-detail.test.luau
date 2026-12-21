-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for styles/mullion/lib/mullion/stats-detail.luau.
-- Run: luau tests/stats-detail.test.luau
--
-- ctx.format is stood in for: bytes gives whole gigabytes, kilobytes or
-- megabytes in the decimal file style, number rounds with no grouping.

local test = require("./check")
local detail = require("../styles/mullion/lib/mullion/stats-detail")

local GB = 1024 * 1024 * 1024

local format = {
    bytes = function(count: number, style: string?): string
        if style == "file" then
            if count >= 1e6 then
                return string.format("%g MB", math.round(count / 1e5) / 10)
            end
            return string.format("%d KB", math.round(count / 1e3))
        end
        return string.format("%g GB", math.round(count / GB * 10) / 10)
    end,
    number = function(value: number, digits: number?): string
        return string.format("%." .. tostring(digits or 0) .. "f", value)
    end,
    percent = function(fraction: number): string
        return string.format("%d%%", math.round(fraction * 100))
    end,
}

local check = test.check

-- CPU
check("cpu without a reading", detail.cpu(nil, format), nil)
local cpu = { cores = { 80, 10, 100, 0 }, user = 12.4, system = 4.6, idle = 83, load = { 2.314, 1.9, 1.5 } }
check("cpu split and load", detail.cpu(cpu, format), "User 12% · System 5% · Load 2.31")
-- The load follows the user's number format (it was always "2.31").
local comma = table.clone(format)
comma.number = function(value: number, digits: number?): string
    return (string.gsub(format.number(value, digits), "%.", ","))
end
check("cpu load in the user's format", detail.cpu(cpu, comma), "User 12% · System 5% · Load 2,31")
-- Percentages follow the user's format too ("12 %" in German).
local spaced = table.clone(format)
spaced.percent = function(fraction: number): string
    return string.format("%d %%", math.round(fraction * 100))
end
check("cpu percent in the user's format", detail.cpu(cpu, spaced), "User 12 % · System 5 % · Load 2.31")
check(
    "cpu without load",
    detail.cpu({ cores = {}, user = 1, system = 2, idle = 97, load = {} }, format),
    "User 1% · System 2%"
)
local cores = detail.cores(cpu)
check("cores count", cores and #cores, 4)
check("core fraction", cores and cores[1], 0.8)
check("core full", cores and cores[3], 1)
check("one core is no strip", detail.cores({ cores = { 50 }, user = 0, system = 0, idle = 0, load = {} }), nil)

-- Memory
check("memory without a reading", detail.memory(nil, format), nil)
local memory = { app = 9 * GB, wired = 2.3 * GB, compressed = 1.2 * GB, swap = { used = 0, total = 0 } }
local function joined(lines: { string }?): string?
    return lines and table.concat(lines, " | ")
end
check("memory split", joined(detail.memory(memory, format)), "App 9 GB · Wired 2.3 GB · Compressed 1.2 GB")
memory.swap = { used = GB, total = 2 * GB }
-- Swap on its own line: on one line the split wrapped after a dangling "·".
check(
    "memory with swap",
    joined(detail.memory(memory, format)),
    "App 9 GB · Wired 2.3 GB · Compressed 1.2 GB | Swap 1 GB"
)
check(
    "memory without swap info",
    joined(detail.memory({ app = 9 * GB, wired = 2.3 * GB, compressed = 1.2 * GB }, format)),
    "App 9 GB · Wired 2.3 GB · Compressed 1.2 GB"
)

-- Disk
check("disk without a reading", detail.disk(nil, format), nil)
check(
    "disk speeds",
    detail.disk({ read = 12e6, write = 300e3, devices = {} }, format),
    "Read 12 MB/s · Write 300 KB/s"
)
check("disk idle", detail.disk({ read = 0, write = 500, devices = {} }, format), "Read 0 KB/s · Write < 1 KB/s")

-- Fans
check("no sensors", detail.fans(nil, format), nil)
check("no fans", detail.fans({ fans = {} }, format), nil)
check("fans without rpm", detail.fans({ fans = { {} } }, format), nil)
check("one fan", detail.fans({ fans = { { rpm = 1850 } } }, format), "1850 rpm")
check("two fans", detail.fans({ fans = { { rpm = 1850 }, { rpm = 1920 } } }, format), "1850 · 1920 rpm")
check("fans at rest", detail.fans({ fans = { { rpm = 0 }, { rpm = 0 } } }, format), "Off")

-- Power
check("no power", detail.power({ fans = {} }, format), nil)
check("low power keeps a decimal", detail.power({ fans = {}, system = 6.42 }, format), "6.4 W")
check("high power is whole", detail.power({ fans = {}, system = 23.6 }, format), "24 W")

test.done("stats-detail")
