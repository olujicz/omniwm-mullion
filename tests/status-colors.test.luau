-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Amber ("warning") means "needs attention": OmniWM's paused shortcuts (the
-- mode chip) and the OmniWM icon while Secure Input pauses them. System
-- Stats' hot temperature is red, darker on light glass. And the
-- AirPods orb's error tile, which sends the failed request again. Run: just
-- test, or zsh tests/sources.zsh && luau tests/status-colors.test.luau

local host = require("./host")
local check = host.check

-- The mode chip: amber when paused, readable in Light Mode, else green.
do
    local pills = host.lib("mullion/pills")
    local function chip(mode: string, appearance: string): any
        return pills.modeChip({ keyboardMode = mode }, 32, host.ctx({ appearance = appearance }))
    end
    local dark, light = chip("paused", "dark"), chip("paused", "light")
    check("paused, dark: fill", dark.fill, "warning/0.14")
    check("paused, dark: ink", dark[1].color, "warning")
    check("paused, light: a wash", light.fill, "warning/0.20")
    check("paused, light: amber ink, not white", light[1].color, "#C93400")
    check("window mode: green", chip("window", "dark")[1].color, "success")
    check("normal: no chip", chip("normal", "dark"), nil)
end

-- The OmniWM icon.
do
    local omniwm = host.widget("omniwm")
    local vars = {
        ["mullion.menubar"] = host.encode({ at = host.now, items = { omniwm = false }, modes = { omniwm = "show" } }),
    }
    local function color(locked: boolean): any
        local tree = omniwm.render(host.ctx({ vars = vars, bar = { style = { secureInput = locked } } }))
        local function symbol(node: any): any
            for _, child in node do
                if type(child) == "table" then
                    local found = if child.name == "omniwm.lock" or child.name == "omniwm" then child else symbol(child)
                    if found then
                        return found
                    end
                end
            end
            return nil
        end
        local found = symbol(tree)
        return found and found.color
    end
    check("omniwm icon: amber under Secure Input", color(true), "warning")
    check("omniwm icon: neutral otherwise", color(false), "foreground")
end

-- A hot sensor's temperature in System Stats.
do
    local stats = host.lib("mullion/system-stats")
    local function temperature(appearance: string): any
        local metric =
            { title = "CPU", percent = "90%", value = 0.9, temperatureText = "96°C", hot = true, detail = "" }
        local tree = stats.addRows(
            host.ctx({ appearance = appearance }),
            {},
            { metrics = { metric }, displays = {} },
            300
        )
        local function text(node: any): any
            for _, child in node do
                if type(child) == "table" then
                    local found = if child.text == "96°C" then child else text(child)
                    if found then
                        return found
                    end
                end
            end
            return nil
        end
        local found = text(tree)
        return found and found.color
    end
    check("system stats: hot, dark", temperature("dark"), "error")
    check("system stats: hot, light", temperature("light"), "#D70015")
end

-- AirPods: a mode that failed to change is sent again by a click.
do
    host.reset()
    local airpods = host.lib("mullion/airpods")
    local ctx = host.ctx({
        outputs = { { id = "p", name = "Pods", kind = "airpodspro", transport = "bluetooth", default = true } },
    })
    ctx.instance = {
        options = {},
        state = {},
        provider = { status = "running", state = { mode = { mode = "off", modes = { "off", "noise-cancellation" } } } },
    }
    local function draw(): any
        return airpods.ancPill(ctx)
    end
    draw()
    check("airpods: reads the mode", host.calls[1] and host.calls[1][2], "airpods-refresh")
    host.sent[1]({ ok = false, error = "timeout" })
    local failed = host.find(draw(), "airpods-error")
    check("airpods: a failed read says so", failed and failed.help, "Could not read the mode: timeout (click to retry)")
    ctx.state.airpodsOpen = true
    host.find(draw(), "noise-cancellation").onClick(ctx)
    host.sent[2]({ ok = false, error = "timeout" })
    failed = host.find(draw(), "airpods-error")
    check("airpods: failed change", failed and failed.help, "Could not change the mode: timeout (click to retry)")
    failed.onClick(ctx)
    check("airpods: retry sends the change", host.calls[3] and host.calls[3][2], "airpods-set")
    check("airpods: retry sends the mode", host.calls[3] and host.calls[3][3], "noise-cancellation")
    check("airpods: no error while it retries", host.find(draw(), "airpods-error"), nil)
end

host.done("status-colors")
