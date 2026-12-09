-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM

local look = require("./look")
local drag = require("./mullion/slider-drag")

local audio = {}
local PRECISE_POINTS_PER_STEP = 12
local TRANSPORT = {
    builtin = "laptopcomputer", usb = "cable.connector", bluetooth = "headphones", hdmi = "display",
    displayport = "display", airplay = "airplayaudio", thunderbolt = "bolt.horizontal",
}
local DEVICE = {
    airpods = "airpods", airpodspro = "airpodspro", airpodsmax = "airpodsmax", beats = "beats.headphones",
    headphones = "headphones", speaker = "hifispeaker", display = "tv", airplay = "airplayaudio",
}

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

function audio.scroll(ctx, event, step: number?)
    local delta = if event.precise then event.dy / PRECISE_POINTS_PER_STEP else event.dy
    local total = ctx.state.scroll or 0
    if total * delta < 0 then
        total = 0
    end
    total += delta
    local steps = if total >= 0 then math.floor(total) else math.ceil(total)
    ctx.state.scroll = total - steps
    if steps ~= 0 then
        local size = step or tonumber((ctx.data.settings or {}).step) or 6.25
        omniwm.run(string.format("volume %s %g", if steps > 0 then "up" else "down", math.abs(steps) * size))
    end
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
        return look.text{ text = omniwm.l10n("Unavailable"), size = 13, color = "secondaryForeground" }
    end
    local level = drag.level(ctx.state, "volumeDrag", m.level or 0)
    return ui.row{ w = width, gap = 8,
        look.muteButton(m.muted, m.mute, { key = "sound-mute", w = 18, h = 22, radius = 9 }),
        look.slider(ctx, { key = "sound-volume", w = math.max(80, width - 54), h = 24, trackH = 4,
            thumbW = 20, thumbH = 16, value = level, muted = m.muted,
            dragging = drag.active(ctx.state, "volumeDrag"),
            onChange = drag.handler("volumeDrag", drag.setPercent("volume"), true) }),
        look.glyph{ key = "sound-max", name = "speaker.wave.3.fill", size = 14, w = 20, h = 18,
            color = "secondaryForeground",
            opacity = if m.muted then 0.38 else 1,
            animate = look.gentle,
            pulse = if not m.muted and level >= 0.995 then look.bounce("sound-max") else nil } }
end

-- Local change: the optional width gets its own name, so the type checker
-- sees a plain number after the default is applied (also in audio.content).
function audio.level(ctx, requested: number?, m)
    local width: number = requested or look.width
    m = m or audio.state(ctx)
    local inner = width - 24
    return look.group{ w = width, gap = 6,
        look.text{ text = omniwm.l10n("Sound"), size = 13, weight = "semibold", maxWidth = inner },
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
            { key = "mic-mute", w = 18, h = 22, radius = 9, size = 12,
              fill = if muted then "error/0.18" else nil,
              color = if muted then "error" else "secondaryForeground",
              pulse = look.mutePulse(muted, "mic-mute"),
              help = if muted then omniwm.l10n("Unmute") else omniwm.l10n("Mute") })
    else
        row[#row + 1] = look.glyph{ name = "mic.fill", size = 12, w = 18, h = 22, color = "secondaryForeground" }
    end
    if mic.volume then
        local micLevel = drag.level(ctx.state, "micDrag", mic.volume / 100)
        row[#row + 1] = look.slider(ctx, { key = "mic-volume", w = math.max(80, width - 64), h = 24, trackH = 4,
            thumbW = 20, thumbH = 16, value = micLevel, muted = muted,
            dragging = drag.active(ctx.state, "micDrag"),
            onChange = drag.handler("micDrag", drag.setPercent("microphone"), true) })
        row[#row + 1] = look.text{ text = ctx.format.percent(micLevel), size = 11, w = 30,
            color = "secondaryForeground", reserve = ctx.format.percent(1) }
    else
        row[#row + 1] = look.text{ text = if muted then omniwm.l10n("Muted") else omniwm.l10n("On"), size = 12,
            grow = 1, color = "secondaryForeground" }
    end
    return ui.column{ key = "microphone-section", w = width, gap = 4, center = false,
        look.text{ text = omniwm.l10n("Microphone"), size = 12, weight = "semibold", color = "secondaryForeground" },
        ui.row(row) }
end

function audio.content(ctx, requested: number?, m)
    local width: number = requested or look.width
    m = m or audio.model(ctx)
    local rows = { w = width, gap = 8, center = false,
        ui.column{ w = width, gap = 4, center = false,
            look.text{ text = omniwm.l10n("Sound"), size = 13, weight = "semibold", maxWidth = width },
            soundSliderRow(ctx, width, m) } }

    local microphone = microphoneRow(ctx, width)
    if microphone then
        rows[#rows + 1] = microphone
    end

    if #m.outputs > 0 then
        rows[#rows + 1] = look.divider(ctx, width)
        local outputs = { w = width, gap = 2, center = false,
            look.text{ text = omniwm.l10n("Output"), size = 12, weight = "semibold", color = "secondaryForeground" } }
        for _, output in m.outputs do
            outputs[#outputs + 1] = ui.row(look.presence(look.pressable({ key = "output:" .. output.select,
                w = width, gap = 10, pad = 3, radius = look.radius(10),
                hover = look.hover, onClick = output.select,
                look.badge(output.symbol, output.default, output.select),
                look.text{ text = output.name, size = 13, grow = 1, maxWidth = width - 44,
                    weight = if output.default then "medium" else "regular" } }, 0.98)))
        end
        rows[#rows + 1] = ui.column(outputs)
    end

    if m.permission then
        rows[#rows + 1] = look.divider(ctx, width)
        rows[#rows + 1] = ui.row(look.pressable({ w = width, gap = 8, pad = 6, radius = look.radius(12),
            hover = look.hover, onClick = m.permission,
            look.glyph{ name = "lock.fill", w = 16, h = 16, color = "secondaryForeground" },
            look.text{ text = omniwm.l10n("Allow System Audio Recording to set app volumes"), size = 12,
                maxWidth = width - 36, lines = 2 } }, 0.98))
    end

    if #m.apps > 0 then
        rows[#rows + 1] = look.divider(ctx, width)
        local mixer = { w = width, gap = 6, center = false,
            look.text{ text = omniwm.l10n("Applications"), size = 12, weight = "semibold", color = "secondaryForeground" } }
        for _, app in m.apps do
            local key = "volumeDrag:" .. app.id
            mixer[#mixer + 1] = ui.row(look.presence({ key = "app:" .. app.id, w = width, gap = 8,
                ui.icon{ app = app.id, w = 18, h = 18, opacity = if app.playing then 1 else 0.6,
                    animate = look.gentle },
                look.text{ text = app.name, size = 12, w = 78, maxWidth = 78 },
                look.slider(ctx, { key = "app-slider:" .. app.id, w = math.max(60, width - 146), h = 22,
                    trackH = 4, thumbW = 16, thumbH = 12,
                    value = drag.level(ctx.state, key, app.level), muted = app.muted,
                    dragging = drag.active(ctx.state, key),
                    onChange = drag.handler(key, drag.setPercent(app.command), true) }),
                look.muteButton(app.muted, app.mute, { key = "app-mute:" .. app.id, w = 22, h = 22 }, app.symbol) }))
        end
        rows[#rows + 1] = ui.column(mixer)
    end
    return ui.column(rows)
end

return table.freeze(audio)
