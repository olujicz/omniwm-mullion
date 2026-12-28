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
    check("paused, light: amber ink, not white", light[1].color, "#8F2500")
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
    check("system stats: hot, light", temperature("light"), "#9E0010")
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

-- Small text in a panel reads at 4.5:1 on the glass measured on screen: light
-- glass at its darkest and dark glass at its lightest.
do
    local GLASS = { light = { 197, 189, 186 }, dark = { 67, 65, 95 } }
    local function luminance(rgb: { number }): number
        local sum = 0
        for index, weight in { 0.2126, 0.7152, 0.0722 } do
            local v = rgb[index] / 255
            sum += weight * (if v <= 0.03928 then v / 12.92 else ((v + 0.055) / 1.055) ^ 2.4)
        end
        return sum
    end
    local function contrast(ink: string, appearance: string): number
        local back = GLASS[appearance]
        local rgb = {}
        local alpha = string.match(ink, "^foreground/([%d.]+)$")
        for index = 1, 3 do
            rgb[index] = if alpha
                then back[index] + ((if appearance == "light" then 0 else 255) - back[index]) * tonumber(alpha)
                else tonumber(string.sub(ink, 2 * index, 2 * index + 1), 16)
        end
        local a, b = luminance(back), luminance(rgb)
        return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05)
    end
    local glass = host.lib("mullion/glass")
    local parts = host.lib("mullion/parts")
    for _, appearance in { "light", "dark" } do
        local label = contrast(host.text(parts.sectionLabel("Output"), "Output").color, appearance)
        check("section label reads, " .. appearance, label >= 4.5, true)
        local note = contrast(host.text(parts.note("Unavailable"), "Unavailable").color, appearance)
        check("note reads, " .. appearance, note >= 4.5, true)
    end
    for _, status in { "error", "warning", "success" } do
        local ink = glass.statusText(host.ctx({ appearance = "light" }), status)
        check(status .. " text reads, light", contrast(ink, "light") >= 4.5, true)
    end
end

-- A status tile's shades (lib/look.luau): a role takes "/alpha", a "#RRGGBB"
-- two more digits.
do
    local look = host.lib("look")
    local dark, light = host.ctx({ appearance = "dark" }), host.ctx({ appearance = "light" })
    check("shade: role, dark", look.statusFill("success", "privacy", dark), "success/0.16")
    check("shade: role, light", look.statusFill("success", "privacy", light), "success/0.92")
    check("shade: hex, dark", look.statusFill("#BF5AF2", "privacy", dark), "#BF5AF229")
    check("shade: hex, light", look.statusFill("#8944AB", "privacy", light), "#8944ABEB")
    check("shade: hex hover", look.statusHover("#BF5AF2", "privacy", dark), "#BF5AF23D")
    check("ink: hex, dark", look.statusInk("#BF5AF2", dark), "#BF5AF2")
    check("ink: hex, light", look.statusInk("#8944AB", light), "accentForeground")
end

host.done("status-colors")
