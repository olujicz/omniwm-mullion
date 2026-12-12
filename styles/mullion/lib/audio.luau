-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
-- Copyright (C) 2026 olujicz
--
-- Modified by olujicz: 2026-12-07 to 2026-12-11.
-- OmniWM's Default lib/audio.luau with local changes:
-- * the headphone kinds' symbols are their own table, audio.HEADPHONES,
--   which Mullion's controls pill reads too;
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
-- * scrolling counts steps with util.scrollSteps (lib/mullion/util.luau), so
--   a mouse wheel notch is one step however small macOS makes its delta.

local look = require("./look")
local drag = require("./mullion/slider-drag")
local noise = require("./mullion/noise-control")
local util = require("./mullion/util")

local audio = {}
local PRECISE_POINTS_PER_STEP = 12
local TRANSPORT = {
    builtin = "laptopcomputer", usb = "cable.connector", bluetooth = "headphones", hdmi = "display",
    displayport = "display", airplay = "airplayaudio", thunderbolt = "bolt.horizontal",
}
-- Local change: the headphone kinds are their own table, which Mullion's
-- controls pill reads too (lib/mullion/devices.luau).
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
    for _, entry in if apps then apps.apps else {} do
        if entry.playing or entry.muted or entry.volume < 100 then
            local id = entry.id
            m.apps[#m.apps + 1] = { id = id, name = entry.name, playing = entry.playing, muted = entry.muted,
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
              fill = if muted then look.statusFill("error", "muted") else nil,
              hover = if muted then "error/0.26" else nil,
              pressFill = if muted then "error/0.32" else nil,
              color = if muted then "error" else "secondaryForeground",
              pulse = look.mutePulse(muted, "mic-mute"),
              help = if muted then "Unmute" else "Mute" })
    else
        row[#row + 1] = look.glyph{ name = "mic.fill", size = 13, w = 22, h = 22, color = "secondaryForeground" }
    end
    if mic.volume then
        local micLevel = drag.level(ctx.state, "micDrag", mic.volume / 100)
        local micDragging = drag.active(ctx.state, "micDrag")
        -- 22 pt button + two 8 pt gaps + 34 pt trailing mono percentage box.
        row[#row + 1] = look.slider(ctx, { key = "mic-volume", w = math.max(80, width - 72), h = 24,
            value = micLevel, muted = muted,
            dragging = micDragging,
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
            outputs[#outputs + 1] = look.listRow{ key = "output:" .. output.select, w = width,
                badge = look.badge(output.symbol, output.default, output.select),
                title = output.name, selected = output.default,
                onClick = if listening then noise.toggle else output.select,
                trailing = if listening then { noise.chevron(ctx) } else nil,
                reserve = if listening then 32 else nil }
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
            mixer[#mixer + 1] = ui.row{ key = "app:" .. app.id, w = width, h = 26, pad = 0, gap = 8,
                ui.icon{ app = app.id, w = 18, h = 18, opacity = if app.playing then 1 else 0.6,
                    animate = look.gentle },
                look.text{ text = app.name, size = 12, w = 78, maxWidth = 78 },
                look.slider(ctx, { key = "app-slider:" .. app.id, w = math.max(60, width - 142), h = 22,
                    trackH = 4, thumbW = 16, thumbH = 12,
                    value = drag.level(ctx.state, key, app.level), muted = app.muted,
                    dragging = drag.active(ctx.state, key),
                    onChange = drag.handler(key, drag.setPercent(app.command), true) }),
                look.muteButton(app.muted, app.mute, { key = "app-mute:" .. app.id, w = 22, h = 22 }, app.symbol) }
        end
        rows[#rows + 1] = ui.column(mixer)
    end
    return ui.column(rows)
end

return table.freeze(audio)
