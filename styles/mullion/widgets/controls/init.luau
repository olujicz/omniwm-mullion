-- One pill at the bottom of the vertical bar: a bare column, see look.pill
-- (AirPods get their own pill above it, see widgets/airpods). Alerts show only when they
-- matter (a meeting soon, another keyboard layout, heavy CPU, memory pressure,
-- hot CPU, camera in use, Wi-Fi down, Keep Awake on); below
-- them sit volume (headphones or AirPods with battery when connected) and
-- now playing. Each button opens the panel of the widget it stands for; those
-- widgets stay in the bar lanes but draw nothing (see lib/look.luau).

local look = require("../lib/look")
local audio = require("../lib/audio")
local media = require("../lib/media")
local devices = require("../lib/mullion/devices")

-- Refresh every 2 s so the alerts follow the load.
interval = 2

local VOLUME_STEP = 2 -- percent per scroll step, like widgets.volume.step

-- Each alert shows from `show` and hides again below `hide`, so it does not
-- blink when a value hovers around one point; from `hot` it turns red.
local ALERTS = {
    { key = "cpu", symbol = "cpu", show = 70, hide = 50, hot = 90, unit = "%", label = "CPU" },
    { key = "memory", symbol = "memorychip", show = 85, hide = 75, hot = 95, unit = "%", label = "Memory" },
    { key = "thermal", symbol = "thermometer.medium", show = 95, hide = 88, hot = 100, unit = "°", label = "CPU temperature" },
}

-- Next meeting: a chip from this many minutes before it starts until this
-- many minutes after; orange in the last SOON_HOT minutes.
local SOON = 15
local SOON_HOT = 5
local LATE = 5

-- The keyboard layout you normally type in; any other shows a chip.
-- widgets.controls.mainLayout in shell.luau names it by input source ID (such
-- as "com.apple.keylayout.US"). Without it, the first layout in System
-- Settings > Keyboard > Input Sources is the main one. A configured layout
-- that is not enabled shows no chip, since clicking it could not switch back.
local function mainLayout(ctx, layout)
    local wanted = (ctx.data.settings or {}).mainLayout
    if type(wanted) ~= "string" or wanted == "" then
        return layout.sources[1]
    end
    for _, entry in layout.sources do
        if entry.id == wanted then
            return entry
        end
    end
    return nil
end

local AIRPODS = { airpods = true, airpodspro = true, airpodsmax = true }
local DEVICE = { airpods = "airpods", airpodspro = "airpodspro", airpodsmax = "airpodsmax",
    beats = "beats.headphones", headphones = "headphones" }

local function slot(size: number, child, props)
    props = props or {}
    props.w = size
    props.h = math.round(size * 0.8)
    props.radius = look.tileRadius
    props.hover = look.controlHover
    props.animate = 0.15
    props[1] = child
    return ui.stack(props)
end

-- Symbol over a small caption, used by the alerts and the headphones.
local function captioned(ctx, size: number, glyph: number, symbol: string, text: string, color: string?, props)
    props.w = size
    props.gap = 1
    props.center = true
    props.radius = look.tileRadius
    props.hover = look.controlHover
    props.animate = 0.15
    props[1] = ui.box{ w = 1, h = 2 }
    props[2] = look.barGlyph(ctx, { name = symbol, size = glyph, color = color or look.controlTint })
    props[3] = ui.text{ text = text, size = 9, weight = "bold", color = color or "secondaryForeground" }
    props[4] = ui.box{ w = 1, h = 2 }
    return ui.column(props)
end

local function alertValue(ctx, key: string): number?
    if key == "thermal" then
        return ctx.data.thermal and ctx.data.thermal.cpu
    end
    return ctx.data[key]
end

-- The next timed calendar event within the chip window, if any.
local function nextMeeting(ctx)
    local data = ctx.data.calendar
    if not data or data.access ~= "full" then
        return nil
    end
    local now = ctx.data.seconds
    for _, event in data.events do
        if not event.allDay and event.start - now <= SOON * 60 and now - event.start < LATE * 60
            and event["end"] > now then
            return event
        end
    end
    return nil
end

function render(ctx)
    local style = ctx.data.bar.style
    if not style.vertical then
        return ui.box{ w = 0, h = 0 }
    end
    local size = look.pillWidth(ctx) -- same inner width as the other panels
    local glyph = look.controlGlyph * look.scale(ctx)
    local items = { gap = 4, center = true }

    -- Window mode / prefix / paused: a tile at the top of the pill.
    local chip = look.modeChip(style, size)
    if chip then
        items[#items + 1] = chip
    end

    -- Alerts: only while a value is high; each opens system stats.
    local shown = ctx.state.alerts or {}
    ctx.state.alerts = shown
    for _, alert in ALERTS do
        local value = alertValue(ctx, alert.key)
        if value then
            shown[alert.key] = if shown[alert.key] then value >= alert.hide else value >= alert.show
        end
        if shown[alert.key] and value then
            local color = if value >= alert.hot then "red" else "orange"
            local text = tostring(math.round(value)) .. alert.unit
            items[#items + 1] = captioned(ctx, size, glyph, alert.symbol, text, color,
                { key = alert.key, onClick = "toggle-system-stats", help = omniwm.l10n(alert.label) .. " " .. text })
        end
    end

    -- Next meeting: from SOON minutes before until LATE minutes after it starts.
    local event = nextMeeting(ctx)
    if event then
        local minutes = math.ceil((event.start - ctx.data.seconds) / 60)
        local text = if minutes <= 0 then omniwm.l10n("now") else omniwm.l10n("%lldm", minutes)
        local hot = minutes <= SOON_HOT
        items[#items + 1] = captioned(ctx, size, glyph, "calendar", text, if hot then "orange" else nil,
            { key = "meeting", onClick = "calendar open " .. event.id,
              help = event.title .. " · " .. event.time .. (if event.location then " · " .. event.location else "") })
    end

    -- Calendar not yet allowed: one button to ask (gone once answered).
    if ctx.data.calendar and ctx.data.calendar.access == "notDetermined" then
        items[#items + 1] = slot(size, look.barGlyph(ctx, { name = "calendar.badge.plus", size = glyph, color = "accent" }),
            { key = "calendar-access", onClick = "calendar authorize", help = omniwm.l10n("Allow calendar access for meeting reminders") })
    end

    -- Keyboard layout other than the main one: its short name; click goes back.
    local layout = ctx.data.inputSource
    local main = layout and mainLayout(ctx, layout)
    if layout and main and layout.id ~= main.id then
        -- Amber like the other alerts: another layout is a warning, not a selection.
        items[#items + 1] = slot(size, ui.text{ text = layout.short, size = 11, weight = "bold", color = "orange" },
            { key = "layout", onClick = "input-source select " .. main.id,
              help = omniwm.l10n("%@ (click for %@)", layout.name, main.name) })
    end

    -- Camera in use: green camera, like macOS. The microphone has its own
    -- button with mute (widgets/mic).
    local privacy = ctx.data.privacy
    if privacy and privacy.camera then
        items[#items + 1] = slot(size, look.barGlyph(ctx, { name = "video.fill", size = glyph * 0.85, color = "green" }),
            { key = "privacy", help = omniwm.l10n("Camera in use") })
    end

    -- Wi-Fi off or not connected: a grey slashed Wi-Fi; click for Wi-Fi settings.
    local wifi = ctx.data.wifi
    if wifi and (not wifi.power or not wifi.connected) then
        items[#items + 1] = slot(size, look.barGlyph(ctx, { name = "wifi.slash", size = glyph, color = "mutedForeground" }),
            { key = "wifi", onClick = "wifi settings",
              help = if wifi.power then omniwm.l10n("Wi-Fi not connected") else omniwm.l10n("Wi-Fi is off") })
    end

    -- Keep Awake (OmniWM menu > Keep Awake): a cup while sleep is blocked.
    if ctx.data.awake and ctx.data.awake.on then
        items[#items + 1] = slot(size, look.barGlyph(ctx, { name = "cup.and.saucer.fill", size = glyph, color = "orange" }),
            { key = "awake", help = omniwm.l10n("Keep Awake is on") })
    end

    -- Volume: scroll changes it, middle click mutes or unmutes, click opens the
    -- panel. Bluetooth headphones show their own symbol and battery instead;
    -- AirPods move to the AirPods pill above.
    local volume = audio.state(ctx)
    local volumeProps = { key = "volume", help = omniwm.l10n("Volume"),
        onClick = function(_, event)
            omniwm.run(if event.button == "middle" then "volume mute" else "shell toggle volume")
        end,
        onScroll = function(next, event) audio.scroll(next, event, VOLUME_STEP) end }
    local output
    for _, device in ctx.data.outputs or {} do
        if device.default then
            output = device
        end
    end
    local battery = devices.battery(ctx, output)
    if output and output.transport == "bluetooth" and AIRPODS[output.kind] then
        -- AirPods: drawn by the AirPods pill (widgets/airpods) together
        -- with their noise control.
    elseif output and output.transport == "bluetooth" and not volume.muted then
        local symbol = DEVICE[output.kind] or "headphones"
        volumeProps.help = output.name
        if battery then
            local low = battery <= 20
            volumeProps.help = output.name .. " " .. tostring(math.round(battery)) .. "%"
            items[#items + 1] = captioned(ctx, size, glyph, symbol, tostring(math.round(battery)) .. "%",
                if low then "orange" else nil, volumeProps)
        else
            items[#items + 1] = slot(size, look.barGlyph(ctx, { name = symbol, size = glyph, color = look.controlTint }),
                volumeProps)
        end
    else
        items[#items + 1] = slot(size, look.barGlyph(ctx, { name = volume.symbol, size = glyph,
            color = if volume.muted then "mutedForeground" else look.controlTint }), volumeProps)
    end

    local playing = media.state(ctx)
    if playing then
        local data = ctx.data.media
        -- Artwork a little smaller than the column, so it weighs about as much
        -- as an app icon; it recedes while paused.
        local cover = size - 4
        local art = if data and data.artwork
            then ui.image{ image = data.artwork, w = cover, h = cover, radius = 6,
                opacity = if playing.playing then 1 else 0.6, animate = 0.2 }
            else ui.stack{ w = cover, h = cover, radius = 6, fill = "foreground/0.06",
                ui.icon{ app = data and data.bundle or nil, w = cover * 0.7, h = cover * 0.7, placeholder = "music.note" } }
        items[#items + 1] = ui.column{ key = "media", w = size, gap = 4, center = true, radius = look.tileRadius,
            hover = look.controlHover, animate = 0.15,
            onClick = "shell toggle media", onRightClick = playing.toggle, help = playing.help,
            ui.box{ w = 1, h = 2 },
            -- Play state as a small dark disc on the artwork's corner, so the
            -- pill keeps even space above and below.
            ui.stack{ w = cover, h = cover, art,
                ui.stack{ align = "bottomTrailing", dx = 2, dy = 2, w = 13, h = 13, radius = 6.5,
                    fill = "background/0.85", border = "foreground/0.24", borderWidth = 0.5,
                    ui.symbol{ name = if playing.playing then "pause.fill" else "play.fill",
                        size = 6, color = "foreground" } } },
            ui.box{ w = 1, h = 2 } }
    end

    return look.pill(items, ctx)
end
