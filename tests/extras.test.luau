-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- The Extras panel (lib/mullion/extras.luau): what it says about each
-- optional tool, its buttons, and how the controls widget opens it. Run:
-- just test, or zsh tests/sources.zsh && luau tests/extras.test.luau

local host = require("./host")
local check, find = host.check, host.find

local extras = host.lib("mullion/extras")
local NOW = host.now

-- The helper running, with these readings besides.
local function running(readings: { [string]: any }, data: { [string]: any }?): any
    local vars = { ["mullion.menubar"] = host.encode({ at = NOW, items = {}, modes = {} }) }
    for key, reading in readings do
        vars["mullion." .. key] = host.encode(reading)
    end
    local all = data or {}
    all.vars = vars
    return host.ctx(all)
end

local function row(ctx: any, key: string): any
    for _, entry in extras.model(ctx) do
        if entry.key == key then
            return entry
        end
    end
    return nil
end

-- "state | command", for one reading.
local function said(reading: string, value: any, key: string): string
    local entry = row(running({ [reading] = value }), key)
    return if entry then entry.state .. " | " .. tostring(entry.copy) else "no row"
end

-- Until the helper runs, only how to approve it: its readings would be old.
do
    for name, vars in
        {
            missing = {},
            stopped = {
                ["mullion.menubar"] = host.encode({ at = NOW - 200 }),
                ["mullion.logitech"] = host.encode({ error = "not-installed", devices = {} }),
            },
            off = { ["mullion.menubar"] = host.encode({ off = true }) },
        }
    do
        local rows = extras.model(host.ctx({ vars = vars }))
        check(name .. ": one row", #rows, 1)
        check(name .. ": the helper", rows[1].key, "helper")
        check(name .. ": opens Settings", rows[1].run, "open-settings")
    end
end

-- Each tool's next step.
do
    local PODS = "brew trust --formula raulgg/tap/pods-control; brew install raulgg/tap/pods-control"
    local HELPER = "brew trust --formula olujicz/tap/mullion-helper; brew install olujicz/tap/mullion-helper"
    check("pods: not read yet", said("idevices", {}, "pods-control"), "checking | nil")
    check("pods: missing", said("airpods", { error = "not-installed" }, "pods-control"), "missing | " .. PODS)
    check("pods: no AirPods is fine", said("airpods", { error = "no-device" }, "pods-control"), "ready | nil")
    check(
        "pods: no answer",
        said("airpods", { error = "bad-output" }, "pods-control"),
        "attention | brew upgrade raulgg/tap/pods-control"
    )
    check("pods: off in the options", said("airpods", { off = true }, "pods-control"), "no row")

    check("helper: not read yet", said("airpods", {}, "mullion-helper"), "checking | nil")
    check(
        "helper: missing",
        said("idevices", { error = "not-installed", devices = {} }, "mullion-helper"),
        "missing | " .. HELPER
    )
    check(
        "helper: outdated",
        said("idevices", { error = "outdated", devices = {} }, "mullion-helper"),
        "attention | brew upgrade olujicz/tap/mullion-helper"
    )
    -- Refused or incomplete: reinstall, not upgrade or libimobiledevice.
    check(
        "helper: unsigned",
        said("idevices", { error = "unsigned", devices = {} }, "mullion-helper"),
        "attention | brew reinstall olujicz/tap/mullion-helper"
    )
    check(
        "helper: incomplete",
        said("idevices", { error = "broken", devices = {} }, "mullion-helper"),
        "attention | brew reinstall olujicz/tap/mullion-helper"
    )
    check(
        "helper: no library",
        said("idevices", { error = "no-library", devices = {} }, "mullion-helper"),
        "attention | brew install libimobiledevice"
    )
    check(
        "helper: untrusted",
        said("idevices", { untrusted = true, devices = {} }, "mullion-helper"),
        "attention | nil"
    )
    check("helper: no device yet", said("idevices", { devices = {} }, "mullion-helper"), "ready | nil")

    check(
        "openlogi: missing",
        said("logitech", { error = "not-installed", devices = {} }, "openlogi"),
        "missing | brew install --cask openlogi"
    )
    check(
        "openlogi: closed",
        said("logitech", { error = "not-running", devices = {} }, "openlogi"),
        "attention | open -a OpenLogi"
    )
    check("openlogi: ready", said("logitech", { devices = { { name = "MX" } } }, "openlogi"), "ready | nil")
end

-- Dimmerly: only with a display macOS can't dim.
do
    local function displays(available: boolean): any
        return { brightness = { displays = { { id = "1", name = "PHL", available = available } } } }
    end
    check("dimmerly: suggested", row(running({}, displays(false)), "dimmerly") ~= nil, true)
    check("dimmerly: not needed", row(running({}, displays(true)), "dimmerly"), nil)
end

local function buttonLabel(btn: any): string?
    if type(btn) ~= "table" then
        return nil
    end
    for _, child in ipairs(btn) do
        if type(child) == "table" and child.kind == "look.rowTitle" and type(child[1]) == "table" then
            return child[1].text
        end
    end
    return nil
end

-- Copy copies, shows the command in its tooltip, says Copied, and goes back.
do
    host.reset()
    local ctx = running({ logitech = { error = "not-installed", devices = {} } })
    local function button(): any
        return find(extras.panel(ctx), "extras-action-openlogi")
    end
    check("copy: label", buttonLabel(button()), "Copy")
    check("copy: tooltip names command", button().help, "Copy for Terminal: brew install --cask openlogi")
    button().onClick(ctx)
    check("copy: copied", host.calls[1][1] .. " " .. host.calls[1][2], "copy brew install --cask openlogi")
    check("copy: nothing run", #host.calls, 1)
    check("copy: says so", buttonLabel(button()), "Copied")
    host.fire()
    check("copy: back", buttonLabel(button()), "Copy")
    -- A failure is red, dark enough to read on light glass.
    ctx.state.extrasCopyFailed = "openlogi"
    local function ink(): any
        for _, child in ipairs(button()) do
            if child.kind == "look.rowTitle" then
                return child[1].color
            end
        end
        return nil
    end
    check("copy: failed", ink(), "error")
    ctx.data.appearance = "light"
    check("copy: failed, light", ink(), "#D70015")
end

-- Button labels name what they open.
do
    local helperBtn = find(extras.panel(host.ctx({})), "extras-action-helper")
    check("helper: button label", buttonLabel(helperBtn), "Settings…")
    local dimCtx = running({}, { brightness = { displays = { { id = "1", name = "PHL", available = false } } } })
    local dimBtn = find(extras.panel(dimCtx), "extras-action-dimmerly")
    check("dimmerly: button label", buttonLabel(dimBtn), "Download")
end

-- The Batteries panel in controls has no Extras footer; "shell trigger
-- controls extras" still opens Extras directly.
do
    local controls = host.widget("controls")
    local ctx = running({})
    ctx.state.panel = "batteries"
    local function hasText(tree: any, text: string): boolean
        if type(tree) ~= "table" then
            return false
        elseif tree.text == text then
            return true
        end
        for _, child in tree do
            if hasText(child, text) then
                return true
            end
        end
        return false
    end
    check("batteries: no Extras row", hasText(controls.popout(ctx), "Extras…"), false)
    ctx.state.panel = "extras"
    check("controls trigger: opens Extras", find(controls.popout(ctx), "extras-openlogi") ~= nil, true)
end

host.done("extras")
