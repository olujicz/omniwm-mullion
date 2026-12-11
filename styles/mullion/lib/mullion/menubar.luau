--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Whether a tile that repeats a macOS menu bar item shows. The helper
-- component (widgets/helper) holds a choice per tile, "auto", "always" or
-- "never", and its provider publishes them, with what the menu bar shows, as
-- the shell value "mullion.menubar" (widgets cannot read a component's
-- options or provider). "auto" shows the tile only while the menu bar does
-- not show the item: it hides itself, the item is turned off, or OmniWM's
-- Hidden Bar conceals it. With no reading (the helper not approved, or not
-- on the bar) every tile shows, so a hidden menu bar never takes Wi-Fi,
-- Bluetooth or power away. Once the helper stops (taken off the bar) it
-- publishes "off" and every tile shows too; a reading older than STALE
-- seconds counts as off, in case the helper died without saying so (it
-- republishes once a minute). That age is judged when the tile draws, so a
-- hidden tile whose own data stays still can wait for its next redraw.

local vars = require("./vars")

local menubar = {}

-- Defaults, as in widgets/helper/component.manifest.luau (tests/power.test.luau
-- checks that they match).
local DEFAULTS: { [string]: string } = table.freeze({
    clock = "always", notifications = "auto", wifi = "auto", bluetooth = "auto", controlCenter = "auto",
    omniwm = "auto", tray = "auto", power = "auto", systemStats = "auto",
}) :: any

-- Names a Hidden Bar item may have for a tile's menu bar item.
local CONCEALED: { [string]: { string } } = table.freeze({
    wifi = { "wi-fi", "wifi" },
    bluetooth = { "bluetooth" },
}) :: any

local function concealed(ctx, key: string): boolean
    -- Hidden Bar is read only for the tiles it can hide, and its items only
    -- while it is on, so other tiles do not redraw on its changes.
    local names = CONCEALED[key]
    if not names or ctx.select("hiddenBar", "enabled") ~= true then
        return false
    end
    for _, item in ctx.select("hiddenBar", "items") or {} do
        local name = string.lower(item.name)
        for _, wanted in names do
            if string.find(name, wanted, 1, true) then
                return true
            end
        end
    end
    return false
end

local STALE = 150

local function reading(ctx)
    local value, old = vars.read(ctx, "mullion.menubar", STALE)
    return if old then { off = true } else value
end

local function chosen(menu: any, key: string): string
    local modes: { [string]: any } = if type(menu.modes) == "table" then menu.modes else {}
    local mode = modes[key]
    if mode ~= "auto" and mode ~= "always" and mode ~= "never" then
        mode = DEFAULTS[key] or "always"
    end
    return mode
end

-- The mode chosen for `key` (a helper option name): "auto", "always" or
-- "never", its default without a fresh reading. For a tile that repeats no
-- menu bar item (systemStats), where "auto" means the style's own choice.
function menubar.mode(ctx, key: string): string
    local menu = reading(ctx)
    if not menu or menu.off == true then
        return DEFAULTS[key] or "always"
    end
    return chosen(menu, key)
end

-- Whether the tile for `key` (a helper option name) shows on this bar.
function menubar.shows(ctx, key: string): boolean
    local menu = reading(ctx)
    if not menu or menu.off == true then
        return true
    end
    local mode = chosen(menu, key)
    if mode ~= "auto" then
        return mode == "always"
    end
    if menu.autohide == true then
        return true
    end
    local items = if type(menu.items) == "table" then menu.items else {}
    return items[key] == false or concealed(ctx, key)
end

menubar.DEFAULTS = DEFAULTS

return table.freeze(menubar)
