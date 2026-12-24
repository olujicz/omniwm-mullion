--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- The Extras panel: each optional tool Mullion can use, whether it is ready,
-- and the next step when it isn't, with a button that copies the command to
-- paste in Terminal or opens what is needed. Mullion never runs Homebrew
-- itself. Opened by the Live Activity's helper orb, Control Center (in place),
-- and "shell trigger controls extras".
--
-- What is installed comes from the helper's readings (mullion.airpods,
-- mullion.idevices, mullion.logitech; widgets/helper), so until the helper
-- runs the panel shows only how to approve it. Dimmerly is not read by the
-- helper: it is suggested while macOS can't dim a display. Only Control
-- Center knows whether it is connected (OmniWM keeps each widget's store
-- apart), so only its list can say Ready.

local look = require("../look")
local footer = require("./footer")
local glass = require("./glass")
local menubar = require("./menubar")
local service = require("./service")
local vars = require("./vars")

local extras = {}

local GUIDE = "https://github.com/olujicz/omniwm-mullion/blob/main/docs/optional-dependencies.md"
local DIMMERLY = "https://github.com/olujicz/Dimmerly/releases/latest"

-- brew trust: Homebrew 7 and later need it once for a formula outside
-- Homebrew's own; earlier versions don't know it and go on to the install.
local function tapped(formula: string): string
    return "brew trust --formula " .. formula .. "; brew install " .. formula
end

export type Row = {
    key: string,
    title: string,
    symbol: string,
    state: "ready" | "missing" | "attention" | "optional" | "checking",
    text: string,
    copy: string?, -- a command for Terminal
    run: string?, -- an OmniWM command
    url: string?,
}

local function airpodsRow(ctx): Row?
    local reading = vars.read(ctx, "mullion.airpods")
    if not reading then
        return {
            key = "pods-control",
            title = "AirPods noise control",
            symbol = "airpods",
            state = "checking",
            text = "Looking for pods-control.",
        }
    end
    -- Off in the helper's options: nothing to set up.
    if reading.off then
        return nil
    end
    local row: Row = {
        key = "pods-control",
        title = "AirPods noise control",
        symbol = "airpods",
        state = "ready",
        text = "Shows while AirPods are the sound output.",
    }
    if reading.error == "not-installed" then
        row.state, row.text, row.copy = "missing", "Needs pods-control.", tapped("raulgg/tap/pods-control")
    elseif reading.error == "bad-output" then
        row.state, row.text = "attention", "pods-control doesn't answer. Update it or reconnect the AirPods."
        row.copy = "brew upgrade raulgg/tap/pods-control"
    end
    return row
end

local function idevicesRow(ctx): Row
    local row: Row = {
        key = "mullion-helper",
        title = "iPhone, iPad & Apple Watch",
        symbol = "iphone",
        state = "checking",
        text = "Looking for mullion-helper.",
    }
    local reading = vars.read(ctx, "mullion.idevices")
    if not reading then
        return row
    end
    if reading.error == "not-installed" then
        row.state, row.text =
            "missing", "Shows device batteries, and workspace keys while holding Hyper. Needs mullion-helper."
        row.copy = tapped("olujicz/tap/mullion-helper")
    elseif reading.error == "unsigned" then
        row.state, row.text =
            "attention", "This mullion-helper isn't signed by Mullion, so it isn't used. Reinstall it."
        row.copy = "brew reinstall olujicz/tap/mullion-helper"
    elseif reading.error == "broken" then
        row.state, row.text = "attention", "mullion-helper is missing part of its install. Reinstall it."
        row.copy = "brew reinstall olujicz/tap/mullion-helper"
    elseif reading.error == "outdated" then
        row.state, row.text = "attention", "mullion-helper is too old or doesn't answer. Update it."
        row.copy = "brew upgrade olujicz/tap/mullion-helper"
    elseif reading.error == "no-library" then
        row.state, row.text = "attention", "mullion-helper can't load libimobiledevice. Install it."
        row.copy = "brew install libimobiledevice"
    elseif reading.untrusted then
        row.state = "attention"
        row.text = "Unlock the iPhone or iPad, reconnect its cable and tap Trust."
    elseif #(reading.devices or {}) > 0 then
        row.state, row.text = "ready", "Shown in Batteries. Hold Hyper to show workspace keys on the bar."
    else
        row.state, row.text = "ready", "Connect an iPhone or iPad by USB once and tap Trust."
    end
    return row
end

local function logitechRow(ctx): Row
    local row: Row = {
        key = "openlogi",
        title = "Logitech batteries",
        symbol = "computermouse",
        state = "checking",
        text = "Looking for OpenLogi.",
    }
    local reading = vars.read(ctx, "mullion.logitech")
    if not reading then
        return row
    end
    if reading.error == "not-installed" then
        row.state, row.text, row.copy = "missing", "Needs OpenLogi.", "brew install --cask openlogi"
    elseif reading.error == "not-running" then
        row.state, row.text, row.copy = "attention", "Open OpenLogi and keep it running.", "open -a OpenLogi"
    elseif #(reading.devices or {}) > 0 then
        row.state, row.text = "ready", "Shown in Batteries via OpenLogi."
    else
        row.state, row.text = "ready", "No Logitech device is reporting a battery."
    end
    return row
end

-- Only with a display macOS can't dim. displays: Control Center's rows
-- (controlCenter.brightnessDisplays), where `dimmerly` marks one Dimmerly
-- sets; OmniWM's own reading without them.
local function dimmerlyRow(ctx: any, displays: { any }?): Row?
    local brightness = ctx.data.brightness
    local connected: string? = nil
    for _, display in displays or (brightness and brightness.displays) or {} do
        local name = display.name or "this display"
        if display.available ~= true then
            local hint = if displays ~= nil
                then ". Install it, then connect it in Displays."
                else ". Connect or check it in Control Center > Displays."
            return {
                key = "dimmerly",
                title = "External display brightness",
                symbol = "sun.max",
                state = "optional",
                text = "Dimmerly can dim " .. name .. hint,
                url = DIMMERLY,
            }
        elseif display.dimmerly and not connected then
            connected = name
        end
    end
    if not connected then
        return nil
    end
    return {
        key = "dimmerly",
        title = "External display brightness",
        symbol = "sun.max",
        state = "ready",
        text = "Dimmerly controls " .. connected .. ".",
    }
end

-- The rows to show, in a fixed order, the helper first while it needs
-- approval. displays: see dimmerlyRow.
function extras.model(ctx: any, displays: { any }?): { Row }
    local rows: { Row } = {}
    local helper = menubar.helperState(ctx)
    if helper == "on" then
        local airpods = airpodsRow(ctx)
        if airpods then
            rows[#rows + 1] = airpods
        end
        rows[#rows + 1] = idevicesRow(ctx)
        rows[#rows + 1] = logitechRow(ctx)
    elseif helper == "off" then
        rows[#rows + 1] = {
            key = "helper",
            title = "Mullion helper",
            symbol = "puzzlepiece.extension",
            state = "attention",
            text = "Not on the bar. Add it in OmniWM Settings > Styles & Widgets > Bar.",
            run = "open-settings",
        }
    else
        rows[#rows + 1] = {
            key = "helper",
            title = "Mullion helper",
            symbol = "puzzlepiece.extension",
            state = "attention",
            run = "open-settings",
            text = (if helper == "stopped" then "Stopped. Approve it again" else "Approve it")
                .. " in OmniWM Settings > Network & Permissions > Programs.",
        }
    end
    local dimmerly = dimmerlyRow(ctx, displays)
    if dimmerly then
        rows[#rows + 1] = dimmerly
    end
    return rows
end

local STATES: { [string]: { label: string, color: string } } = table.freeze({
    ready = { label = "Ready", color = "success" },
    missing = { label = "Not installed", color = "secondaryForeground" },
    attention = { label = "Needs attention", color = "warning" },
    optional = { label = "Optional", color = "secondaryForeground" },
    checking = { label = "Checking…", color = "secondaryForeground" },
}) :: any

-- How long the button says Copied or Failed, in seconds.
local COPIED = 2

local function copy(state, row: Row)
    omniwm.clipboard.copy(row.copy :: string, function(result)
        if not result.ok then
            omniwm.log("mullion: could not copy the command: " .. tostring(result.error))
            state.extrasCopied = nil
            state.extrasCopyFailed = row.key
            service.rearm(state, "extrasCopyTimer", COPIED, function()
                if state.extrasCopyFailed == row.key then
                    state.extrasCopyFailed = nil
                end
            end)
            return
        end
        state.extrasCopyFailed = nil
        state.extrasCopied = row.key
        service.rearm(state, "extrasCopyTimer", COPIED, function()
            if state.extrasCopied == row.key then
                state.extrasCopied = nil
            end
        end)
    end)
end

-- Uniform compact width across Copy, Download and Settings… so the text
-- column aligns cleanly across rows.
local ACTION_W = 80

-- The row's button and its width, or nil when there is nothing to press.
local function button(ctx, row: Row): (Element?, number)
    local label, onClick, help, glyph, ink
    local fill = glass.FILL.strong
    if row.copy then
        local copied = ctx.state.extrasCopied == row.key
        local failed = ctx.state.extrasCopyFailed == row.key
        if copied then
            label, glyph, help = "Copied", "checkmark", "Copied for Terminal"
            fill, ink = "accent/0.18", "accent"
        elseif failed then
            label, help = "Failed", "Could not copy command"
            fill, ink = "error/0.18", glass.statusText(ctx, "error")
        else
            label, help = "Copy", "Copy for Terminal: " .. row.copy
        end
        onClick = function(next)
            copy(next.state, row)
        end
    elseif row.url then
        local url = row.url
        label, help = "Download", "Open download page in browser"
        onClick = function()
            omniwm.open(url)
        end
    elseif row.run then
        label, onClick, help = "Settings…", row.run, "Open OmniWM Settings"
    else
        return nil, 0
    end
    local content: { [any]: any } = {
        key = "extras-action-" .. row.key,
        w = ACTION_W,
        h = 24,
        gap = 4,
        radius = 12,
        fill = fill,
        onClick = onClick,
        help = help,
        ui.box { grow = 1, h = 1 },
    }
    if glyph then
        content[#content + 1] = look.glyph { name = glyph, size = 10, weight = "bold", color = ink }
    end
    content[#content + 1] = look.text {
        text = label,
        size = 12,
        weight = "medium",
        color = ink,
        maxWidth = ACTION_W - (if glyph then 24 else 12),
    }
    content[#content + 1] = ui.box { grow = 1, h = 1 }
    return ui.row(look.pressable(glass.raised(content), glass.PRESS_BUTTON)), ACTION_W
end

-- The 26 pt badge and the 10 pt gap beside it (rowView has no pad).
local BADGE_ROOM = 36

local function badgeView(ctx, row: Row): Element
    if row.state == "attention" then
        return glass.badge(
            true,
            look.glyph {
                name = row.symbol,
                size = 13,
                w = 15,
                h = 15,
                color = look.statusInk("warning", ctx),
                animate = glass.GENTLE,
            },
            look.statusFill("warning", "alert", ctx)
        )
    end
    return look.badge(ctx, row.symbol, row.state == "ready")
end

local function rowView(ctx, row: Row, width: number): Element
    local action, actionW = button(ctx, row)
    local room = width - BADGE_ROOM - (if action then actionW + 10 else 0)
    local state = STATES[row.state]
    local help = if glass.textWidth(ctx, row.title, 13, "medium") > room then row.title else nil
    -- Top-aligned: the badge and button stay level with the title when the
    -- description wraps.
    local view: { [any]: any } = {
        key = "extras-" .. row.key,
        w = width,
        gap = 10,
        help = help,
        center = false,
        badgeView(ctx, row),
        ui.column {
            gap = 1,
            grow = 1,
            center = false,
            look.rowTitle { text = row.title, maxWidth = room },
            look.text {
                text = state.label,
                size = 11,
                weight = "medium",
                color = glass.statusText(ctx, state.color),
                maxWidth = room,
            },
            look.caption { text = row.text, maxWidth = room, lines = 4 },
        },
    }
    if action then
        view[#view + 1] = action
    end
    return ui.row(view)
end

-- Adds everything under the title to `props`, `width` wide.
local function addRows(ctx, props: { [any]: any }, width: number, displays: { any }?)
    local rows = extras.model(ctx, displays)
    local copies = false
    for _, row in rows do
        props[#props + 1] = rowView(ctx, row, width)
        copies = copies or row.copy ~= nil
    end
    if copies then
        props[#props + 1] = look.caption {
            text = "Paste a copied command in Terminal. Status updates within a minute.",
            maxWidth = width,
            lines = 2,
        }
    end
    local guide = footer.row("Setup Guide…", function()
        omniwm.open(GUIDE)
    end, width)
    guide.help = "Open setup guide in browser"
    props[#props + 1] = guide
end

-- The list without a title, for Control Center's detail, with its displays
-- (see dimmerlyRow).
function extras.content(ctx: Context, width: number, displays: { any }): Element
    local props: { [any]: any } = { w = width, gap = 10, center = false }
    addRows(ctx, props, width, displays)
    return ui.column(props)
end

function extras.panel(ctx: Context)
    local width = look.panelWidth("extras")
    local props: { [any]: any } = {
        w = look.panelOuter(width),
        gap = 10,
        scroll = true,
        look.panelTitle("Extras", width),
        look.divider(ctx, width),
    }
    addRows(ctx, props, width)
    return look.panel(ctx, props)
end

return table.freeze(extras)
