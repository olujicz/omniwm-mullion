-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
-- Copyright (C) 2026 olujicz
--
-- Modified by olujicz: 2026-12-07 to 2026-12-13.
-- OmniWM's Default lib/audio.luau with local changes:
-- * the headphone kinds' symbols are their own table, audio.HEADPHONES,
--   which Mullion's controls pill reads too;
-- * Mullion's volume pill behaviour (audio.volumeControls) and the Sound
--   Settings openers (audio.openSoundSettings, audio.openInputSettings)
--   live here;
-- * an output's symbol comes from what the device is before how it is
--   connected (a Mac mini's speakers no longer show a laptop);
-- * the volume and app sliders follow the pointer while dragged
--   (lib/mullion/slider-drag.luau), so audio.state no longer has `set` or
--   `muteSymbol` and an app's row carries its `command` ("volume app <id>")
--   in place of a `set` function;
-- * the Sound slider is Mullion's volume row (look.volumeRow: mute button,
--   slider, max-volume glyph), and an app's row has look.slider and
--   look.muteButton;
-- * the default input sits under the sound slider, as in Control Center's
--   Sound module: a mic button that mutes, and its input level;
-- * the panel is laid out as macOS 27's Sound menu: a panel title, section
--   labels and hairline dividers in place of grouped cards, outputs as list
--   rows (listed even when there is only one), and the System Audio
--   Recording prompt as look.promptRow;
-- * audio.level and audio.content name their optional width apart, for the
--   type checker;
-- * AirPods listening modes and Conversation Awareness open under the
--   AirPods output row when it is clicked while in use, as in the Sound menu, once the
--   mullion-airpods Flex commands load (lib/mullion/noise-control.luau);
--   while they are closed, the mode in use is the row's subtitle;
-- * a paused app's name dims with its icon in the mixer, and the name
--   crossfades to a live percentage while the app's slider is dragged;
-- * scrolling counts steps with util.scrollSteps (lib/mullion/util.luau), so
--   a mouse wheel notch is one step however small macOS makes its delta;
-- * an app Now Playing reports as paused dims in the mixer, though its
--   audio output is still open (docs/upstream-bugs.md);
-- * the panel ends with "Sound Settings…", as the macOS Sound menu does.

local look = require("./look")
local actions = require("./actions")
local drag = require("./mullion/slider-drag")
local noise = require("./mullion/noise-control")
local util = require("./mullion/util")
local scrollHud = require("./mullion/scroll-hud")

local audio = {}
local PRECISE_POINTS_PER_STEP = 12
-- A paused app's icon and name in the mixer.
local PAUSED = 0.6
local TRANSPORT = {
    builtin = "laptopcomputer", usb = "cable.connector", bluetooth = "headphones", hdmi = "display",
    displayport = "display", airplay = "airplayaudio", thunderbolt = "bolt.horizontal",
}
-- Local change: the headphone kinds are their own table, which Mullion's
-- controls pill reads too (widgets/controls).
audio.HEADPHONES = table.freeze({
    airpods = "airpods", airpodspro = "airpodspro", airpodsmax = "airpodsmax", beats = "beats.headphones",
    headphones = "headphones",
})
local DEVICE = { speaker = "hifispeaker", display = "tv", airplay = "airplayaudio" }
for kind, symbol in audio.HEADPHONES do
    DEVICE[kind] = symbol
end

function audio.symbol(volume: number?, muted: boolean?, kind: string?): string
    if muted or volume == 0 then
        return "speaker.slash.fill"
    end
    local device = kind and DEVICE[kind]
    if device then
        return device
    end
    if not volume then
        return "speaker.fill"
    end
    return if volume < 34 then "speaker.wave.1.fill" elseif volume < 67 then "speaker.wave.2.fill"
        else "speaker.wave.3.fill"
end

local function defaultKind(outputs): string?
    for _, device in outputs or {} do
        if device.default then
            return device.kind
        end
    end
    return nil
end

-- Local change: util.scrollSteps, where a wheel notch is one step. Returns the
-- signed step count so bar tiles can show transient scroll-HUD feedback.
function audio.scroll(ctx, event, step: number?): number
    local steps = util.scrollSteps(ctx, "scroll", event, PRECISE_POINTS_PER_STEP)
    if steps ~= 0 then
        local size = step or tonumber((ctx.data.settings or {}).step) or 6.25
        omniwm.run(string.format("volume %s %g", if steps > 0 then "up" else "down", math.abs(steps) * size))
    end
    return steps
end

function audio.state(ctx)
    local volume = ctx.data.volume
    local muted = ctx.data.muted == true
    return { volume = volume, muted = muted, level = volume and volume / 100,
        symbol = audio.symbol(volume, muted, defaultKind(ctx.data.outputs)),
        percent = volume and ctx.format.percent(volume / 100), mute = "volume mute" }
end

-- Local change: pick the symbol from what the device is before how it is
-- connected, so a Mac mini's headphone jack and speakers no longer show a laptop.
local function outputSymbol(device): string
    local name = string.lower(device.name or "")
    if device.kind == "headphones" or string.find(name, "headphone", 1, true) then
        return "headphones"
    end
    if device.kind and DEVICE[device.kind] then
        return if device.kind == "display" then "display" else DEVICE[device.kind]
    end
    if device.transport == "builtin" then
        if string.find(name, "mac mini", 1, true) then
            return "macmini.fill"
        elseif string.find(name, "imac", 1, true) then
            return "desktopcomputer"
        elseif string.find(name, "studio", 1, true) then
            return "macstudio.fill"
        end
    end
    return TRANSPORT[device.transport] or "hifispeaker.fill"
end

function audio.model(ctx)
    local m = audio.state(ctx)
    m.outputs = {}
    for _, device in ctx.data.outputs or {} do
        local output = { name = device.name, default = device.default == true, transport = device.transport,
            symbol = outputSymbol(device), select = "volume output " .. device.id }
        m.outputs[#m.outputs + 1] = output
        if output.default then
            m.output = output
        end
    end
    local apps = ctx.data.audioApps
    m.permission = if apps and apps.access == "denied" then "volume permission" else nil
    m.apps = {}
    local list = if apps then apps.apps else {}
    -- Local change: OmniWM counts an app as playing while its audio output
    -- is open, which some players keep open while paused
    -- (docs/upstream-bugs.md). Now Playing knows better for its own app,
    -- so that app dims. It stays listed: a browser with a paused video can
    -- still play sound from another tab. Only Now Playing's playing and
    -- bundle are read (ctx.select), so a seek or new artwork does not
    -- redraw the panel.
    local pausedApp = if #list > 0 and ctx.select("media", "playing") == false
        then ctx.select("media", "bundle") else nil
    for _, entry in list do
        local playing = entry.playing and entry.id ~= pausedApp
        -- A row being dragged stays, so dragging a paused app to 100% does
        -- not take the slider away mid-gesture.
        if entry.playing or entry.muted or entry.volume < 100
            or drag.active(ctx.state, "volumeDrag:" .. entry.id) then
            local id = entry.id
            m.apps[#m.apps + 1] = { id = id, name = entry.name, playing = playing, muted = entry.muted,
                level = entry.volume / 100, percent = ctx.format.percent(math.round(entry.volume) / 100),
                symbol = if entry.muted then "speaker.slash.fill" else "speaker.wave.2.fill",
                mute = "volume app " .. id .. " mute", command = "volume app " .. id }
        end
    end
    return m
end

-- Local change: the volume follows the slider while it is dragged, with
-- keyed controls and subtle muted/max feedback on the right speaker glyph.
local function soundSliderRow(ctx, width: number, m)
    if not m.volume then
        return look.text{ text = "Unavailable", size = 13, color = "secondaryForeground" }
    end
    return look.volumeRow(ctx, { key = "sound", w = width, sliderW = math.max(80, width - 66), muteH = 22,
        muted = m.muted, mute = m.mute, level = m.level or 0 })
end

-- Local change: the optional width gets its own name, so the type checker
-- sees a plain number after the default is applied (also in audio.content).
function audio.level(ctx, requested: number?, m)
    local width: number = requested or look.width
    m = m or audio.state(ctx)
    local inner = width - 24
    return look.group{ w = width, gap = 6,
        look.panelTitle("Sound", inner),
        soundSliderRow(ctx, inner, m) }
end

-- Local change: the default input under the sound slider, as in Control
-- Center's Sound module: a mic button that mutes, and the input level while
-- the device has one (OmniWM's microphone feed; either control is nil when
-- the device lacks it, and with neither the section is left out).
local function microphoneRow(ctx, width: number)
    local mic = ctx.data.microphone
    if not mic or (mic.volume == nil and mic.muted == nil) then
        return nil
    end
    local muted = mic.muted == true
    local row = { w = width, gap = 8 }
    if mic.muted ~= nil then
        row[#row + 1] = look.button(if muted then "mic.slash.fill" else "mic.fill", "microphone mute",
            { key = "mic-mute", w = 22, h = 22, radius = 11, size = 13,
              fill = if muted then look.statusFill("error", "muted", ctx) else nil,
              hover = if muted then look.statusHover("error", "muted", ctx) else nil,
              pressFill = if muted then look.statusPress("error", "muted", ctx) else nil,
              color = if muted then look.statusInk("error", ctx) else "secondaryForeground",
              pulse = look.mutePulse(muted, "mic-mute"),
              help = if muted then "Unmute" else "Mute" })
    else
        row[#row + 1] = look.glyph{ name = "mic.fill", size = 13, w = 22, h = 22, color = "secondaryForeground" }
    end
    if mic.volume then
        local micLevel = drag.level(ctx.state, "micDrag", mic.volume / 100)
        local micDragging = drag.active(ctx.state, "micDrag")
        -- 22 pt button + two 8 pt gaps + 34 pt trailing mono percentage box.
        row[#row + 1] = look.slider(ctx, { key = "mic-volume", w = math.max(80, width - 72), h = 28,
            value = micLevel, muted = muted,
            dragging = micDragging,
            help = "Microphone input volume",
            onChange = drag.handler("micDrag", drag.setPercent("microphone"), true) })
        row[#row + 1] = ui.row{ w = 34, gap = 0,
            ui.box{ grow = 1 },
            look.text{ text = ctx.format.percent(micLevel), size = 11,
                weight = if micDragging then "semibold" else "regular", style = "mono",
                color = if micDragging then "foreground" else "secondaryForeground",
                animate = look.gentle } }
    else
        row[#row + 1] = look.text{ text = if muted then "Muted" else "On", size = 12,
            grow = 1, color = "secondaryForeground" }
    end
    return ui.column{ key = "microphone-section", w = width, gap = 4, center = false,
        look.sectionLabel("Microphone", width),
        ui.row(row) }
end

function audio.content(ctx, requested: number?, m)
    local width: number = requested or look.width
    m = m or audio.model(ctx)
    local rows = { key = "sound-rows", w = width, gap = 8, center = false, animate = look.gentle,
        ui.column{ key = "sound-header", w = width, gap = 4, center = false,
            look.panelTitle("Sound", width),
            soundSliderRow(ctx, width, m) } }

    local microphone = microphoneRow(ctx, width)
    if microphone then
        rows[#rows + 1] = microphone
    end

    if #m.outputs > 0 then
        local hasListening = false
        rows[#rows + 1] = look.divider(ctx, width)
        local outputs = { key = "outputs", w = width, gap = 2, center = false, animate = look.gentle,
            look.sectionLabel("Output", width) }
        for _, output in m.outputs do
            -- The AirPods row in use opens and closes its listening modes, as in
            -- the Sound menu; any other row switches the output to it.
            local listening = output.default and noise.reading(ctx) ~= nil
            if listening then
                hasListening = true
            end
            outputs[#outputs + 1] = look.listRow(ctx, { key = "output:" .. output.select, w = width,
                badge = look.badge(ctx, output.symbol, output.default, output.select),
                title = output.name, selected = output.default,
                subtitle = if listening then noise.subtitle(ctx) else nil,
                onClick = if listening then noise.toggle else output.select,
                trailing = if listening then { noise.chevron(ctx) } else nil,
                reserve = if listening then 32 else nil })
            if listening then
                outputs[#outputs + 1] = noise.section(ctx, width)
            end
        end
        if not hasListening then
            ctx.state.listeningOpen = nil
        end
        rows[#rows + 1] = ui.column(outputs)
    end

    if m.permission then
        rows[#rows + 1] = ui.box{ key = "perm-divider", w = width, animate = look.gentle,
            look.divider(ctx, width) }
        rows[#rows + 1] = ui.box{ key = "perm-prompt", w = width, animate = look.gentle,
            look.promptRow("Allow System Audio Recording to set app volumes", m.permission, width) }
    end

    if #m.apps > 0 then
        rows[#rows + 1] = ui.box{ key = "mixer-divider", w = width, animate = look.gentle,
            look.divider(ctx, width) }
        -- Keyed and animated, so it glides when the listening modes open above.
        local mixer = { key = "mixer", w = width, gap = 6, center = false, animate = look.gentle,
            look.sectionLabel("Applications", width) }
        for _, app in m.apps do
            local key = "volumeDrag:" .. app.id
            local level = drag.level(ctx.state, key, app.level)
            local dragging = drag.active(ctx.state, key)
            local rest = if app.playing then 1 else PAUSED
            -- A paused app's name dims with its icon. While its slider is
            -- dragged, the name crossfades in place to the live percentage,
            -- as the Sound slider's max glyph does.
            mixer[#mixer + 1] = ui.row{ key = "app:" .. app.id, w = width, h = 26, pad = 0, gap = 8,
                ui.icon{ app = app.id, w = 18, h = 18, opacity = rest, animate = look.gentle },
                ui.stack{ key = "app-label:" .. app.id, w = 78, h = 18,
                    look.text{ text = app.name, size = 12, w = 78, maxWidth = 78,
                        opacity = if dragging then 0 else rest, animate = look.gentle },
                    look.text{ text = ctx.format.percent(level), size = 11, weight = "semibold",
                        style = "mono", w = 78, color = "foreground", decorative = true,
                        opacity = if dragging then 1 else 0, animate = look.gentle } },
                look.slider(ctx, { key = "app-slider:" .. app.id, w = math.max(60, width - 142), h = 24,
                    trackH = 4, thumbW = 16, thumbH = 12,
                    value = level, muted = app.muted,
                    dragging = dragging,
                    help = app.name .. " volume",
                    onChange = drag.handler(key, drag.setPercent(app.command), true) }),
                look.muteButton(ctx, app.muted, app.mute, { key = "app-mute:" .. app.id, w = 22, h = 22 }, app.symbol) }
        end
        rows[#rows + 1] = ui.column(mixer)
    end
    rows[#rows + 1] = actions.row("gearshape", "Sound Settings…", audio.openSoundSettings :: any, width)
    return ui.column(rows)
end

-- Opens System Settings > Sound at its Output or Input tab: click
-- handlers, which OmniWM calls with the click's context and event, so
-- neither takes a tab name.
local SOUND_URL = "x-apple.systempreferences:com.apple.Sound-Settings.extension?"

function audio.openSoundSettings()
    omniwm.open(SOUND_URL .. "output")
end

function audio.openInputSettings()
    omniwm.open(SOUND_URL .. "input")
end

-- Percent per scroll step over a volume button in Mullion's pills.
local VOLUME_STEP = 2

-- Adds the volume button behaviour to a pill's props: scroll changes the
-- volume, click opens the sound panel, middle-click mutes or unmutes (as
-- the panel's mute button does).
-- inPlace: the click opens the panel as the pill's own popout, next to the
-- button (the widget's popout shows it when ctx.state.panel is "volume");
-- otherwise "shell trigger controls volume" opens it through controls.
-- hudKey: optional ctx.state key for transient scroll-HUD feedback (scroll-hud.luau).
function audio.volumeControls(props: { [any]: any }, inPlace: boolean?, hudKey: string?): { [any]: any }
    props.onClick = function(next, event)
        if event.button == "middle" then
            if inPlace then
                -- No panel named, so the click's popout stays closed.
                next.state.panel = nil
            end
            omniwm.run("volume mute")
        elseif inPlace then
            next.state.panel = "volume"
        else
            omniwm.run("shell trigger controls volume")
        end
    end
    props.popout = inPlace == true
    props.onScroll = function(next, event)
        local steps = audio.scroll(next, event, VOLUME_STEP)
        -- Without a known volume there is no number to show.
        if steps ~= 0 and hudKey ~= nil and type(next.data.volume) == "number" then
            scrollHud.step(next.state, hudKey, next.data.volume, steps * VOLUME_STEP)
        end
    end
    return props
end

return table.freeze(audio)
