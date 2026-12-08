-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Whether a tile that repeats a macOS menu bar item shows. Each tile has a
-- "show" option, "auto", "always" or "never" (widgets/<tile>/settings.luau;
-- for OmniWM's own widgets a settings-only folder adds it). The helper
-- component (widgets/helper) publishes what the menu bar shows as the shell
-- value "mullion.menubar" (widgets cannot read a component's provider). "auto" shows the tile only while the menu bar does
-- not show the item: it hides itself, the item is turned off, or OmniWM's
-- Hidden Bar conceals it. With no reading (the helper not approved, or not
-- on the bar) every tile shows, so a hidden menu bar never takes Wi-Fi,
-- Bluetooth or power away. Once the helper stops (taken off the bar) it
-- publishes "off" and every tile shows too; a reading older than STALE
-- seconds counts as off, in case the helper died without saying so (it
-- republishes once a minute).

local util = require("./util")
local vars = require("./vars")

local menubar = {}

-- Defaults, as in each tile's settings.luau (tests/power.test.luau checks
-- that they match). Keys name the tiles, not the widgets.
local DEFAULTS = table.freeze({
    clock = "always", notifications = "auto", wifi = "auto", bluetooth = "auto", controlCenter = "auto",
    omniwm = "auto", tray = "auto", power = "auto",
})

-- Names a Hidden Bar item may have for a tile's menu bar item.
local CONCEALED = table.freeze({
    wifi = { "wi-fi", "wifi" },
    bluetooth = { "bluetooth" },
})

local function concealed(ctx, key: string): boolean
    local names = CONCEALED[key]
    local hidden = ctx.data.hiddenBar
    if not names or not hidden or not hidden.enabled then
        return false
    end
    for _, item in hidden.items do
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

-- Whether the tile for `key` shows on this bar; `ctx` is the tile's own.
function menubar.shows(ctx, key: string): boolean
    local mode = util.setting(ctx, "show", "")
    if mode ~= "auto" and mode ~= "always" and mode ~= "never" then
        mode = DEFAULTS[key] or "always"
    end
    if mode ~= "auto" then
        return mode == "always"
    end
    local menu = reading(ctx)
    if not menu or menu.off == true then
        return true
    end
    if menu.autohide == true then
        return true
    end
    local items = if type(menu.items) == "table" then menu.items else {}
    return items[key] == false or concealed(ctx, key)
end

menubar.DEFAULTS = DEFAULTS

return table.freeze(menubar)
