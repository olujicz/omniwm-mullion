--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Consolidated menu-bar utilities capsule: groups menu-bar-fallback tiles
-- (Hidden Bar tray, Control Center, Notifications, Power) into one calm Liquid
-- Glass capsule when the macOS menu bar auto-hides, keeping trailing capsules
-- compact (~3 groups total) instead of spawning four separate floating pills.
-- Invisible while the macOS menu bar shows all of them (lib/mullion/menubar).
-- Settings (settings.luau): trayCount, lock, sleep, logout, restart, shutdown.

local look = require("../lib/look")
local menubar = require("../lib/mullion/menubar")
local powerMenu = require("../lib/mullion/power-menu")
local util = require("../lib/mullion/util")

local setting, slot, captioned = util.setting, util.slot, util.captioned

local function visibleNotificationCount(value: Notifications?): number
    if not value or not value.items then
        return 0
    end
    local dispatched = value.dispatched
    if not dispatched or #dispatched == 0 then
        return #value.items
    end
    local hidden: { [string]: boolean } = {}
    for _, id in dispatched do
        hidden[string.lower(id)] = true
    end
    local count = 0
    for _, item in value.items do
        if not hidden[string.lower(item.id)] then
            count += 1
        end
    end
    return count
end

local function notificationIssue(value: Notifications?): boolean
    if not value then
        return false
    end
    return value.state == "accessDenied" or value.state == "unavailable"
        or value.state == "queryError" or value.state == "malformed"
end

function render(ctx: Context)
    local size = look.pillWidth(ctx)
    local glyph = look.controlGlyph * look.scale(ctx)
    local items: { [any]: any } = { gap = 2, center = true }

    if menubar.shows(ctx, "tray") then
        local hidden = ctx.data.hiddenBar
        if hidden and hidden.available and hidden.enabled then
            local count = if setting(ctx, "trayCount", true) and #hidden.items > 0
                then tostring(#hidden.items) else nil
            items[#items + 1] = captioned(ctx, size, glyph, "menubar.arrow.up.rectangle", count, nil, {
                key = "tray",
                onClick = "hidden-bar panel",
                help = "Hidden menu bar items",
            })
        end
    end

    if menubar.shows(ctx, "controlCenter") then
        items[#items + 1] = slot(size,
            look.barGlyph(ctx, { name = "switch.2", size = glyph * look.captionlessGlyph, color = look.controlTint }),
            { key = "control-center", onClick = "shell toggle control-center", help = "Control Center" }, ctx)
    end

    if menubar.shows(ctx, "notifications") then
        local value = ctx.data.notifications
        local count = visibleNotificationCount(value)
        local native = setting(ctx, "nativeNotifications", false)
        local issue = notificationIssue(value) and not (native and value ~= nil and value.state == "accessDenied")
        local text = if count > 99 then "99+" elseif count > 0 then tostring(count) else nil
        items[#items + 1] = captioned(ctx, size, glyph, if issue then "bell.badge" else "bell", text, nil, {
            key = "notifications",
            onClick = if native then "notifications center" else "shell toggle notifications",
            onRightClick = if native then "shell toggle notifications" else "notifications center",
            help = if count > 0 then string.format("Notifications (%d)", count) else "Notifications",
        })
    end

    if menubar.shows(ctx, "power") then
        items[#items + 1] = slot(size,
            look.barGlyph(ctx, { name = "power", size = glyph * look.captionlessGlyph, weight = "semibold", color = look.controlTint }),
            { key = "power", onClick = ui.popout, popout = true, help = "Power" }, ctx)
    end

    if #items == 0 then
        return ui.box{ w = 0, h = 0 }
    end
    util.loneOrb(items, size)
    return look.pill(items, ctx)
end

function popout(ctx: Context)
    return powerMenu.panel(look, ctx)
end
