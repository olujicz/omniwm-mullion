-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
-- Copyright (C) 2026 olujicz
--
-- Modified by olujicz: 2026-12-16.
-- What System Stats shows, from OmniWM's Default system stats widget
-- (widgets/system-stats): moved here so the System Stats panel and Control
-- Center's System Stats detail (control-center.luau) share it.

local demo = require("./vars").demo
local glass = require("./glass")

-- The finished look (glass.look).
local look = glass.look

local statsModel = {}

local function rounded(bytes: number): number
    if bytes <= 0 then
        return 0
    end
    local scale = 10 ^ (math.floor(math.log10(bytes)) - 2)
    return math.round(bytes / scale) * scale
end

local function fraction(used: number, total: number): number?
    return if total > 0 then math.clamp(used / total, 0, 1) else nil
end

local function uptime(seconds: number): string
    local total = math.floor(seconds)
    local days = total // 86400
    local hours = (total % 86400) // 3600
    local minutes = (total % 3600) // 60
    if days > 0 then
        return string.format("%dd %dh %dm", days, hours, minutes)
    end
    if hours > 0 then
        return string.format("%dh %dm", hours, minutes)
    end
    return string.format("%dm", minutes)
end

local function pressureName(pressure: string): string
    if pressure == "normal" then
        return "Normal"
    end
    return if pressure == "warning" then "Warning" else "Critical"
end

local function batteryStatus(ctx: Context): string
    local power = ctx.data.power
    if power and power.charged then
        return "Fully charged"
    end
    if ctx.data.charging then
        return "Charging"
    end
    local remaining = power and power.remaining
    if not remaining then
        return "…"
    end
    return if remaining >= 60
        then string.format("%dh %dm", remaining // 60, remaining % 60)
        else string.format("%dm", remaining)
end

local function sparkline(values: { number }, width: number, height: number, top: number): string?
    if #values < 2 then
        return nil
    end
    local parts = table.create(#values)
    for index, value in values do
        local x = (index - 1) * width / (#values - 1)
        local y = height - math.clamp(value / top, 0, 1) * height
        parts[index] = string.format("%s %.2f %.2f", index == 1 and "M" or "L", x, y)
    end
    return table.concat(parts, " ")
end

function statsModel.read(ctx: Context)
    local data = ctx.data
    local system = data.system
    local thermal = data.thermal
    local cpu = data.cpu and data.cpu / 100
    local gpu = data.gpu and data.gpu / 100
    local loading = "Loading…"
    local m = {}
    m.cpu = {
        title = "CPU",
        symbol = "cpu",
        value = cpu,
        detail = cpu and "Total processor" or "Waiting for delta",
        temperature = thermal and thermal.cpu,
    }
    m.gpu = {
        title = "GPU",
        symbol = "cube",
        value = gpu,
        detail = thermal and thermal.gpuName or (gpu and "Device utilization" or "Unavailable"),
        temperature = thermal and thermal.gpu,
    }
    m.memory = { title = "Memory", symbol = "memorychip", value = data.memory and data.memory / 100, detail = loading }
    m.disk = { title = "Disk", symbol = "internaldrive", value = data.disk and data.disk / 100, detail = loading }
    if system then
        local memory = system.memory
        m.memory.value = fraction(memory.used, memory.total)
        m.memory.detail = ctx.format.bytes(memory.used) .. " / " .. ctx.format.bytes(memory.total)
        if memory.pressure then
            m.memory.pressure = memory.pressure
            m.memory.detail ..= " · " .. pressureName(memory.pressure)
        end
        local disk = system.disk
        m.disk.value = fraction(disk.used, disk.total)
        m.disk.detail = ctx.format.bytes(disk.used, "file")
            .. " / "
            .. ctx.format.bytes(disk.total, "file")
            .. " · "
            .. ctx.format.bytes(rounded(math.max(disk.total - disk.used, 0)), "file")
            .. " free"
        m.host = {
            name = demo.hostName(ctx, system.host.name),
            chip = system.host.chip,
            model = system.host.model,
            os = system.host.os,
            uptime = uptime(system.uptime),
        }
        m.displays = {}
        for _, display in ipairs(system.displays) do
            m.displays[#m.displays + 1] = string.format("%d×%d @ %d Hz", display.w, display.h, display.hz)
        end
        if #m.displays == 0 then
            m.displays[1] = "Display data unavailable"
        end
    end
    m.metrics = { m.cpu, m.gpu, m.memory, m.disk }
    for _, metric in m.metrics do
        metric.percent = metric.value and ctx.format.percent(metric.value) or "—"
        metric.warn = metric.value ~= nil and metric.value >= 0.9
        metric.hot = metric.temperature ~= nil and metric.temperature > 90
        metric.temperatureText = metric.temperature and string.format("%s°C", ctx.format.number(metric.temperature, 0))
            or nil
    end
    local history = data.networkHistory
    m.network = {
        total = history and string.format(
            "↓%s ↑%s",
            ctx.format.bytes(history.received, "file"),
            ctx.format.bytes(history.sent, "file")
        ) or "…",
    }
    if history and #history.down >= 2 then
        -- The top of the graph's scale: the highest rate, never under 1 KB/s.
        local top = 1024
        for _, value in history.down do
            top = math.max(top, value)
        end
        for _, value in history.up do
            top = math.max(top, value)
        end
        m.network.peak = top
        m.network.graph = function(width: number, height: number): (string?, string?)
            return sparkline(history.down, width, height, top), sparkline(history.up, width, height, top)
        end
    end
    if data.battery then
        local level = math.clamp(data.battery / 100, 0, 1)
        local plugged = data.power ~= nil and data.power.source == "ac"
        m.battery = {
            level = level,
            percent = ctx.format.percent(level),
            charging = data.charging,
            status = batteryStatus(ctx),
            low = level <= 0.2 and not data.charging,
            symbol = look.batterySymbol(level * 100, data.charging or plugged),
        }
    end
    return m
end

return table.freeze(statsModel)
