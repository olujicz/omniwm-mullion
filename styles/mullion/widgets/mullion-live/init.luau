--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Vertical Live Activity capsule (center lane, iPhone Duo Dynamic Island
-- model): invisible at rest so the bar keeps calm negative space between
-- Workspaces and System/Clock. Morphs in only while a live activity or alert
-- is active: window/keyboard mode, high CPU/temperature/disk, memory pressure,
-- upcoming meeting, Keep Awake, Secure Input, or Now Playing. Now Playing gets its
-- own capsule while any of the others shows. Its panel is Now Playing, or
-- the meeting card: a minute before a call, or from a click on the meeting
-- tile; or Extras, from a click on the helper tile.
-- Settings (widgets/mullion-live/settings.luau): systemAlerts, cpuAlert, thermalAlert,
-- diskAlert, meetingMinutes, meetingCard, keepAwake, secureInput,
-- helperPrompt, flashes.

local look = require("../lib/look")
local power = require("../lib/mullion/power")
local media = require("../lib/media")
local extras = require("../lib/mullion/extras")
local gauges = require("../lib/mullion/gauges")
local glass = require("../lib/mullion/glass")
local hold = require("../lib/mullion/media-hold")
local mediaSeek = hold.seek
local meetings = require("../lib/mullion/meetings")
local menubar = require("../lib/mullion/menubar")
local util = require("../lib/mullion/util")

-- Redraws on timed updates at most every 5 s: often enough for the alerts,
-- the meeting countdown and the Now Playing ring. It reads the clock on
-- every draw (os.time and os.clock count as ctx.data.seconds), so without
-- an interval it would redraw every second. Holds shorter than that wake
-- it themselves (lib/mullion/media-hold.luau).
interval = 5

-- Each alert shows from its setting (key .. "Alert", `show` by default),
-- stays until the value drops `margin` below that, and turns red at `hot`
-- or at the setting, whichever is higher. With `hold`, it shows only once
-- the value has stayed at its level that many seconds: a build's or an app
-- launch's short CPU peak is ordinary work.
local ALERTS: { { [string]: any } } = {
    { key = "cpu", symbol = "cpu", show = 85, margin = 15, hot = 95, hold = 15, unit = "%", label = "CPU" },
    {
        key = "thermal",
        symbol = "thermometer.medium",
        show = 95,
        margin = 7,
        hot = 100,
        unit = "°",
        label = "CPU temperature",
    },
    { key = "disk", symbol = "internaldrive", show = 90, margin = 3, hot = 97, unit = "%", label = "Disk" },
}

local SOON = 15
local SOON_HOT = 5

-- Whether `alert` shows at `value`. `since` keeps, by key, when a value
-- first reached its level, for `hold`.
local function alertShows(
    alert: { [string]: any },
    value: number,
    from: number,
    shown: boolean,
    since: { [string]: number? }
): boolean
    local wait: number? = alert.hold
    if shown then
        return value >= from - alert.margin
    elseif value < from then
        since[alert.key] = nil
        return false
    elseif not wait then
        return true
    end
    local now = os.time()
    local first: number = since[alert.key] or now
    since[alert.key] = first
    if now - first < wait then
        return false
    end
    since[alert.key] = nil
    return true
end

local setting, slot, statusTile = util.setting, util.slot, util.statusTile
local panelDrew, togglePanel = util.panelToggle("live-media", "shell toggle mullion-live")

local function alertValue(ctx: Context, key: string): number?
    if key == "thermal" then
        return ctx.select("thermal", "cpu")
    end
    return (ctx.data :: any)[key]
end

-- Orbs whose artwork hides the hover fill lift under the pointer instead.
local ORB_HOVER_SCALE = 1.05

-- An alert's click opens System Stats beside the alert: a bar element's
-- "shell toggle" opens the panel beside the click (OmniWM 0.9.6).
local STATS_TOGGLE = "shell toggle system-stats"

-- A system alert that opens System Stats: the symbol in the alert colour,
-- over `text` on a horizontal bar. A level, not a ring: how hot or full
-- is not how much is left.
-- A critical alert's glyph carries an exclamation badge, so its severity
-- never rests on colour alone (HIG › Color).
local function alertGlyph(ctx: Context, symbol: string, glyph: number, ink: string, critical: boolean): any
    local mark = look.barGlyph(ctx, { name = symbol, size = glyph, color = ink })
    if not critical then
        return mark
    end
    local badge = math.max(7, math.round(glyph * 0.5))
    -- In Light Mode the disc is white on a red tile, so the mark is red.
    local markColor = if glass.isLight(ctx) then "error" else "background"
    return ui.stack {
        w = glyph,
        h = glyph,
        decorative = true,
        mark,
        ui.stack {
            key = "alert-critical",
            align = "bottomTrailing",
            w = badge,
            h = badge,
            radius = badge / 2,
            dx = math.round(badge / 3),
            dy = math.round(badge / 3),
            fill = ink,
            decorative = true,
            ui.symbol { name = "exclamationmark", size = badge * 0.68, weight = "heavy", color = markColor },
        },
    }
end

local function statsAlert(
    ctx: Context,
    items,
    size: number,
    glyph: number,
    key: string,
    symbol: string,
    color: string,
    text: string,
    help: string
)
    local ink = look.statusInk(color, ctx)
    local props = look.statusProps({ key = key, onClick = STATS_TOGGLE, help = help }, color, "alert", ctx)
    items[#items + 1] =
        statusTile(ctx, size, glyph, symbol, text, ink, props, alertGlyph(ctx, symbol, glyph, ink, color == "error"))
end

-- The meeting tile's tooltip: "In 12 min · Standup · 14:00–14:30. Click for
-- details", or "Now · …" once it started, the title cut to fit.
local function meetingHelp(ctx: Context, meeting: meetings.Shown, minutes: number): string
    local lead = (if minutes <= 0 then "Now" else string.format("In %d min", minutes)) .. " · "
    local range = meetings.timeRange(ctx, meeting)
    local tail = (if range then " · " .. range else "") .. ". Click for details"
    return util.fitHelp(lead, meeting.title, tail)
end

local function addAlerts(ctx: Context, items, size: number, glyph: number)
    local vertical = look.isVertical(ctx)
    local shown = ctx.state.shownAlerts
    if not shown then
        shown = {}
        ctx.state.shownAlerts = shown
    end
    local since = ctx.state.alertSince
    if not since then
        since = {}
        ctx.state.alertSince = since
    end
    local systemAlerts = setting(ctx, "systemAlerts", true)
    for _, alert in ALERTS do
        local value = if systemAlerts then alertValue(ctx, alert.key) else nil
        local from = setting(ctx, alert.key .. "Alert", alert.show)
        if not systemAlerts then
            shown[alert.key] = nil
            since[alert.key] = nil
        elseif value then
            shown[alert.key] = alertShows(alert, value, from, shown[alert.key] == true, since)
        end
        if shown[alert.key] and value then
            local color = if value >= math.max(alert.hot, from) then "error" else "warning"
            local percent = alert.unit == "%"
            local text = if percent
                then ctx.format.percent(value / 100)
                else ctx.format.number(math.round(value), 0) .. alert.unit
            -- The tile says "96°"; its tooltip names the scale.
            local spoken = if alert.unit == "°" then text .. "C" else text
            local severity = if color == "error" then "critical" else "high"
            statsAlert(
                ctx,
                items,
                size,
                glyph,
                alert.key,
                alert.symbol,
                color,
                text,
                alert.label .. " " .. spoken .. ", " .. severity .. ". Click for System Stats"
            )
        end
    end

    -- Memory pressure is a state, not a level: a plain chip in the alert's
    -- colour, never a ring, which would read as how full memory is.
    local pressure = systemAlerts and ctx.select("system", "memory", "pressure")
    if pressure == "warning" or pressure == "critical" then
        local color = if pressure == "critical" then "error" else "warning"
        local help = string.format(
            "Memory pressure: %s. Click for System Stats",
            if pressure == "critical" then "Critical" else "Warning"
        )
        items[#items + 1] = slot(
            size,
            alertGlyph(ctx, "memorychip", glyph, look.statusInk(color, ctx), pressure == "critical"),
            look.statusProps({ key = "memory", h = size, onClick = STATS_TOGGLE, help = help }, color, "alert", ctx),
            ctx
        )
    end

    -- The meeting tile (meetings.shown): the next calendar event, or else
    -- the helper's fresh alert, so the card's panel has a tile to open
    -- from when nothing else shows (no calendar access, meetingMinutes 0).
    local meeting = meetings.shown(ctx)
    if meeting then
        local soon = setting(ctx, "meetingMinutes", SOON)
        local remaining = meeting.start - os.time()
        local minutes = math.ceil(remaining / 60)
        local text = if minutes <= 0 then "now" else string.format("%dm", minutes)
        local hot = minutes <= SOON_HOT
        local callUrl = meeting.url
        local help = meetingHelp(ctx, meeting, minutes)
        -- The click opens the meeting's card (see popout), bound now so the
        -- card stays that meeting's; Join is the card's default button. The
        -- right-click opens the event in Calendar.
        local card = meetings.cardOf(meeting)
        local onClick = function(next)
            next.state.panel = "meeting"
            next.state.meeting = card
        end
        local onRightClick = if meeting.eventId then "calendar open " .. meeting.eventId else nil
        -- A call that has started shows people in the accent of the Join
        -- buttons, never a camera: the camera in use is the mullion-privacy widget's
        -- green camera, and a second one here read as two cameras.
        local liveCall = minutes <= 0 and callUrl ~= nil
        local tileColor = if liveCall then "accent" elseif hot then "warning" elseif callUrl then "accent" else nil
        local statusKind = if liveCall or hot then "alert" else nil
        local glyphColor = if tileColor and statusKind then look.statusInk(tileColor, ctx) else tileColor
        local symbol = if liveCall then "person.2.fill" elseif callUrl then "video.fill" else "calendar"
        local props: { [any]: any } =
            { key = "meeting", onClick = onClick, popout = true, onRightClick = onRightClick, help = help }
        if tileColor and statusKind then
            look.statusProps(props, tileColor, statusKind, ctx)
        end
        local child = nil
        if vertical then
            local ringColor = glyphColor or look.idleSymbol(ctx)
            if minutes <= 0 then
                child = look.barGlyph(ctx, { name = symbol, size = glyph, color = ringColor })
            else
                -- A closed ring draining to the start around the minutes
                -- left, or the event's symbol.
                local ringSize = gauges.compactRingSize(size)
                local center = if minutes <= 99
                    then ui.text {
                        key = "meeting-minutes",
                        fontSmoothing = glass.fontSmoothing(ctx),
                        text = tostring(minutes),
                        size = math.max(11, math.round(ringSize * 0.42)),
                        weight = "semibold",
                        style = "rounded",
                        color = ringColor,
                    }
                    else look.barGlyph(
                        ctx,
                        { name = symbol, size = math.max(10, math.round(ringSize * 0.44)), color = ringColor }
                    )
                child = gauges.closed(ctx, {
                    key = "meeting",
                    size = ringSize,
                    fraction = gauges.meetingFraction(remaining, if soon > 0 then soon else SOON),
                    color = ringColor,
                    trackColor = if props.fill and glass.isLight(ctx) then "#FFFFFF40" else nil,
                    center = center,
                })
            end
        end
        items[#items + 1] = statusTile(ctx, size, glyph, symbol, text, glyphColor, props, child)
    end
end

-- The display's name in OmniWM's previews (Edit Bar > Styles and
-- "omniwmctl shell render"), which draw with sample data. That data has no
-- shell values, so the helper always looks unapproved there, also when it runs.
local SAMPLE_DISPLAY = "Sample display"

-- Whether Mullion helper still needs the user's approval, or stopped.
local function helperWaits(ctx: Context): boolean
    if ctx.select("bar", "monitor") == SAMPLE_DISPLAY then
        return false
    end
    local state = menubar.helperState(ctx)
    return state == "missing" or state == "stopped"
end

local function addLiveStatus(ctx: Context, items, size: number, glyph: number)
    local warnInk = look.statusInk("warning", ctx)
    if setting(ctx, "helperPrompt", true) and helperWaits(ctx) then
        items[#items + 1] = slot(
            size,
            look.barGlyph(ctx, { name = "puzzlepiece.extension", size = glyph, color = warnInk }),
            look.statusProps({
                key = "helper-approval",
                h = size,
                popout = true,
                -- The panel shows Extras (see popout): what to approve, and Settings for it.
                onClick = function(next)
                    next.state.panel = "extras"
                end,
                help = if menubar.helperState(ctx) == "missing"
                    then "Mullion helper needs your approval. Click for how"
                    else "Mullion helper stopped. Click for how to start it",
            }, "warning", "alert", ctx),
            ctx
        )
    end

    if setting(ctx, "keepAwake", true) and ctx.select("awake", "on") == true then
        items[#items + 1] = slot(
            size,
            look.barGlyph(ctx, { name = "cup.and.saucer.fill", size = glyph, color = warnInk }),
            look.statusProps({
                key = "awake",
                h = size,
                onClick = "session awake off",
                onRightClick = "shell menu",
                help = "Keep Awake is on. Click to turn it off",
            }, "warning", "alert", ctx),
            ctx
        )
    end

    -- Also beside an OmniWM button that shows the lock: this widget can't tell
    -- whether that button is on the bar.
    if setting(ctx, "secureInput", true) and ctx.select("bar", "style", "secureInput") then
        items[#items + 1] = slot(
            size,
            look.barGlyph(ctx, { name = "lock.shield.fill", size = glyph, color = warnInk }),
            -- The fill alone: nothing to click, so no hover or press.
            {
                key = "secure-input",
                h = size,
                fill = look.statusFill("warning", "alert", ctx),
                help = "Secure Input is on: a password field has it. Option shortcuts are paused",
            },
            ctx
        )
    end
end

-- A moment of feedback (power.flash in lib/mullion/power.luau): a device connecting or
-- the charger. A vertical bar shows the symbol alone, no
-- ring: a ring means time or charge left (tests/rings.test.zsh). Its
-- readings are watched even when off, so turning it on doesn't flash.
local function addFlash(ctx: Context, items, size: number, glyph: number)
    local flash = power.flash(ctx)
    if not flash or not setting(ctx, "flashes", true) then
        return
    end
    items[#items + 1] = statusTile(
        ctx,
        size,
        glyph,
        flash.symbol,
        flash.text,
        nil,
        { key = "flash", help = flash.help },
        look.barGlyph(ctx, { name = flash.symbol, size = glyph })
    )
end

-- The media to draw, steadied across song switches (lib/mullion/media-hold).
-- Read artwork and timing from ctx.data.media directly (like media.model)
-- rather than ctx.select("media", "artwork"), which does not deliver artwork
-- updates to the bar tile.
local function stabilizedMedia(ctx: Context)
    local raw: any = media.state(ctx)
    if raw then
        -- With a seek the player has not reported (hold.seek in lib/mullion/media-hold);
        -- os.time() is the clock gauges.mediaFraction extrapolates with.
        local data = mediaSeek.apply(ctx.state, ctx.data.media, os.time())
        raw.album = if data then data.album else ctx.select("media", "album")
        raw.bundle = if data then data.bundle else ctx.select("media", "bundle")
        raw.artwork = if data then data.artwork else nil
        if data then
            raw.duration = data.duration
            raw.elapsed = data.elapsed
            raw.sampledAt = data.sampledAt
            raw.rate = data.rate
        end
    end
    return hold.media(ctx, "mediaHold", raw)
end

-- The media orb's click: the panel shows Now Playing (see popout), not a
-- meeting card the meeting tile opened before.
local function showPlaying(next)
    next.state.panel = nil
end

-- Whether a click came from the middle button, which plays or pauses the
-- orb's player instead of opening the panel (OmniWM opens a popout on the
-- left button only).
local function middleClick(event: any?): boolean
    return type(event) == "table" and event.button == "middle"
end

local function addMedia(ctx: Context, items, size: number)
    local playing = stabilizedMedia(ctx)
    if not playing then
        return
    end
    local fraction = gauges.mediaFraction(playing)
    -- When track timing is known, inset the artwork slightly so a thin
    -- monochrome perimeter ring tracks progress concentrically around it; live
    -- streams without duration fill the full 36 pt circle.
    local cover = if fraction ~= nil then (size - (if size < 30 then 5 else 6)) else size
    local artRadius = cover / 2
    -- Keep one stable ui.image slot instead of re-keying per cover: OmniShell
    -- runs a single native CATransition(.fade) directly from old cover to new
    -- cover with no exiting/entering double motion.
    local artStack: { [any]: any } = {
        key = "media-art-frame",
        w = cover,
        h = cover,
        radius = artRadius,
        animate = look.gentle,
        ui.stack {
            key = "media-art-fallback",
            w = cover,
            h = cover,
            radius = artRadius,
            fill = "foreground/0.06",
            ui.icon {
                app = playing.bundle,
                w = math.round(cover * 0.62),
                h = math.round(cover * 0.62),
                placeholder = "music.note",
            },
        },
    }
    if playing.artwork then
        artStack[#artStack + 1] = ui.image {
            key = "media-art",
            image = playing.artwork,
            w = cover,
            h = cover,
            radius = artRadius,
            animate = hold.ART_FADE,
            appear = hold.ART_PRESENCE,
            exit = hold.ART_PRESENCE,
            pulse = hold.breath("art-breath:", playing.artwork, 0.04),
        }
    end
    local artFrame = ui.stack(artStack)
    local pausedGlyph = ui.symbol {
        key = "media-paused",
        name = "pause.fill",
        size = math.max(10, math.round(cover * 0.38)),
        weight = "bold",
        color = "#FFFFFFFF",
        opacity = if playing.playing then 0 else 1,
        animate = look.gentle,
        decorative = true,
    }
    -- A dark disc seats the glyph, so it doesn't fuse with a bright cover.
    local discSize = math.round(cover * 0.6)
    local pauseDisc = ui.box {
        key = "media-paused-disc",
        w = discSize,
        h = discSize,
        radius = discSize / 2,
        fill = "#0000008C",
        opacity = if playing.playing then 0 else 1,
        animate = look.gentle,
        decorative = true,
    }
    -- Paused, a dark scrim dims the cover instead of fading it, which washed
    -- bright covers into light glass and lost the pause glyph.
    local scrim = ui.box {
        key = "media-scrim",
        w = cover,
        h = cover,
        radius = artRadius,
        fill = "scrim/0.875",
        opacity = if playing.playing then 0 else 1,
        animate = look.gentle,
        decorative = true,
    }
    local orb: { [any]: any } = { w = size, h = size, artFrame, scrim, pauseDisc, pausedGlyph }
    if fraction ~= nil then
        -- Paused, a fainter track keeps the ring from reading as a second rim.
        local ringColor = if playing.playing then "foreground/0.86" else "foreground/0.65"
        orb[#orb + 1] = gauges.perimeterRing(ctx, {
            key = "media",
            size = size,
            fraction = fraction,
            color = ringColor,
            trackColor = if playing.playing
                then nil
                elseif glass.isLight(ctx) then "foreground/0.20"
                else "foreground/0.10",
        })
    end
    local artOrb = ui.stack(orb)
    local function click(next: any, event: any)
        if middleClick(event) then
            hold.toggle(playing, playing.toggle or "media toggle")(next)
        else
            showPlaying(next)
        end
    end
    if not look.isVertical(ctx) then
        local titleSize = math.max(11, look.barTextSize(ctx) - 1)
        local row: { [any]: any } = {
            key = "media",
            h = size,
            gap = 6,
            radius = size / 2,
            hover = look.controlHover,
            onClick = click,
            popout = true,
            help = playing.help,
            artOrb,
        }
        if playing.title ~= nil and playing.title ~= "" then
            row[#row + 1] = look.text {
                text = playing.title,
                size = titleSize,
                weight = "medium",
                color = if playing.playing then "foreground/0.92" else "secondaryForeground",
                maxWidth = math.round(120 * look.scale(ctx)),
            }
            row[#row + 1] = ui.box { w = 3, h = 1 }
        end
        items[#items + 1] = ui.row(look.presence(look.pressable(row)))
        return
    end
    -- The artwork covers the hover fill: the orb lifts a little instead,
    -- as app icons do.
    items[#items + 1] = ui.stack(look.presence(look.pressable({
        key = "media",
        w = size,
        h = size,
        radius = size / 2,
        hover = look.controlHover,
        hoverScale = ORB_HOVER_SCALE,
        onClick = click,
        popout = true,
        help = playing.help,
        artOrb,
    })))
end

-- Music players besides the one in Now Playing, which media commands no
-- longer reach once a video or call app took that place (hold.behind). The
-- bar shows one, the first playing, else the first paused behind another
-- app: its app icon,
-- dimmed while paused. A click opens the Now Playing panel, as the media
-- orb's does, where each player has its own row with a pause or play
-- button (media-panel.luau reads state.playersBehind): the orb stays where
-- it is, and what a click does is written on the button. A middle click
-- pauses or plays it from the bar, as it does on the media orb.
local function addPlayers(ctx: Context, items, size: number)
    local list = hold.playersBehind(ctx)
    ctx.state.playersBehind = list
    -- A paused one only while another app is in Now Playing: with none, a
    -- paused player has nothing to make way for.
    local p = if ctx.select("media", "bundle") ~= nil then list[1] else nil
    for _, entry in list do
        if entry.playing then
            p = entry
            break
        end
    end
    if not p then
        return
    end
    local about = if p.title and p.title ~= "" then p.app .. ": " .. p.title else p.app
    local icon = math.round(size * 0.62)
    items[#items + 1] = ui.stack(look.presence(look.pressable({
        key = "background-player",
        w = size,
        h = size,
        radius = size / 2,
        hover = look.controlHover,
        hoverScale = ORB_HOVER_SCALE,
        popout = true,
        onClick = function(next: any, event: any)
            if middleClick(event) then
                -- OmniWM runs a recipe command only on a mouse click.
                pcall(hold.setPlayer, next.state, p, not p.playing)
            else
                showPlaying(next)
            end
        end,
        help = about .. (if p.playing
            then " is playing. Click for controls, middle-click to pause"
            else " is paused. Click for controls, middle-click to play"),
        ui.stack {
            key = "background-player-icon",
            w = size,
            h = size,
            radius = size / 2,
            fill = "foreground/0.06",
            opacity = if p.playing then 1 else 0.5,
            animate = look.gentle,
            ui.icon { app = p.bundle, w = icon, h = icon, placeholder = "music.note" },
        },
    })))
end

-- The gap between two bar capsules (OmniWM's lane spacing).
local CAPSULE_GAP = 8

-- One glass capsule for `items`, a lone single-symbol tile drawn as a round
-- orb (window mode, Keep Awake, Secure Input).
local function capsule(ctx: Context, items: { [any]: any }, size: number, key: string)
    items.capsuleKey = key
    return util.pill(items, size, ctx)
end

-- Two live activities at once split the island, like the iPhone's: the
-- alerts and the meeting in one capsule, Now Playing in its own below it,
-- so a meeting doesn't share a capsule with the album art.
function render(ctx: Context)
    local size = look.pillWidth(ctx)
    local glyph = look.controlGlyph * look.scale(ctx)
    local status: { [any]: any } = { gap = 2, center = true }

    local chip = look.modeChip({ keyboardMode = ctx.select("bar", "style", "keyboardMode") }, size, ctx)
    if chip then
        status[#status + 1] = chip
    end

    addAlerts(ctx, status, size, glyph)
    addLiveStatus(ctx, status, size, glyph)
    addFlash(ctx, status, size, glyph)

    local playing: { [any]: any } = { gap = 2, center = true }
    addMedia(ctx, playing, size)
    addPlayers(ctx, playing, size)

    local capsules: { [any]: any } = { gap = CAPSULE_GAP, center = true, animate = look.gentle }
    if #status > 0 then
        capsules[#capsules + 1] = capsule(ctx, status, size, "live-status")
    end
    if #playing > 0 then
        capsules[#capsules + 1] = capsule(ctx, playing, size, "live-media")
    end
    if #capsules == 0 then
        return ui.box { w = 0, h = 0 }
    end
    return if look.isVertical(ctx) then ui.column(capsules) else ui.row(capsules)
end

-- The panel, by the first that holds:
-- 1. a meeting alert is due, with meetingCard on: its card (meetings.alertCard in
--    lib/mullion/meetings.luau), which the helper opens with "shell trigger
--    live alert" (see trigger below);
-- 2. the meeting tile was clicked ("meeting") and that meeting is neither
--    over nor dismissed: its card;
-- 3. the helper tile was clicked ("extras") and the helper still waits: Extras;
-- 4. Now Playing (the media orb's click, or nothing clicked yet).
-- panelAlert runs first on every draw: its draws tell whether the panel is open.
function popout(ctx: Context)
    local due = meetings.panelAlert(ctx)
    if not setting(ctx, "meetingCard", false) then
        due = nil
    end
    local panel = ctx.state.panel
    local meeting: meetings.Card? = ctx.state.meeting
    if due then
        -- Now Playing can't take a due alert's place, so its shortcut closes
        -- the card, as it closes Now Playing.
        panelDrew("media")
        -- A links.Alert is a Card with `at` set; Luau's tables are invariant.
        return meetings.alertCard(ctx, due :: any, "shell toggle mullion-live")
    elseif panel == "meeting" and meeting and os.time() < meeting.finish and not meetings.ignored(meeting) then
        panelDrew("meeting")
        return meetings.alertCard(ctx, meeting, "shell toggle mullion-live")
    elseif panel == "extras" and helperWaits(ctx) then
        panelDrew("extras")
        return extras.panel(ctx)
    end
    panelDrew("media")
    return look.mediaPanel(ctx, media.model(ctx :: any))
end

-- "shell trigger mullion-live seek <seconds>": a seek made from a Now Playing panel
-- (hold.seek in lib/mullion/media-hold), so the ring follows it before the player
-- reports it, which some never do. "shell trigger mullion-live alert": the helper
-- published a meeting alert, so open the card (meetings.openCard).
-- "shell trigger mullion-live join": joins the meeting the tile shows (see
-- meetings.shown), else opens its event when it has no call link, else
-- joins one still on (meetings.current).
function trigger(ctx: Context, event: any)
    if event.name == "alert" then
        -- Off means off: the helper sees success and sends no notification.
        if not setting(ctx, "meetingCard", false) then
            return
        end
        meetings.openCard(ctx, "shell toggle mullion-live")
    elseif event.name == "join" then
        if event.source == "host" or not util.once("join", 0.5) then
            return
        end
        local shown = meetings.shown(ctx)
        if shown and shown.url then
            meetings.joinCall(ctx, shown.url)
        elseif shown and shown.eventId then
            omniwm.run("calendar open " .. shown.eventId)
        else
            -- A tile without a link logs: never another call than the one it shows.
            local meeting: any = if shown then nil else meetings.current(ctx)
            if meeting then
                meetings.joinCall(ctx, meeting.url)
            else
                omniwm.log("mullion: no meeting with a call link to join")
            end
        end
    elseif event.name == "media" then
        if event.source == "host" then
            return
        end
        togglePanel(ctx, "media", nil)
    elseif event.name == "seek" then
        local target = tonumber(event.value)
        if target then
            mediaSeek.remember(ctx.state, ctx.data.media, target)
        end
    end
end
