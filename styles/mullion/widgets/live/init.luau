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

local setting, slot, captioned = util.setting, util.slot, util.captioned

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
            { key = "calendar-access", h = size, onClick = "calendar authorize", help = omniwm.l10n("Allow calendar access for meeting reminders") })
    end
end

local function addLiveStatus(ctx, items, size: number, glyph: number)
    -- Skip the Wi-Fi outage alert when the System capsule already shows Wi-Fi.
    if setting(ctx, "wifiAlert", true) and not menubar.shows(ctx, "wifi") then
        local power = ctx.select("wifi", "power")
        if power ~= nil and (not power or not ctx.select("wifi", "connected")) then
            local link = ctx.select("connection", "kind")
            if link == nil or link == "wifi" or link == "none" then
                items[#items + 1] = slot(size, look.barGlyph(ctx, { name = "wifi.slash", size = glyph, color = "warning" }),
                    { key = "wifi", h = size, fill = "warning/0.14", onClick = "wifi settings",
                      help = if power then omniwm.l10n("Wi-Fi not connected") else omniwm.l10n("Wi-Fi is off") })
            end
        end
    end

    if setting(ctx, "keepAwake", true) and ctx.select("awake", "on") == true then
        items[#items + 1] = slot(size, look.barGlyph(ctx, { name = "cup.and.saucer.fill", size = glyph, color = "warning" }),
            { key = "awake", h = size, fill = "warning/0.14", help = omniwm.l10n("Keep Awake is on") })
    end

    if setting(ctx, "secureInput", true) and ctx.select("bar", "style", "secureInput") then
        items[#items + 1] = slot(size, look.barGlyph(ctx, { name = "lock.shield.fill", size = glyph, color = "warning" }),
            { key = "secure-input", h = size, fill = "warning/0.14", onClick = "shell menu",
              help = omniwm.l10n("Secure Input is on: Option shortcuts are paused") })
    end
end

local MEDIA_DROP_GRACE = 0.85
local MEDIA_ART_GRACE = 1.2
local MEDIA_PAUSE_GRACE = 0.75
local MEDIA_PAUSE_DEBOUNCE = 0.25
local MEDIA_SWITCH_WINDOW = 0.9
local ART_FADE = 0.24
local ART_PRESENCE = table.freeze({ opacity = 0, animate = ART_FADE })

local function cancelTimer(state, key: string)
    local handle = state[key]
    if handle then
        handle:cancel()
        state[key] = nil
    end
end

-- Stabilizes macOS MediaRemote hiccups during song switches:
-- * holds the tile across brief empty-title gaps so the center capsule does
--   not slide off-screen and back in between tracks;
-- * holds the previous cover for the same app while new artwork downloads so
--   the orb crossfades directly Cover A -> Cover B without flashing the app icon;
-- * holds playing=true briefly during a track switch so buffering does not
--   flicker or double-bounce the play/pause badge (manual pause stays instant).
local function stabilizedMedia(ctx)
    local state = ctx.state
    local raw = media.state(ctx)
    if not raw then
        local cached = state.mediaLast
        if not cached then
            return nil
        end
        state.mediaSwitching = true
        if not state.mediaDropTimer then
            state.mediaDropTimer = omniwm.after(MEDIA_DROP_GRACE, function()
                state.mediaDropTimer = nil
                cancelTimer(state, "mediaArtTimer")
                cancelTimer(state, "mediaPauseTimer")
                cancelTimer(state, "mediaSwitchTimer")
                state.mediaLast = nil
                state.mediaTrack = nil
                state.mediaArt = nil
                state.mediaArtBundle = nil
                state.mediaSwitching = false
                state.mediaHoldPlaying = false
                state.mediaManualPause = false
                state.mediaPauseExpired = false
            end)
        end
        return cached
    end

    cancelTimer(state, "mediaDropTimer")
    local bundle = ctx.select("media", "bundle")
    local rawArtwork = ctx.select("media", "artwork")
    local trackId = raw.title .. "\0" .. (raw.artist or "")

    if state.mediaTrack ~= nil and state.mediaTrack ~= trackId then
        state.mediaTrack = trackId
        state.mediaSwitching = true
        cancelTimer(state, "mediaSwitchTimer")
        state.mediaSwitchTimer = omniwm.after(MEDIA_SWITCH_WINDOW, function()
            state.mediaSwitchTimer = nil
            state.mediaSwitching = false
        end)
    elseif state.mediaTrack == nil then
        state.mediaTrack = trackId
    end

    local effectiveArtwork: string?
    if rawArtwork then
        cancelTimer(state, "mediaArtTimer")
        effectiveArtwork = rawArtwork
        state.mediaArt = rawArtwork
        state.mediaArtBundle = bundle
    elseif state.mediaArt ~= nil and state.mediaArtBundle == bundle then
        effectiveArtwork = state.mediaArt
        if not state.mediaArtTimer then
            state.mediaArtTimer = omniwm.after(MEDIA_ART_GRACE, function()
                state.mediaArtTimer = nil
                state.mediaArt = nil
                state.mediaArtBundle = nil
            end)
        end
    else
        cancelTimer(state, "mediaArtTimer")
        effectiveArtwork = nil
        state.mediaArt = nil
        state.mediaArtBundle = nil
    end

    local effectivePlaying: boolean
    if raw.playing then
        cancelTimer(state, "mediaPauseTimer")
        state.mediaHoldPlaying = false
        state.mediaManualPause = false
        state.mediaPauseExpired = false
        effectivePlaying = true
    elseif state.mediaManualPause or state.mediaPauseExpired then
        cancelTimer(state, "mediaPauseTimer")
        state.mediaHoldPlaying = false
        effectivePlaying = false
    elseif state.mediaLast and state.mediaLast.playing then
        -- Hold playing=true across brief unsolicited pauses (players often flip
        -- playing=false right before updating title/artwork on song switch).
        -- Manual right-click pause bypasses this immediately.
        local grace = if state.mediaSwitching or state.mediaHoldPlaying
            then MEDIA_PAUSE_GRACE else MEDIA_PAUSE_DEBOUNCE
        effectivePlaying = true
        state.mediaHoldPlaying = true
        if not state.mediaPauseTimer then
            state.mediaPauseTimer = omniwm.after(grace, function()
                state.mediaPauseTimer = nil
                state.mediaHoldPlaying = false
                state.mediaSwitching = false
                state.mediaPauseExpired = true
            end)
        end
    else
        cancelTimer(state, "mediaPauseTimer")
        state.mediaHoldPlaying = false
        effectivePlaying = false
    end

    local resolved = {
        title = raw.title,
        artist = raw.artist,
        playing = effectivePlaying,
        toggle = raw.toggle,
        help = raw.help,
        bundle = bundle,
        artwork = effectiveArtwork,
    }
    state.mediaLast = resolved
    return resolved
end

local function addMedia(ctx, items, size: number)
    local playing = stabilizedMedia(ctx)
    if not playing then
        return
    end
    local cover = size - 4
    local artRadius = cover / 2
    local opacity = if playing.playing then 1 else 0.65
    -- Keep one stable ui.image slot instead of re-keying per cover: OmniShell
    -- runs a single native CATransition(.fade) directly from old cover to new
    -- cover with no exiting/entering double motion.
    local artStack: { [any]: any } = {
        key = "media-art-frame",
        w = cover,
        h = cover,
        radius = artRadius,
        opacity = opacity,
        animate = look.gentle,
        ui.stack{ key = "media-art-fallback", w = cover, h = cover, radius = artRadius, fill = "foreground/0.06",
            ui.icon{ app = playing.bundle, w = cover * 0.68, h = cover * 0.68, placeholder = "music.note" } },
    }
    if playing.artwork then
        artStack[#artStack + 1] = ui.image{ key = "media-art", image = playing.artwork,
            w = cover, h = cover, radius = artRadius,
            animate = ART_FADE, appear = ART_PRESENCE, exit = ART_PRESENCE,
            pulse = { key = "art-breath:" .. playing.artwork, duration = 0.26, scale = { 0, -0.04, 0 } } }
    end
    local artFrame = ui.stack(artStack)
    items[#items + 1] = ui.stack(look.presence(look.pressable({ key = "media", w = size, h = size,
        radius = size / 2, hover = look.controlHover,
        onClick = ui.popout, popout = true,
        onRightClick = function(next)
            if playing.playing then
                next.state.mediaManualPause = true
            end
            omniwm.run(playing.toggle)
        end,
        help = playing.help,
        ui.stack{ w = cover, h = cover, artFrame,
            ui.stack{ key = "media-badge", align = "bottomTrailing", dx = -1, dy = -1, w = 13, h = 13, radius = 6.5,
                fill = "background/0.85", shadow = "#00000040", shadowRadius = 2,
                ui.symbol{ key = "media-badge-glyph", name = if playing.playing then "play.fill" else "pause.fill",
                    size = 6.5, dx = if playing.playing then 0.5 else 0, color = "foreground",
                    pulse = look.bounce(if playing.playing then "play" else "pause") } } } })))
end

function render(ctx)
    if not ctx.select("bar", "style", "vertical") then
        return ui.box{ w = 0, h = 0 }
    end
    local size = look.pillWidth(ctx)
    local glyph = look.controlGlyph * look.scale(ctx)
    local items = { gap = 2, center = true }

    local chip = look.modeChip({ keyboardMode = ctx.select("bar", "style", "keyboardMode") }, size)
    if chip then
        items[#items + 1] = chip
    end

    addAlerts(ctx, items, size, glyph)
    addLiveStatus(ctx, items, size, glyph)
    local statusCount = #items

    addMedia(ctx, items, size)

    util.insertDivider(ctx, items, statusCount, size, "live-divider")

    if #items == 0 then
        return ui.box{ w = 0, h = 0 }
    end
    -- A lone single-symbol Live Activity (window mode, Keep Awake, Secure
    -- Input, Wi-Fi alert) renders as a round orb.
    util.loneOrb(items, size)
    return look.pill(items, ctx)
end

function popout(ctx)
    return look.mediaPanel(ctx, media.model(ctx))
end
