--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Whether a tile that repeats a macOS menu bar item shows: not while the
-- menu bar shows that item, so no icon shows twice. The item is gone when the
-- menu bar hides itself, the item is turned off, or OmniWM's Hidden Bar
-- conceals it. The tile's own option stepAside, off, keeps it on the bar all
-- the same. The clock and Control Center don't ask: macOS always draws its
-- own, which cannot be turned off, so they would never show beside a visible
-- menu bar. To take a tile away, remove it from the bar.
--
-- The helper (widgets/mullion-helper) publishes what the menu bar shows as the shell
-- value "mullion.menubar" (widgets cannot read a component's provider). With
-- no reading (the helper not approved, or not
-- on the bar) every tile shows, so a hidden menu bar never takes Wi-Fi,
-- Bluetooth or power away. Once the helper stops (taken off the bar) it
-- publishes "off" and every tile shows too; a reading older than STALE
-- seconds counts as off, in case the helper died without saying so (it
-- sends an unchanged reading again every 2 minutes). That age is judged when the tile draws, so a
-- hidden tile whose own data stays still can wait for its next redraw.

local vars = require("./vars")

local menubar = {}

-- Tiles that repeat what another tile's menu bar item opens: a right-click on
-- OmniWM's icon shows the hidden items.
local ITEM: { [string]: string } = table.freeze({ tray = "omniwm" }) :: any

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

-- Whether the macOS menu bar shows the item for `key` right now. False
-- with no fresh reading (the helper not approved, stopped or off), while the
-- menu bar hides itself, while the item is off, and while Hidden Bar
-- conceals it. The System capsule's Wi-Fi and Bluetooth tiles, on "show",
-- go behind its More chevron while this is true.
function menubar.inMenuBar(ctx, key: string): boolean
    local menu = reading(ctx)
    if not menu or menu.off == true or menu.autohide == true then
        return false
    end
    local items = if type(menu.items) == "table" then menu.items else {}
    return items[ITEM[key] or key] ~= false and not concealed(ctx, key)
end

-- Whether the tile for `key` shows on this bar: called by its widget, whose
-- own settings hold stepAside.
function menubar.shows(ctx, key: string): boolean
    return ctx.select("settings", "stepAside") == false or not menubar.inMenuBar(ctx, key)
end

-- Whether the helper runs, for the Live Activity's orb: "missing" (no
-- reading: not approved or not on the bar), "stopped" (a reading older than
-- STALE that did not say "off"), "off" (it said so, however long ago) or "on".
function menubar.helperState(ctx): "missing" | "stopped" | "off" | "on"
    local value = vars.read(ctx, "mullion.menubar", nil)
    if not value then
        return "missing"
    end
    if value.off == true then
        return "off"
    end
    local _, old = vars.read(ctx, "mullion.menubar", STALE)
    return if old then "stopped" else "on"
end

return table.freeze(menubar)
