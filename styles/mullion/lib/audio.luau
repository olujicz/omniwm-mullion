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

-- Local change: the volume follows the slider while it is dragged.
local function soundSliderRow(ctx, width: number, m)
    if not m.volume then
        return look.text{ text = omniwm.l10n("Unavailable"), size = 13, color = "secondaryForeground" }
    end
    return ui.row{ w = width, gap = 8,
        look.muteButton(m.muted, m.mute, { w = 18, h = 22, radius = 9 }),
        look.slider(ctx, { w = math.max(80, width - 54), h = 24, trackH = 5, thumbW = 22, thumbH = 15,
            value = drag.level(ctx.state, "volumeDrag", m.level or 0), muted = m.muted,
            dragging = drag.active(ctx.state, "volumeDrag"),
            onChange = drag.handler("volumeDrag", drag.setPercent("volume"), true) }),
        look.glyph{ name = "speaker.wave.3.fill", size = 14, w = 20, h = 18, color = "secondaryForeground" } }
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

function audio.content(ctx, requested: number?, m)
    local width: number = requested or look.width
    m = m or audio.model(ctx)
    local rows = { w = width, gap = 8, center = false,
        ui.column{ w = width, gap = 4, center = false,
            look.text{ text = omniwm.l10n("Sound"), size = 13, weight = "semibold", maxWidth = width },
            soundSliderRow(ctx, width, m) } }

    if #m.outputs > 0 then
        rows[#rows + 1] = look.divider(ctx, width)
        local outputs = { w = width, gap = 2, center = false,
            look.text{ text = omniwm.l10n("Output"), size = 12, weight = "semibold", color = "secondaryForeground" } }
        for _, output in m.outputs do
            outputs[#outputs + 1] = ui.row(look.pressable({ w = width, gap = 10, pad = 3, radius = look.radius(10),
                hover = look.hover, onClick = output.select,
                ui.stack{ w = 26, h = 26, radius = 13,
                    fill = if output.default then "accent" else "foreground/0.12",
                    look.glyph{ name = output.symbol, size = 13, w = 15, h = 15,
                        color = if output.default then "accentForeground" else "secondaryForeground" } },
                look.text{ text = output.name, size = 13, grow = 1, maxWidth = width - 44,
                    weight = if output.default then "medium" else "regular" } }, 0.98))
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
            mixer[#mixer + 1] = ui.row{ w = width, gap = 8,
                ui.icon{ app = app.id, w = 18, h = 18, opacity = if app.playing then 1 else 0.6 },
                look.text{ text = app.name, size = 12, w = 78, maxWidth = 78 },
                look.slider(ctx, { w = math.max(60, width - 146), h = 22, trackH = 4.5, thumbW = 18, thumbH = 12,
                    value = drag.level(ctx.state, key, app.level), muted = app.muted,
                    dragging = drag.active(ctx.state, key),
                    onChange = drag.handler(key, drag.setPercent(app.command), true) }),
                look.muteButton(app.muted, app.mute, { w = 22, h = 22 }, app.symbol) }
        end
        rows[#rows + 1] = ui.column(mixer)
    end
    return ui.column(rows)
end

return table.freeze(audio)
