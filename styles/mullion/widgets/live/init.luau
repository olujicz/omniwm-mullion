-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Vertical Live Activity capsule (center lane, iPhone Duo Dynamic Island
-- model): invisible at rest so the bar keeps calm negative space between
-- Workspaces and System/Clock. Morphs in only while a live activity or alert
-- is active: window/keyboard mode, high CPU/temperature/disk, memory pressure,
-- upcoming meeting, Wi-Fi outage (when Wi-Fi isn't shown in the System
-- capsule), Keep Awake, Secure Input, or Now Playing.
-- Settings (widgets/live/settings.luau): cpuAlert, temperatureAlert, diskAlert,
-- memoryAlert, meetingMinutes, wifiAlert, keepAwake, secureInput.

local look = require("../lib/look")
local media = require("../lib/media")
local menubar = require("../lib/mullion/menubar")
local util = require("../lib/mullion/util")

-- No declared interval: reading the sampled stats already refreshes every
-- 2 s, and with the alerts off a declared one would wake every 2 s for a
-- clock that changes once a minute.

local ALERTS = {
    { key = "cpu", option = "cpuAlert", symbol = "cpu", show = 70, margin = 20, hot = 90, unit = "%", label = "CPU" },
    { key = "thermal", option = "temperatureAlert", symbol = "thermometer.medium", show = 95, margin = 7, hot = 100,
      unit = "°", label = "CPU temperature" },
    { key = "disk", option = "diskAlert", symbol = "internaldrive", show = 90, margin = 3, hot = 97, unit = "%",
      label = "Disk" },
}

local SOON = 15
local SOON_HOT = 5
local LATE = 5

local setting = util.setting

local function slot(size: number, child, props)
    return look.tile(size, child, look.presence(props or {}))
end

local function captioned(ctx, size: number, glyph: number, symbol: string, text: string?, color: string?, props)
    return look.captionedTile(ctx, size, glyph, symbol, text, color, look.presence(props))
end

local function alertValue(ctx, key: string): number?
    if key == "thermal" then
        return ctx.select("thermal", "cpu")
    end
    return ctx.data[key]
end

local function nextMeeting(ctx)
    local soon = setting(ctx, "meetingMinutes", SOON)
    if soon <= 0 then
        return nil
    end
    local data = ctx.data.calendar
    if not data or data.access ~= "full" then
        return nil
    end
    -- os.time(), not ctx.data.seconds: ctx.data.clock redraws once a minute.
    local _ = ctx.data.clock
    local now = os.time()
    for _, event in data.events do
        if not event.allDay and event.start - now <= soon * 60 and now - event.start < LATE * 60
            and event["end"] > now then
            return event
        end
    end
    return nil
end

local function addAlerts(ctx, items, size: number, glyph: number)
    local shown = ctx.state.shownAlerts
    if not shown then
        shown = {}
        ctx.state.shownAlerts = shown
    end
    for _, alert in ALERTS do
        local show = setting(ctx, alert.option, alert.show)
        local value = if show > 0 then alertValue(ctx, alert.key) else nil
        if show <= 0 then
            shown[alert.key] = nil
        elseif value then
            shown[alert.key] = if shown[alert.key] then value >= show - alert.margin else value >= show
        end
        if shown[alert.key] and value then
            local color = if value >= math.max(alert.hot, show) then "error" else "warning"
            local text = if alert.unit == "%" then ctx.format.percent(value / 100)
                else ctx.format.number(math.round(value), 0) .. alert.unit
            items[#items + 1] = captioned(ctx, size, glyph, alert.symbol, text, color,
                { key = alert.key, fill = color .. "/0.14", onClick = "toggle-system-stats",
                  help = omniwm.l10n(alert.label) .. " " .. text })
        end
    end

    local pressure = setting(ctx, "memoryAlert", true) and ctx.select("system", "memory", "pressure")
    if pressure == "warning" or pressure == "critical" then
        local used = ctx.data.memory
        local text = if used then ctx.format.percent(used / 100) else "!"
        local color = if pressure == "critical" then "error" else "warning"
        items[#items + 1] = captioned(ctx, size, glyph, "memorychip", text, color,
            { key = "memory", fill = color .. "/0.14", onClick = "toggle-system-stats",
              help = omniwm.l10n("Memory pressure: %@", omniwm.l10n(if pressure == "critical" then "Critical" else "Warning")) })
    end

    local event = nextMeeting(ctx)
    if event then
        local minutes = math.ceil((event.start - os.time()) / 60)
        local text = if minutes <= 0 then omniwm.l10n("now") else omniwm.l10n("%lldm", minutes)
        local hot = minutes <= SOON_HOT
        items[#items + 1] = captioned(ctx, size, glyph, "calendar", text, if hot then "warning" else nil,
            { key = "meeting", fill = if hot then "warning/0.14" else nil, onClick = "calendar open " .. event.id,
              help = event.title .. " · " .. event.time .. (if event.location then " · " .. event.location else "") })
    end

    if ctx.select("calendar", "access") == "notDetermined" then
        items[#items + 1] = slot(size, look.barGlyph(ctx, { name = "calendar.badge.plus", size = glyph, color = "accent" }),
            { key = "calendar-access", onClick = "calendar authorize", help = omniwm.l10n("Allow calendar access for meeting reminders") })
    end
end

local function addLiveStatus(ctx, items, size: number, glyph: number)
    -- Skip the Wi-Fi outage alert when the System capsule already shows Wi-Fi.
    if setting(ctx, "wifiAlert", true) and not menubar.shows(ctx, "wifi") then
        local power = ctx.select("wifi", "power")
        if power ~= nil and (not power or not ctx.select("wifi", "connected")) then
            local link = ctx.select("connection", "kind")
            if link == nil or link == "wifi" or link == "none" then
                items[#items + 1] = slot(size, look.barGlyph(ctx, { name = "wifi.slash", size = glyph, color = look.controlTint }),
                    { key = "wifi", onClick = "wifi settings",
                      help = if power then omniwm.l10n("Wi-Fi not connected") else omniwm.l10n("Wi-Fi is off") })
            end
        end
    end

    if setting(ctx, "keepAwake", true) and ctx.select("awake", "on") == true then
        items[#items + 1] = slot(size, look.barGlyph(ctx, { name = "cup.and.saucer.fill", size = glyph, color = "warning" }),
            { key = "awake", help = omniwm.l10n("Keep Awake is on") })
    end

    if setting(ctx, "secureInput", true) and ctx.select("bar", "style", "secureInput") then
        items[#items + 1] = slot(size, look.barGlyph(ctx, { name = "lock.shield.fill", size = glyph, color = "warning" }),
            { key = "secure-input", onClick = "shell menu",
              help = omniwm.l10n("Secure Input is on: Option shortcuts are paused") })
    end
end

local function addMedia(ctx, items, size: number)
    local playing = media.state(ctx)
    if not playing then
        return
    end
    local artwork = ctx.select("media", "artwork")
    local cover = size - 4
    local opacity = if playing.playing then 1 else 0.65
    local art = if artwork
        then ui.image{ image = artwork, w = cover, h = cover, radius = 10,
            opacity = opacity, animate = 0.2 }
        else ui.stack{ w = cover, h = cover, radius = 10, fill = "foreground/0.06",
            opacity = opacity, animate = 0.2,
            ui.icon{ app = ctx.select("media", "bundle"), w = cover * 0.7, h = cover * 0.7, placeholder = "music.note" } }
    items[#items + 1] = ui.stack(look.presence(look.pressable({ key = "media", w = size, h = size,
        radius = size / 2, hover = look.controlHover,
        onClick = ui.popout, popout = true,
        onRightClick = playing.toggle, help = playing.help,
        ui.stack{ w = cover, h = cover, art,
            ui.stack{ align = "bottomTrailing", dx = 0, dy = 0, w = 14, h = 14, radius = 7,
                fill = "background/0.85", shadow = "#00000040", shadowRadius = 2,
                pulse = look.bounce(if playing.playing then "play" else "pause"),
                ui.symbol{ name = if playing.playing then "play.fill" else "pause.fill",
                    size = 7, dx = if playing.playing then 0.5 else 0, color = "foreground" } } } })))
end

function render(ctx)
    if not ctx.select("bar", "style", "vertical") then
        return ui.box{ w = 0, h = 0 }
    end
    local size = look.pillWidth(ctx)
    local glyph = look.controlGlyph * look.scale(ctx)
    local items = { gap = 4, center = true }

    local chip = look.modeChip({ keyboardMode = ctx.select("bar", "style", "keyboardMode") }, size)
    if chip then
        items[#items + 1] = chip
    end

    addAlerts(ctx, items, size, glyph)
    addLiveStatus(ctx, items, size, glyph)
    local statusCount = #items

    addMedia(ctx, items, size)

    if statusCount > 0 and #items > statusCount then
        table.insert(items, statusCount + 1,
            ui.stack{ key = "live-divider", w = size, h = 5, decorative = true,
                ui.box{ w = math.max(12, size - 12), h = look.hairlineFor(ctx), fill = look.separator,
                    decorative = true } })
    end

    if #items == 0 then
        return ui.box{ w = 0, h = 0 }
    end
    -- A lone single-symbol Live Activity (window mode, Keep Awake, Secure
    -- Input, Wi-Fi alert) renders as a true circular macOS 27 glass orb
    -- (size x size inner) instead of a squashed oval.
    if #items == 1 and type(items[1]) == "table" and items[1].h == look.tileHeight(size) then
        items[1].h = size
        items[1].radius = size / 2
    end
    return look.pill(items, ctx)
end

function popout(ctx)
    return look.mediaPanel(ctx, media.model(ctx))
end
