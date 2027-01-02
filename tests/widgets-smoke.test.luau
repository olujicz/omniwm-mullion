-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Every widget of the style, components included, loads with the fake host
-- (tests/host.luau), and its render and popout run on an empty context (no
-- data yet, as right after OmniWM starts) without an error. Those without a
-- test of their own (mic, columns, tray) also draw some data. Run: just test, or
-- zsh tests/sources.zsh && luau tests/widgets-smoke.test.luau

local host = require("./host")
local glass = require("../styles/mullion/lib/mullion/glass")
local check = host.check

-- White ink at the given opacity on a Dark Mode capsule over a white
-- wallpaper (#F4F4F2), where the glass adds almost nothing and the capsule
-- is its tint composited over the wallpaper.
local function channel(v: number): number
    local c = v / 255
    return if c <= 0.03928 then c / 12.92 else ((c + 0.055) / 1.055) ^ 2.4
end
local function contrastOnBright(color: string?): number
    local fill = glass.props({}, nil).fill
    local alpha = (tonumber(fill:sub(8, 9), 16) :: number) / 255
    local grey = (tonumber(fill:sub(2, 3), 16) :: number) * alpha + 244 * (1 - alpha)
    local ink = tonumber(if color then color:match("^foreground/([%d.]+)$") else nil) or 1
    local text = 255 * ink + grey * (1 - ink)
    return (channel(text) + 0.05) / (channel(grey) + 0.05)
end

local widgets = host.widgets()
check("widgets found", #widgets > 0, true)
for _, name in { "mullion-privacy", "mullion-helper" } do
    check(name .. ": a component is found", table.find(widgets, name) ~= nil, true)
end

-- A context with the instance OmniWM gives a component.
local function context(data: { [string]: any }, options: { [string]: any }?)
    local ctx = host.ctx(data)
    ctx.instance = { options = options or {}, state = {}, provider = { status = "stopped", state = {} } }
    return ctx
end

for _, name in widgets do
    local ok, hooks = pcall(host.widget, name)
    check(name .. ": loads", if ok then true else hooks, true)
    if ok then
        for _, hook in { "render", "popout" } do
            if type(hooks[hook]) == "function" then
                local ran, err = pcall(hooks[hook], context({}))
                check(name .. ": " .. hook .. " on empty data", if ran then true else err, true)
            end
        end
    end
end

-- mic: with `separate`, a tile per device in use, the microphone's muting it.
do
    local SEPARATE = { separate = true }
    local tree = host.widget("mullion-privacy")
        .render(context({ privacy = { microphone = true, camera = true }, microphone = { muted = false } }, SEPARATE))
    check("mic: camera", host.find(tree, "camera") ~= nil, true)
    local tile = host.find(tree, "mic")
    check("mic: click mutes", tile and tile.onClick, "microphone mute")
    -- The right-click opens Sound settings. OmniWM drops a component's
    -- omniwm.open ("files_denied") unless its manifest asks for files.
    host.reset()
    tile.onRightClick(context({}), { button = "right", phase = "up" })
    check(
        "mic: right-click opens Input",
        host.calls[1] and host.calls[1][2],
        "x-apple.systempreferences:com.apple.Sound-Settings.extension?input"
    )
    local capabilities = host.manifest("mullion-privacy").capabilities
    check("mic: may open links", capabilities and capabilities.files, true)

    -- Without an input device OmniWM sends neither control, yet an app
    -- (Spotifast) can still count as using the microphone: no mic tile.
    local function tiles(data: { [string]: any }): (boolean, boolean)
        local drawn = host.widget("mullion-privacy").render(context(data, SEPARATE))
        return host.find(drawn, "mic") ~= nil, host.find(drawn, "camera") ~= nil
    end
    local micShown = tiles({ privacy = { microphone = true, camera = false }, microphone = {} })
    check("mic: no input device, no tile", micShown, false)
    local both, camera = tiles({ privacy = { microphone = true, camera = true }, microphone = {} })
    check("mic: no input device beside the camera", both, false)
    check("mic: camera stays without an input device", camera, true)
    local volumeOnly = tiles({ privacy = { microphone = true, camera = false }, microphone = { volume = 50 } })
    check("mic: volume but no mute still shows", volumeOnly, true)

    -- OmniWM after 0.9.7 also reports recording and location, and the apps.
    local function mic(privacy: any, options: { [string]: any }?, muted: boolean?): any
        return host.widget("mullion-privacy").render(
            context(
                { privacy = privacy, microphone = { muted = muted == true }, appearance = "dark" },
                options or SEPARATE
            )
        )
    end
    local function help(drawn: any, key: string): string?
        local found = host.find(drawn, key)
        return found and found.help
    end
    local everything = {
        microphone = true,
        camera = true,
        screenRecording = true,
        systemAudio = true,
        location = true,
        apps = { microphone = { "Zoom" }, camera = { "FaceTime", "Zoom" }, screenRecording = { "Zoom" } },
        recent = {},
    }
    local call = mic(everything)
    check("mic: names the microphone's app", help(call, "mic"), "Microphone in use: Zoom (click to mute)")
    check("mic: names the camera's apps", help(call, "camera"), "Camera in use: FaceTime, Zoom")
    check("mic: screen recording", help(call, "screenRecording"), "Screen recording in use: Zoom")
    check("mic: system audio without an app's name", help(call, "systemAudio"), "System audio recording in use")
    check("mic: location", help(call, "location"), "Location in use")
    check("mic: location only shows", host.find(call, "location").onClick, nil)

    local short = mic({ microphone = false, camera = false, apps = {}, recent = { location = { "Weather" } } })
    check("mic: a short use still shows", help(short, "location"), "Location just used: Weather")
    check("mic: a short use shows alone", host.find(short, "mic") or host.find(short, "camera"), nil)
    local off = mic({ microphone = false, camera = false, screenRecording = false, apps = {}, recent = {} })
    check("mic: nothing in use, no pill", off.w, 0)
    local unknown = mic({ microphone = true, camera = false })
    check("mic: 0.9.7 reports no apps", help(unknown, "mic"), "Microphone in use (click to mute)")
    check("mic: 0.9.7 reports no location", host.find(unknown, "location"), nil)

    -- By default one tile stands for all: the microphone, with a dot per
    -- color for the others and every one of them in its tooltip.
    check("mic: together unless asked", host.manifest("mullion-privacy").options.separate.default, false)
    local together = mic(everything, {})
    local lead = host.find(together, "mic")
    check("mic: together, the click mutes", lead and lead.onClick, "microphone mute")
    check(
        "mic: together, the tooltip lists all",
        lead and lead.help,
        "Microphone in use: Zoom (click to mute)\nCamera in use: FaceTime, Zoom\nScreen recording in use: Zoom\n"
            .. "System audio recording in use\nLocation in use"
    )
    local marks = host.find(together, "dots")
    check("mic: together, recording shares a dot", marks and #marks, 3)
    local mutedLead = host.find(mic(everything, {}, true), "mic")
    check(
        "mic: together, still says muted",
        mutedLead and mutedLead.help:match("^[^\n]+"),
        "Microphone muted (click to unmute)"
    )
    local watching = mic({ microphone = false, camera = true, systemAudio = true, apps = {}, recent = {} }, {})
    local camera1 = host.find(watching, "camera")
    check(
        "mic: without a microphone the camera leads",
        camera1 and camera1.help,
        "Camera in use\nSystem audio recording in use"
    )
    check("mic: and has nothing to click", camera1 and camera1.onClick, nil)
    check("mic: alone, no dots", host.find(mic({ microphone = true, camera = false }, {}), "dots"), nil)
end

-- columns: a bar per Niri column; a click focuses its focused window, or
-- else its first.
do
    local windows = {
        { id = "a", name = "A", column = 1 },
        { id = "b", name = "B", column = 2 },
        { id = "c", name = "C", column = 2, focused = true },
    }
    local tree = host.widget("mullion-columns").render(context({
        barWindowLayout = true,
        bar = { style = {}, workspaces = { { focused = true, windows = windows } } },
    }))
    local first, second = host.find(tree, "column-1"), host.find(tree, "column-2")
    check("columns: first", first and first.onClick, "window focus a")
    check("columns: stacked", second and second.onClick, "window focus c")
    check("columns: names", second and second.help, "Column 2: B, C")
    check("columns: right-click opens the menu", second and second.onRightClick, "ui.popout")
    local menu = host.widget("mullion-columns").popout(context({}))
    check(
        "columns: menu sets the centering",
        host.find(menu, "center-on-overflow") and host.find(menu, "center-on-overflow").onClick,
        "set-center-focused-column on-overflow"
    )
    -- Panes are small windows, not the filled round-ended bars of a pause
    -- glyph: window corners, wider than a bar, outlined when idle.
    local pane = first and first[1]
    check("columns: pane corners", pane and pane.radius, 2)
    check("columns: pane width", pane and pane.w, 6)
    check("columns: idle pane outlined", pane and pane.fill == nil and pane.borderWidth == 1, true)
    check("columns: idle outline 3:1 over white", pane and contrastOnBright(pane.border) >= 3, true)
    -- A wrapped short row starts at the left, under the first column: five
    -- columns at three a row pad the last row with a blank. One row stays
    -- centred, without blanks.
    local four = {}
    for index = 1, 5 do
        four[index] = { id = "w" .. index, name = "W" .. index, focused = index == 4 }
    end
    local wrapped = host.widget("mullion-columns").render(
        context({ barWindowLayout = true, bar = { style = {}, workspaces = { { focused = true, windows = four } } } })
    )
    check("columns: short row padded", host.find(wrapped, "column-pad-3") ~= nil, true)
    check("columns: three a row on a 32 pt tile", host.find(wrapped, "column-pad-2"), nil)
    check(
        "columns: one row unpadded",
        host.find(tree, "column-pad-3") == nil and host.find(tree, "column-pad-2") == nil,
        true
    )
end

-- columns: how many columns a row holds follows the round tile's width, not
-- the row's height. Three columns stay on one row on the 44 and 40 pt bars'
-- tiles (34 and 30 pt); a 24 pt tile wraps them.
do
    local three = {}
    for index = 1, 3 do
        three[index] = { id = "w" .. index, name = "W" .. index }
    end
    local prevWidth = host.look.pillWidth
    local function wraps(width: number): boolean
        host.look.pillWidth = function()
            return width
        end
        local tree = host.widget("mullion-columns").render(context({
            barWindowLayout = true,
            bar = { style = {}, workspaces = { { focused = true, windows = three } } },
        }))
        return host.find(tree, "column-pad-2") ~= nil
    end
    check("columns: three a row on a 34 pt tile", wraps(34), false)
    check("columns: three a row on a 30 pt tile", wraps(30), false)
    check("columns: two a row on a 24 pt tile", wraps(24), true)
    host.look.pillWidth = prevWidth
end

-- columns: OmniWM numbers only windows that share a column; a window alone
-- in its column is still a column, after the one before it.
do
    local function render(windows)
        return host.widget("mullion-columns").render(context({
            barWindowLayout = true,
            bar = { style = {}, workspaces = { { focused = true, windows = windows } } },
        }))
    end
    local single = render({ { id = "a", name = "A" }, { id = "b", name = "B", focused = true } })
    check(
        "columns: lone windows",
        single and host.find(single, "column-2") and host.find(single, "column-2").onClick,
        "window focus b"
    )
    local mixed = render({
        { id = "a", name = "A" },
        { id = "b", name = "B", column = 2 },
        { id = "c", name = "C", column = 2 },
        { id = "d", name = "D" },
        { id = "e", name = "E", column = 4 },
        { id = "f", name = "F", column = 4 },
        { id = "g", name = "G", floating = true },
    })
    local third, fourth = host.find(mixed, "column-3"), host.find(mixed, "column-4")
    check("columns: lone after a stack", third and third.help, "Column 3: D")
    check("columns: stack after a lone one", fourth and fourth.help, "Column 4: E, F")
    check("columns: no floating column", host.find(mixed, "column-5"), nil)
end

-- tray: opens the Hidden Bar, with how many items it hides.
do
    local tree = host.widget("mullion-tray")
        .render(context({ hiddenBar = { available = true, enabled = true, items = { {}, {}, {} } } }))
    local tile = tree[1]
    check("tray: click", tile and tile.onClick, "hidden-bar panel")
    check("tray: count", tile and tile[2] and tile[2].text, "3")
    local empty = host.widget("mullion-tray")
        .render(context({ hiddenBar = { available = true, enabled = true, items = {} } }))
    check("tray: nothing hidden, no tile", empty.w == 0 and empty.h == 0, true)
    local function kept(hiddenBar): any
        return host.widget("mullion-tray").render(context({ hiddenBar = hiddenBar, settings = { showEmpty = true } }))
    end
    local tile0 = kept({ available = true, enabled = true, items = {} })[1]
    check("tray: kept while empty, click", tile0 and tile0.onClick, "hidden-bar panel")
    check("tray: kept while empty, no count", tile0 and tile0[2], nil)
    local offBar = kept({ available = true, enabled = false, items = {} })
    check("tray: Hidden Bar off, no tile", offBar.w == 0 and offBar.h == 0, true)
end

-- notifications: the count under the bell is drawn like the tray's, in the
-- captions' ink. secondaryForeground was 3.4:1 on light glass.
do
    local ctx = host.ctx({ appearance = "dark" })
    local style = host.lib("notification-style")
    local tile = style.bar(ctx, { { name = "bell", size = 16 }, { text = "120" } })[1]
    local count = tile and tile[2]
    check("notifications: count", count and count.text, "99+")
    check("notifications: count's ink", count and count.color, glass.CAPTION_COLOR)
    check("notifications: count unsmoothed in Dark Mode", count and count.fontSmoothing, false)
    local hidden = { available = true, enabled = true, items = { {} } }
    local tray = host.widget("mullion-tray").render(context({ hiddenBar = hidden }))[1]
    check("tray: count's ink", tray and tray[2] and tray[2].color, glass.CAPTION_COLOR)
end

-- A tile the macOS menu bar replaces takes no room: OmniWM leaves no gap for
-- a 0×0 widget, where a 1×1 anchor added a gap beside the clock.
do
    local hidden = host.ctx({
        vars = {
            ["mullion.menubar"] = host.encode({
                at = host.now,
                items = {},
            }),
        },
    })
    local power = host.widget("mullion-power").render(hidden)
    check("power hidden: no room", power and power.w == 0 and power.h == 0, true)
    local cc = host.lib("mullion/pills").controlCenterBar(hidden, { symbol = "switch.2" })
    check("control center: shows beside the menu bar's", cc and cc.w ~= 0, true)
end

-- System Stats' bar button is an invisible 1x1 anchor for its panel: it
-- takes no clicks or tooltip (Control Center opens the stats).
do
    local ctx = host.ctx({})
    ctx.data.bar.style.statsButton = true
    ctx.data.bar.island = "all"
    local anchor = host.widget("system-stats").render(ctx)
    check("stats anchor: no click", anchor and anchor.onClick, nil)
    check("stats anchor: no tooltip", anchor and anchor.help, nil)
end

local SYSTEM = {
    host = { name = "Studio Mac", chip = "Apple M4", model = "Mac16,10", os = "27.3" },
    uptime = 90000,
    memory = { pressure = "normal", used = 1, total = 2 },
    disk = { used = 1, total = 2 },
    displays = {},
}
-- Its header opens Activity Monitor, also before the Mac's details arrive.
for _, loaded in { false, true } do
    local ctx = host.ctx({ cpu = 42, memory = 50, disk = 60, system = if loaded then SYSTEM else nil })
    local function opens(node: any): boolean
        if type(node) ~= "table" then
            return false
        elseif node[2] == "notifications open com.apple.ActivityMonitor" then
            return true
        end
        for _, child in ipairs(node) do
            if opens(child) then
                return true
            end
        end
        return false
    end
    check("stats: Activity Monitor, details " .. tostring(loaded), opens(host.widget("system-stats").popout(ctx)), true)
end
-- A bare "12m" beside the chip's name would not read as the uptime.
do
    local function says(node: any): boolean
        if type(node) ~= "table" then
            return false
        elseif type(node.text) == "string" and string.find(node.text, "Apple M4 · Up 1d", 1, true) then
            return true
        end
        for _, child in ipairs(node) do
            if says(child) then
                return true
            end
        end
        return false
    end
    local ctx = host.ctx({ cpu = 42, memory = 50, disk = 60, system = SYSTEM })
    check("stats: the uptime is labeled", says(host.widget("system-stats").popout(ctx)), true)
end

host.done("widgets-smoke")
