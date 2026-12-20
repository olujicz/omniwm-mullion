-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- The System Stats panel's detail lines, from OmniWM 0.9.5's detail feeds:
-- ctx.data.cpuDetail, memoryDetail, diskActivity and sensors. OmniWM samples
-- a detail feed only while a view that reads it is shown, so the panel reads
-- them in its popout and the bar button never does. Each function returns
-- nil while its feed has no reading, and the panel then keeps its 0.9.0 line.
--
-- `format` is ctx.format (bytes and number); tests pass a stand-in.

local percent = require("./vars").percent

local detail = {}

-- "User 12% · System 4% · Load 2.31": the split of all cores' time and the
-- one-minute load average, in the user's number format.
function detail.cpu(cpu, format): string?
    if not cpu then
        return nil
    end
    local text = "User " .. percent(cpu.user) .. " · System " .. percent(cpu.system)
    if cpu.load and cpu.load[1] then
        text ..= " · Load " .. format.number(cpu.load[1], 2)
    end
    return text
end

-- Each core's busy share, 0 to 1, in the kernel's core order; nil with
-- fewer than two cores, where the CPU meter already says it all.
function detail.cores(cpu): { number }?
    if not cpu or #cpu.cores < 2 then
        return nil
    end
    local cores = table.create(#cpu.cores)
    for index, value in cpu.cores do
        cores[index] = math.clamp(value / 100, 0, 1)
    end
    return cores
end

-- Activity Monitor's split of used memory: "App 9.1 GB · Wired 2.3 GB ·
-- Compressed 1.2 GB", and "Swap 1 GB" on a line of its own while swap is in
-- use, as all four on one line wrapped after a dangling "·".
function detail.memory(memory, format): { string }?
    if not memory then
        return nil
    end
    local text = "App "
        .. format.bytes(memory.app)
        .. " · Wired "
        .. format.bytes(memory.wired)
        .. " · Compressed "
        .. format.bytes(memory.compressed)
    if memory.swap and memory.swap.used > 0 then
        return { text, "Swap " .. format.bytes(memory.swap.used) }
    end
    return { text }
end

-- A transfer rate as the network rows show it: "0 KB/s" when idle, never a
-- byte count, so the column keeps its width.
function detail.rate(format, rate: number?): string
    local bytes: number = rate or 0
    if bytes <= 0 then
        return "0 KB/s"
    elseif bytes < 1000 then
        return "< 1 KB/s"
    end
    return format.bytes(bytes, "file") .. "/s"
end

-- "Read 12 MB/s · Write 300 KB/s": all disks together.
function detail.disk(disk, format): string?
    if not disk then
        return nil
    end
    return "Read " .. detail.rate(format, disk.read) .. " · Write " .. detail.rate(format, disk.write)
end

-- "1,850 rpm", "1,850 · 1,920 rpm" for two fans, or "Off" while every fan
-- stands still (a MacBook Pro at rest). nil without fans (a MacBook Air) or
-- without a reading.
function detail.fans(sensors, format): string?
    if not sensors or #sensors.fans == 0 then
        return nil
    end
    local speeds = {}
    for _, fan in sensors.fans do
        if fan.rpm then
            speeds[#speeds + 1] = fan.rpm
        end
    end
    if #speeds == 0 then
        return nil
    end
    local spinning = false
    local parts = table.create(#speeds)
    for index, rpm in speeds do
        spinning = spinning or rpm > 0
        parts[index] = format.number(rpm, 0)
    end
    if not spinning then
        return "Off"
    end
    return table.concat(parts, " · ") .. " rpm"
end

-- "12.4 W": what the whole Mac draws, where it reports it.
function detail.power(sensors, format): string?
    local watts = sensors and sensors.system
    if not watts or watts < 0 then
        return nil
    end
    return format.number(watts, if watts < 10 then 1 else 0) .. " W"
end

return table.freeze(detail)
