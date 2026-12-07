-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Whether a tile that repeats a macOS menu bar item shows. The helper
-- component (widgets/helper) holds a choice per tile, "auto", "always" or
-- "never", and its provider publishes them, with what the menu bar shows, as
-- the shell value "mullion.menubar" (widgets cannot read a component's
-- options or provider). "auto" shows the tile only while the menu bar does
-- not show the item: it hides itself, the item is turned off, or OmniWM's
-- Hidden Bar conceals it. With no reading yet (the helper not approved) the
-- defaults apply and the menu bar counts as showing everything. Once the
-- helper stops (taken off the bar) it publishes "off" and every tile shows;
-- a reading older than STALE seconds counts as off too, in case the helper
-- died without saying so (it republishes once a minute).

local menubar = {}

-- Defaults, as in widgets/helper/component.manifest.luau.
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
    local text = (ctx.data.vars or {})["mullion.menubar"]
    if not text then
        return nil
    end
    local ok, value = pcall(json.decode, text)
    if not ok or type(value) ~= "table" then
        return nil
    end
    if type(value.at) == "number" and ctx.data.seconds - value.at > STALE then
        return { off = true }
    end
    return value
end

-- Whether the tile for `key` (a helper option name) shows on this bar.
function menubar.shows(ctx, key: string): boolean
    local menu = reading(ctx)
    if menu and menu.off == true then
        return true
    end
    local modes = if menu and type(menu.modes) == "table" then menu.modes else {}
    local mode = modes[key]
    if mode ~= "auto" and mode ~= "always" and mode ~= "never" then
        mode = DEFAULTS[key] or "always"
    end
    if mode ~= "auto" then
        return mode == "always"
    end
    if not menu then
        return false
    end
    if menu.autohide == true then
        return true
    end
    local items = if type(menu.items) == "table" then menu.items else {}
    return items[key] == false or concealed(ctx, key)
end

return table.freeze(menubar)
