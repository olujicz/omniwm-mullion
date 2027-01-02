-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for the tooltips of the Controls capsule (styles/mullion/widgets/
-- controls): each says the state, then what a click or scroll does, in at
-- most 75 characters (HIG > Offering help).
-- Run: zsh tests/sources.zsh && luau tests/controls-widget.test.luau

local host = require("./host")
local controls = host.widget("mullion-controls")

local MAX = 75

local function help(data: { [string]: any }, key: string): string
    local tree = controls.render(host.ctx(data))
    local tile = host.find(tree, key)
    assert(tile, "no tile " .. key)
    local text = tile.help
    host.check(key .. ": help is short", (utf8.len(text) or #text) <= MAX, true)
    return text
end

local ctx = host.ctx()
local pct80 = ctx.format.percent(0.8)
local pct60 = ctx.format.percent(0.6)
local pct40 = ctx.format.percent(0.4)

-- The Mac's own battery: level, and charging when it is.
host.check("battery charging", help({ battery = 80, charging = true }, "battery"), "Battery " .. pct80 .. ", charging")
host.check("battery", help({ battery = 80 }, "battery"), "Battery " .. pct80)

-- A peripheral on a Mac without a battery, by its name.
local airpods = { { name = "AirPods", connected = true, battery = 60 } }
host.check("peripheral", help({ bluetooth = { devices = airpods } }, "battery"), "AirPods " .. pct60)

-- Volume: the level, then what scroll and right-click do.
local ACTION = "Scroll to change, right-click for outputs"
host.check("volume known", help({ volume = 40 }, "volume"), "Volume " .. pct40 .. ". " .. ACTION)
host.check("volume unknown", help({}, "volume"), "Volume. " .. ACTION)
host.check("volume muted", help({ volume = 40, muted = true }, "volume"), "Muted. " .. ACTION)
host.check(
    "volume bluetooth",
    help({ volume = 40, outputs = { { id = "1", name = "Beats", default = true, transport = "bluetooth" } } }, "volume"),
    "Beats · Volume " .. pct40 .. ". " .. ACTION
)
host.check(
    "volume bluetooth muted",
    help({
        volume = 40,
        muted = true,
        outputs = { { id = "1", name = "Beats", default = true, transport = "bluetooth" } },
    }, "volume"),
    "Beats · Muted. " .. ACTION
)

-- A long device name is cut, not the action.
do
    local long = string.rep("Zoran's very long headphones ", 3)
    local text = help(
        { volume = 40, outputs = { { id = "1", name = long, default = true, transport = "bluetooth" } } },
        "volume"
    )
    host.check("long name: action kept", string.find(text, ACTION, 1, true) ~= nil, true)
    local batt = help({ bluetooth = { devices = { { name = long, connected = true, battery = 60 } } } }, "battery")
    host.check("long battery name: cut", string.find(batt, "…", 1, true) ~= nil, true)
end

-- A long name that is not valid UTF-8 (a stray continuation byte first) is
-- cut by bytes, not an error.
do
    local bad = "\x80" .. string.rep("Headphones ", 8)
    local ok, tree = pcall(
        controls.render,
        host.ctx({ bluetooth = { devices = { { name = bad, connected = true, battery = 60 } } } })
    )
    host.check("bad UTF-8 name: renders", ok, true)
    local tile = ok and host.find(tree, "battery")
    host.check("bad UTF-8 name: cut", tile and string.find(tile.help, "…", 1, true) ~= nil, true)
end

-- While the scroll HUD shows the number, the same action.
do
    local hudCtx = host.ctx({ volume = 40 })
    local node = host.find(controls.render(hudCtx), "volume")
    node.onScroll(hudCtx, { dy = 1 })
    local shown = host.find(controls.render(hudCtx), "volume")
    host.check("volume hud: action", string.find(shown.help or "", ACTION, 1, true) ~= nil, true)
    host.check("volume hud: short", #shown.help <= MAX, true)
    hudCtx.format = table.clone(hudCtx.format)
    hudCtx.format.percent = function(fraction: number)
        return string.format("%d %%", math.round(fraction * 100))
    end
    local localized = host.find(controls.render(hudCtx), "volume")
    host.check("volume hud: locale's percentage", string.find(localized.help, "%d %%%.") ~= nil, true)
end

-- With the volume unknown, a scroll shows no made-up number.
do
    local unknown = host.ctx({})
    local node = host.find(controls.render(unknown), "volume")
    node.onScroll(unknown, { dy = 1 })
    host.check("volume unknown: no hud", host.find(controls.render(unknown), "volume-hud"), nil)
    host.reset()
end

-- Middle-click mutes or unmutes without opening the panel; click opens it.
do
    host.reset()
    local clickCtx = host.ctx({ volume = 40 })
    local tile = host.find(controls.render(clickCtx), "volume")
    tile.onClick(clickCtx, { button = "middle", phase = "up" })
    host.check("volume middle-click: one command", #host.calls, 1)
    host.check("volume middle-click: mutes", host.calls[1] and host.calls[1][2], "volume mute")
    host.check("volume middle-click: no panel", clickCtx.state.panel, nil)
    clickCtx.state.panel = "wifi"
    tile.onClick(clickCtx, { button = "middle", phase = "up" })
    host.check("volume middle-click: open panel kept", clickCtx.state.panel, "wifi")
    host.reset()
    tile.onClick(clickCtx, { button = "left", phase = "up" })
    host.check("volume click: no command", #host.calls, 0)
    host.check("volume click: sound panel", clickCtx.state.panel, "volume")
    host.reset()
end

-- Two layouts of one language get OmniWM's same three letters; the tile and
-- the menu tell them apart.
do
    local serbian = { id = "com.apple.keylayout.Serbian", name = "Serbian", short = "SER" }
    local latin = { id = "com.apple.keylayout.Serbian-Latin", name = "Serbian (Latin)", short = "SER" }
    local function shown(layout: any): string
        local tree = controls.render(host.ctx({
            inputSource = { id = layout.id, name = layout.name, short = "SER", sources = { serbian, latin } },
        }))
        return host.find(tree, "layout-label").text
    end
    host.check("layout: Serbian", shown(serbian), "СР")
    host.check("layout: Serbian (Latin)", shown(latin), "SR")
    local menuCtx =
        host.ctx({ inputSource = { id = latin.id, name = latin.name, short = "SER", sources = { serbian, latin } } })
    menuCtx.state.panel = "layout"
    local seen = {}
    local function walk(node: any)
        if type(node) == "table" then
            if type(node.text) == "string" then
                seen[node.text] = true
            end
            for _, child in node do
                walk(child)
            end
        end
    end
    walk(controls.popout(menuCtx))
    host.check("layout menu: both labels", seen["СР"] and seen["SR"], true)
    host.check("layout menu: no shared label", seen["SER"], nil)
    local labels = host.lib("mullion/util").layoutLabels
    local de = labels {
        { id = "a", name = "German", short = "GER" },
        { id = "b", name = "German (Austria)", short = "GER" },
        { id = "c", name = "German (Austria)", short = "GER" },
        { id = "d", name = "U.S.", short = "US" },
    }
    host.check("layout: others by their last word", de.a .. " " .. de.b .. " " .. de.c .. " " .. de.d, "GER GEA G2 US")
    host.check("layout: one of a language keeps its label", labels({ latin })[latin.id], "SER")
end

-- On a vertical bar the layout keycap's tile is as tall as the volume tile,
-- so it sits as far from the capsule's top as the speaker does from its
-- bottom (it was shorter, and hugged the top).
do
    local sources = { { id = "us", name = "U.S.", short = "US" }, { id = "de", name = "German", short = "DE" } }
    local tree =
        controls.render(host.ctx({ inputSource = { id = "us", name = "U.S.", short = "US", sources = sources } }))
    local layout, volume = host.find(tree, "layout"), host.find(tree, "volume")
    assert(layout and volume, "no layout or volume tile")
    host.check("layout tile: as tall as volume", layout.h, volume.h)
    -- The keycap weighs no more than the round symbols: narrower, softer.
    local function cap(node: any): any
        if type(node) ~= "table" then
            return nil
        end
        if node.border == "foreground/0.28" and node.borderWidth == 1 then
            return node
        end
        for _, child in node do
            local found = cap(child)
            if found then
                return found
            end
        end
        return nil
    end
    local keycap = cap(layout)
    host.check("keycap: neutral", keycap and keycap.fill, nil)
    host.check("keycap: soft outline", keycap ~= nil, true)
    host.check("keycap: narrow", keycap and keycap.w / keycap.h <= 1.4, true)
end

-- Triggers select the panel on every bar and toggle controls once.
do
    host.reset()
    host.clock = 100
    for _, panel in { "wifi", "bluetooth", "batteries", "volume", "extras" } do
        local barA, barB = host.ctx({}), host.ctx({})
        controls.trigger(barA, { name = panel })
        controls.trigger(barB, { name = panel })
        host.fire()
        host.check("trigger " .. panel .. ": bar A panel", barA.state.panel, panel)
        host.check("trigger " .. panel .. ": bar B panel", barB.state.panel, panel)
        host.check("trigger " .. panel .. ": toggles once", #host.calls, 1)
        host.check("trigger " .. panel .. ": command", host.calls[1][2], "shell toggle mullion-controls")
        host.reset()
        host.clock += 1
    end
end

-- With several displays the panel opens on the one with focus, whichever bar
-- hears of the shortcut first; with none focused, on one of them.
do
    local function bar(focused: boolean): any
        return host.ctx({
            bar = { style = {}, workspaces = { { id = "1", focused = true } } },
            workspaces = { { id = "1", focused = focused } },
        })
    end
    host.clock += 10
    host.reset()
    local other, focused = bar(false), bar(true)
    -- Drawn last, so the focused bar toggles at once (util.panelToggle).
    other.state.panel = "wifi"
    controls.popout(other)
    controls.trigger(other, { name = "wifi" })
    host.check("displays: not on the other one", #host.calls, 0)
    controls.trigger(focused, { name = "wifi" })
    host.check("displays: on the focused one", #host.calls, 1)
    host.fire()
    host.check("displays: once", #host.calls, 1)

    host.clock += 10
    host.reset()
    controls.trigger(bar(false), { name = "wifi" })
    controls.trigger(bar(false), { name = "wifi" })
    host.fire()
    host.check("displays: none focused, once", #host.calls, 1)
    host.reset()

    -- Another panel's shortcut while one is open switches it: the open panel
    -- redraws with the new one, and a toggle would close it. The bar with
    -- the panel is drawn before the focused one hears of the shortcut.
    host.clock += 10
    other.state.panel = "wifi"
    controls.popout(other)
    host.clock += 10
    controls.trigger(other, { name = "volume" })
    controls.popout(other)
    controls.trigger(focused, { name = "volume" })
    host.fire()
    host.check("open panel: switched, not closed", #host.calls, 0)
    host.check("open panel: the new one", other.state.panel, "volume")
    -- The same shortcut again closes it.
    host.clock += 10
    controls.trigger(other, { name = "volume" })
    controls.popout(other)
    controls.trigger(focused, { name = "volume" })
    host.fire()
    host.check("open panel: same shortcut closes", #host.calls, 1)
    -- Closed (nothing redraws), another one opens.
    host.clock += 10
    host.reset()
    controls.trigger(other, { name = "batteries" })
    controls.trigger(focused, { name = "batteries" })
    host.fire()
    host.check("closed panel: another opens", #host.calls, 1)
    host.reset()
end

-- Bluetooth icon in the System capsule: off splits the rune around a diagonal
-- slash; on-idle keeps the full rune dimmed; connected is full strength, no dot.
do
    local gauges = host.lib("mullion/gauges")
    local pills = host.lib("mullion/pills")
    local btLib = host.lib("bluetooth")
    local prevBtState = btLib.state
    local prevBtIcon = host.look.bluetoothIcon
    host.look.bluetoothIcon = pills.bluetoothIcon
    local function renderBt(state: { power: boolean, connected: number, help: string })
        btLib.state = function()
            return state
        end
        local tree = controls.render(host.ctx({ settings = { bluetooth = "show" } }))
        return host.find(tree, "bluetooth")
    end

    local off = renderBt({ power = false, connected = 0, help = "Bluetooth: Off" })
    local offRune = host.find(off, "bt-rune")
    local offSlash = host.find(off, "bt-slash")
    host.check("bluetooth off: gapped rune", offRune and offRune.d, gauges.BT_RUNE_OFF)
    host.check("bluetooth off: slash present", offSlash and offSlash.d, gauges.BT_SLASH)
    host.check("bluetooth off: no connected dot", host.find(off, "bt-connected-dot"), nil)

    local idle = renderBt({ power = true, connected = 0, help = "Bluetooth: On" })
    local idleRune = host.find(idle, "bt-rune")
    host.check("bluetooth on-idle: full rune", idleRune and idleRune.d, gauges.BT_RUNE)
    host.check("bluetooth on-idle: dimmed color", idleRune and idleRune.border, "foreground/0.45")
    host.check("bluetooth on-idle: no slash", host.find(idle, "bt-slash"), nil)
    host.check("bluetooth on-idle: no connected dot", host.find(idle, "bt-connected-dot"), nil)

    local conn = renderBt({ power = true, connected = 1, help = "Bluetooth: 1 connected" })
    local connRune = host.find(conn, "bt-rune")
    host.check("bluetooth connected: full rune", connRune and connRune.d, gauges.BT_RUNE)
    host.check("bluetooth connected: full vibrancy", connRune and connRune.border, "foreground/0.96")
    host.check("bluetooth connected: no slash", host.find(conn, "bt-slash"), nil)
    -- No badge: connection shows through the rune's strength alone (2026-12-18).
    host.check("bluetooth connected: no dot", host.find(conn, "bt-connected-dot"), nil)

    btLib.state = prevBtState
    host.look.bluetoothIcon = prevBtIcon
end

-- AirPods listening modes: the tick moves only when OmniWM took the Flex
-- command, which it refuses with an error after too many.
do
    host.reset()
    local noise = host.lib("mullion/noise-control")
    local listening = host.lib("mullion/listening")
    local pods = host.ctx({
        outputs = {
            { id = "1", name = "AirPods Pro", default = true, transport = "bluetooth", kind = "airpodspro" },
        },
        vars = {
            ["mullion.airpods"] = host.encode({
                device = "AirPods Pro",
                mode = "off",
                modes = { "off", "transparency" },
                at = host.now,
            }),
            ["mullion.airpodsCommands"] = host.encode({ version = 2, at = host.now }),
        },
    })
    pods.state.listeningOpen = true
    local row = host.find(noise.section(pods, 300), "mode:transparency")
    host.flexLeft = 0
    host.check("noise: refused command", (pcall(row.onClick, pods)), false)
    host.check("noise: refused, no tick", listening.shown(pods, listening.reading(pods), "mode"), "off")
    host.reset()
    row.onClick(pods)
    host.check("noise: taken, ticked", listening.shown(pods, listening.reading(pods), "mode"), "transparency")
end

-- The clock's rule above the date is as firm as the bar's other rules, also
-- over app windows (auto-hide).
do
    local glass = host.lib("mullion/glass")
    local bar =
        host.ctx({ clock = "09:41", date = "Thu 17 Dec", bar = { style = { vertical = true, autoHide = true } } })
    local pills = host.lib("mullion/pills")
    local rule = nil
    local shown =
        pills.clockBar(bar, { time = "09:41", date = "Thu 17 Dec", hour = "09", minute = "41", showDate = true })
    local function walk(node)
        if type(node) ~= "table" then
            return
        end
        if node.decorative and node.fill then
            rule = node
        end
        for _, child in ipairs(node) do
            walk(child)
        end
    end
    walk(shown)
    -- Hour and minute share one size, in rows as tall as it, so they group
    -- tighter than the time does with the date.
    local hourDigit = host.find(host.find(shown, "hour"), "digit:1")
    local minuteDigit = host.find(host.find(shown, "minute"), "digit:1")
    host.check("clock: one size", hourDigit and minuteDigit and hourDigit.h == minuteDigit.h, true)
    host.check("clock: row as tall as the size", hourDigit and hourDigit.h, math.round(16 * glass.pillWidth(bar) / 32))
    host.check("clock: over a window", glass.overWindow(bar), true)
    host.check("clock: rule", rule and rule.fill, glass.ruleFor(bar))
    -- A capsule's hairline is firmer than a panel's, or Dark Mode loses it.
    host.check("capsule rule: firmer in Dark Mode", glass.ruleFor(host.ctx({})), "foreground/0.28")
end

-- The capsule's tiles are as tall as they are wide on every vertical bar, so
-- each highlight is a circle (it was a flattened oval), and they touch, which
-- keeps the symbols close. The keycap is 17 pt tall with 4 pt corners, and the battery ring's symbol half
-- the ring (visual review 2026-12-18).
do
    local data = {
        volume = 40,
        battery = 80,
        inputSource = { short = "US", name = "U.S.", sources = { { id = "us" }, { id = "de" } } },
    }
    local tree = controls.render(host.ctx(data))
    local size = host.look.pillWidth()
    local battery, layout = host.find(tree, "battery"), host.find(tree, "layout")
    -- The fake look has one width; give it the real one at each bar size.
    local fakeWidth = host.look.pillWidth
    for _, height in { 40, 44, 48, 50 } do
        data.bar = { style = { height = height, vertical = true } }
        local at = host.ctx(data)
        local side = host.lib("mullion/glass").pillWidth(at)
        host.look.pillWidth = function()
            return side
        end
        local bar = controls.render(at)
        for _, key in { "volume", "battery", "layout" } do
            local tile = host.find(bar, key)
            local name = "round highlight: " .. key .. " at " .. height
            host.check(name, tile and `{tile.w} {tile.h} {tile.radius}`, `{side} {side} {side / 2}`)
        end
    end
    host.look.pillWidth = fakeWidth
    data.bar = nil
    local function gapOf(node: any): number?
        for _, child in ipairs(node) do
            if type(child) == "table" then
                if child.key == "volume" then
                    return node.gap
                end
                local found = gapOf(child)
                if found then
                    return found
                end
            end
        end
        return nil
    end
    host.check("tiles touch on a vertical bar", gapOf(tree), 0)
    local function first(node, test)
        if type(node) ~= "table" then
            return nil
        end
        if test(node) then
            return node
        end
        for _, child in ipairs(node) do
            local found = first(child, test)
            if found then
                return found
            end
        end
        return nil
    end
    local keycap = first(layout, function(n)
        return n.border == "foreground/0.28"
    end)
    host.check("keycap height", keycap and keycap.h, math.round(15 * size / 32))
    -- On a horizontal bar a two-letter layout's highlight is at least as wide
    -- as its round neighbours': it was a tall, narrow capsule.
    data.bar = { style = { vertical = false } }
    local level = host.find(controls.render(host.ctx(data)), "layout")
    host.check("layout: round highlight on a horizontal bar", level and (level.w or 0) >= size, true)
    host.check("keycap radius", keycap and keycap.radius, 4)
    -- The label is nudged to the keycap's optical centre.
    local label = host.find(layout, "layout-label")
    host.check("keycap label centred", label and label.dx == 0.5 and label.dy == -0.5, true)
    -- A three-letter layout widens the keycap to fit, within the tile.
    local wide = host.find(
        controls.render(
            host.ctx({ inputSource = { short = "ABC", name = "ABC", sources = { { id = "abc" }, { id = "de" } } } })
        ),
        "layout"
    )
    local wideCap = first(wide, function(n)
        return n.border == "foreground/0.28"
    end)
    local wideLabel = host.find(wide, "layout-label")
    local need = host.lib("mullion/glass")
        .textWidth(host.ctx({}), "ABC", wideLabel.size, "semibold", wideLabel.size * 0.62) + 6
    host.check("keycap fits three letters", wideCap and wideCap.w >= math.min(size - 2, need), true)
    host.check("keycap stays in the tile", wideCap and wideCap.w <= size - 2, true)
    host.check("keycap three letters wider", wideCap and keycap and wideCap.w > keycap.w, true)
    local gauges = host.lib("mullion/gauges")
    local glyph = first(battery, function(n)
        return type(n.name) == "string" and type(n.size) == "number"
    end)
    -- The battery's ring is a step smaller than the meeting countdown's, so
    -- it does not outweigh the symbols beside it.
    local ringSize = math.max(20, gauges.compactRingSize(size) - 2)
    local ring = host.find(battery, "battery-ring")
    host.check("battery ring size", ring and ring.w, ringSize)
    -- At 1x the ring snaps to whole pixels, which undid a 2 pt step.
    local coarse = host.ctx({ battery = 80, bar = { scale = 1, style = { vertical = true } } })
    local coarseRing = host.find(controls.render(coarse), "battery-ring")
    host.check("battery ring size at 1x", coarseRing and coarseRing.w, math.max(20, gauges.compactRingSize(size) - 4))
    host.check("battery glyph", glyph and glyph.size, math.max(10, math.round(ringSize * 0.5)))
end

-- Tiles set to "more" wait behind the chevron at the
-- capsule's end; its click, or "shell trigger mullion-controls more", shows them.
do
    local data = { volume = 40, battery = 80, settings = { volume = "more" } }
    local moreCtx = host.ctx(data)
    local tree = controls.render(moreCtx)
    host.check("more: volume hidden", host.find(tree, "volume"), nil)
    host.check("more: battery kept", host.find(tree, "battery") ~= nil, true)
    local chevron = host.find(tree, "more")
    assert(chevron, "no more tile")
    host.check("more: says", chevron.help, "Show volume")
    host.check("more: hit target", chevron.h >= 20, true)
    host.check("more: no hover plate", chevron.hover, nil)
    local function dyIn(node: any): number?
        if type(node) ~= "table" then
            return nil
        end
        if node.dy then
            return node.dy
        end
        for _, child in node do
            local found = dyIn(child)
            if found then
                return found
            end
        end
        return nil
    end
    local upright = controls.render(
        host.ctx({ volume = 40, battery = 80, settings = { volume = "more" }, bar = { style = { vertical = true } } })
    )
    host.check("more: 2 pt lower when closed on a vertical bar", dyIn(host.find(upright, "more")), 2)
    local level = controls.render(
        host.ctx({ volume = 40, battery = 80, settings = { volume = "more" }, bar = { style = { vertical = false } } })
    )
    host.check("more: not nudged on a horizontal bar", dyIn(host.find(level, "more")), nil)
    moreCtx.state.more = true
    local openTree = controls.render(moreCtx)
    local open = host.find(openTree, "more")
    host.check("more: not nudged when open", dyIn(open), nil)
    host.check("more: no plate when open", open and open.fill, nil)
    moreCtx.state.more = nil
    -- A click on More grows the tiles behind it in; the rest of the capsule
    -- keeps animating to the new layout.
    local toggle = host.find(controls.render(moreCtx), "more")
    moreCtx.state.moreHover = true
    toggle.onClick(moreCtx)
    local moved = controls.render(moreCtx)
    host.check("more click: the shown tile grows in", host.find(moved, "volume").appear ~= nil, true)
    host.check("more click: other tiles animate", host.find(moved, "battery").animate ~= "none", true)
    host.check("more click: the chevron animates", host.find(moved, "more").animate ~= "none", true)
    host.check("more click: the capsule animates", moved.animate ~= "none", true)
    -- The pointer is still on the chevron: no other tile lights up until it
    -- leaves.
    local held = controls.render(moreCtx)
    host.check("more click: no stray hover", host.find(held, "battery").hover, nil)
    host.check("more click: shown tile no stray hover", host.find(held, "volume").hover, nil)
    -- OmniWM ends the chevron's hover by itself after the click, from the
    -- stale pointer: that end changes nothing.
    host.find(held, "more").onHover(moreCtx, { phase = "ended" })
    local stale = controls.render(moreCtx)
    host.check("more stale end: still no stray hover", host.find(stale, "battery").hover, nil)
    host.check("more stale end: chevron stays lit", moreCtx.state.moreHover, true)
    host.find(stale, "more").onHover(moreCtx, { phase = "began" })
    host.find(stale, "more").onHover(moreCtx, { phase = "ended" })
    host.check("more left: hover back", host.find(controls.render(moreCtx), "battery").hover ~= nil, true)
    -- One quick jump away gives the chevron no event of its own. After the
    -- click: its stale end, then `events` on the battery tile.
    local function jump(events: { { phase: string, wait: number, tile: string? } }, rest: number)
        local c = host.ctx(data)
        host.find(controls.render(c), "more").onHover(c, { phase = "began" })
        host.find(controls.render(c), "more").onClick(c)
        host.find(controls.render(c), "more").onHover(c, { phase = "ended" })
        for _, event in events do
            host.fire(event.wait)
            local tile = host.find(controls.render(c), event.tile or "battery")
            if tile.onHover then
                tile.onHover(c, { phase = event.phase })
            end
        end
        host.fire(rest)
        return c.state.moreHover == true, host.find(controls.render(c), "battery").hover ~= nil
    end
    local glowing, back = jump({ { phase = "began", wait = 0 } }, 60)
    host.check("more: resting on it, it stays lit", glowing, true)
    host.check("more: resting on it, no stray hover", back, false)
    glowing, back = jump({ { phase = "began", wait = 0 }, { phase = "ended", wait = 5 } }, 1)
    host.check("more: a jump off the bar lets go", glowing, false)
    host.check("more: a jump off the bar, hover back", back, true)
    glowing, back = jump({ { phase = "began", wait = 5 } }, 0)
    host.check("more: a jump to another tile lets go", glowing, false)
    host.check("more: a jump to another tile, hover back", back, true)
    -- Too soon after the click to be sure, so it lets go a moment later.
    glowing, back = jump({ { phase = "began", wait = 0.1 } }, 1)
    host.check("more: a quick jump to another tile lets go", glowing, false)
    host.check("more: a quick jump to another tile, hover back", back, true)
    glowing, back = jump({
        { phase = "began", wait = 0 },
        { phase = "ended", wait = 0.1 },
        { phase = "began", wait = 0, tile = "volume" },
    }, 1)
    host.check("more: a quick jump past the stale tile lets go", glowing, false)
    host.check("more: a quick jump past the stale tile, hover back", back, true)
    glowing, back = jump({}, 1)
    host.check("more: nothing hovered lets go", glowing, false)
    -- OmniWM refuses a decorative element with a handler, and shows a warning
    -- triangle in place of the whole capsule.
    local layouts = { { id = "us", name = "U.S.", short = "US" }, { id = "de", name = "German", short = "DE" } }
    local divided = host.ctx({
        volume = 40,
        battery = 80,
        settings = { volume = "more" },
        inputSource = { id = "us", name = "U.S.", short = "US", sources = layouts },
    })
    host.find(controls.render(divided), "more").onClick(divided)
    local divider = host.find(controls.render(divided), "controls-divider")
    host.check("more click: the divider is drawn", divider ~= nil, true)
    host.check("more click: no handler on the divider", divider and divider.onHover, nil)
    moreCtx.state.more = nil
    host.check("more: no plate when closed", chevron.fill, nil)
    host.check("more: no press plate", chevron.pressFill, nil)
    -- Hovered, the chevron brightens and steps 1 pt up, the way it points.
    local hoverCtx = host.ctx({
        volume = 40,
        battery = 80,
        settings = { volume = "more" },
        bar = { style = { vertical = true } },
    })
    local idle = host.find(controls.render(hoverCtx), "more")
    assert(idle and idle.onHover, "no hover handler")
    idle.onHover(hoverCtx, { phase = "began" })
    local lit = host.find(controls.render(hoverCtx), "more")
    host.check("more: steps up on hover", dyIn(lit), 1)
    idle.onHover(hoverCtx, { phase = "ended" })
    host.check("more: settles after hover", dyIn(host.find(controls.render(hoverCtx), "more")), 2)
    local function inkIn(node: any): string?
        if type(node) ~= "table" then
            return nil
        end
        if node.name and node.color then
            return node.color
        end
        for _, child in node do
            local found = inkIn(child)
            if found then
                return found
            end
        end
        return nil
    end
    host.check("more: quieter ink than the tiles", inkIn(chevron), "foreground/0.62")
    -- Alone, the round orb stays centred.
    local lone = controls.render(host.ctx({
        volume = 40,
        settings = { volume = "more", battery = "hide" },
        bar = { style = { vertical = true } },
    }))
    host.check("more: a lone orb is not nudged", dyIn(host.find(lone, "more")), nil)
    -- The capsule's rule is a crisp 1 pt, not a hairline that reads as a gap.
    -- The divider parts the input tiles from the battery and volume (the
    -- list's gap and center fields were counted as tiles, so it went missing).
    local sources = { { id = "us", name = "U.S.", short = "US" }, { id = "de", name = "German", short = "DE" } }
    local split = controls.render(host.ctx({
        volume = 40,
        battery = 80,
        inputSource = { id = "us", name = "U.S.", short = "US", sources = sources },
        bar = { style = { vertical = true } },
    }))
    local sequence = {}
    for _, item in ipairs(split) do
        sequence[#sequence + 1] = type(item) == "table" and item.key or "?"
    end
    host.check("divider: after the input tiles", table.concat(sequence, ","), "layout,controls-divider,battery,volume")
    local glass = host.lib("mullion/glass")
    local gauges = host.lib("mullion/gauges")
    host.check("divider: 1 pt across", glass.insetRule(host.ctx({}), 36, false).h, 1)
    host.check("divider: 1 pt upright", glass.insetRule(host.ctx({}), 36, true).w, 1)
    -- Popovers a shade lighter, capsules a shade denser over the wallpaper.
    host.check("popover tint: lighter", glass.popoverTint(host.ctx({})), "background/0.22")
    local capsule = glass.props({}, host.ctx({}))
    host.check("capsule tint: denser", capsule.fill, "#2C2C2EB8")
    -- The low-volume speaker sits further right, its faint waves firmer.
    local quiet = gauges.speakerIcon(10, false, 20, "foreground")
    host.check("speaker: optical shift at low volume", quiet[1].dx, 20 * (0.14 - 0.10 * 0.1))
    host.check("speaker: ghost waves at 0.28", quiet[4].opacity, 0.28)
    -- The Bluetooth rune stays centred, connected or not, in light mode too.
    local pills = host.lib("mullion/pills")
    local bt = pills.bluetoothIcon(host.ctx({}), { power = true, connected = 1 })
    host.check("bluetooth: connected rune centred", bt[1].dx, nil)
    host.check("bluetooth: rune alone", bt[2], nil)
    -- Light mode draws symbols at foreground/0.80, which the old idle colour
    -- matched, so connected and idle looked the same there.
    local light = host.ctx({})
    light.data.appearance = "light"
    local lightConn = pills.bluetoothIcon(light, { power = true, connected = 1 })[1].border
    local lightIdle = pills.bluetoothIcon(light, { power = true, connected = 0 })[1].border
    local function alpha(c: string): number
        return tonumber(string.match(c, "/([%d.]+)$")) or 1
    end
    host.check("bluetooth: light idle clearly dimmer", alpha(lightConn) - alpha(lightIdle) >= 0.25, true)
    -- The chevron leads the capsule (its top on a vertical bar), pointing the
    -- way the capsule grows; expanded, the tiles open before it, so it stays.
    local order = {}
    local function walk(node: any)
        if type(node) ~= "table" then
            return
        end
        if type(node.key) == "string" then
            order[#order + 1] = node.key
        end
        for _, child in ipairs(node) do
            walk(child)
        end
    end
    walk(tree)
    local firstTile = nil
    for _, key in order do
        if key == "more" or key == "battery" or key == "volume" then
            firstTile = key
            break
        end
    end
    host.check("more: chevron first", firstTile, "more")
    chevron.onClick(moreCtx, { button = "left", phase = "up" })
    tree = controls.render(moreCtx)
    host.check("more: volume shown", host.find(tree, "volume") ~= nil, true)
    host.check("more: says less", host.find(tree, "more").help, "Hide volume")
    order = {}
    walk(tree)
    local tiles = {}
    for _, key in order do
        if key == "more" or key == "battery" or key == "volume" then
            tiles[#tiles + 1] = key
        end
    end
    host.check("more: opens before the chevron", table.concat(tiles, ","), "volume,more,battery")
    local both = host.ctx({
        volume = 40,
        battery = 80,
        settings = { volume = "more", layout = "more", batteries = "more" },
        inputSource = {
            id = "us",
            name = "U.S.",
            short = "US",
            sources = { { id = "us", name = "U.S.", short = "US" }, { id = "de", name = "German", short = "DE" } },
        },
    })
    host.check(
        "more: names them",
        host.find(controls.render(both), "more").help,
        "Show keyboard layout, batteries and volume"
    )
    local alone = host.find(controls.render(host.ctx({ volume = 40, settings = { volume = "more" } })), "more")
    host.check("more: alone is round", alone.w == alone.h, true)
    local aloneCtx = host.ctx({ volume = 40, settings = { volume = "more" } })
    local closed = host.find(controls.render(aloneCtx), "more")
    closed.onClick(aloneCtx, { button = "left", phase = "up" })
    local opened = host.find(controls.render(aloneCtx), "more")
    host.check("more: alone keeps its size open", opened.h, closed.h)
    -- With nothing behind it, the chevron forgets it was open.
    local staleCtx = host.ctx({ volume = 40, settings = { volume = "more" } })
    staleCtx.state.more = true
    staleCtx.data.settings = { volume = "show" }
    controls.render(staleCtx)
    staleCtx.data.settings = { volume = "more" }
    host.check("more: forgets it was open", host.find(controls.render(staleCtx), "volume"), nil)
    controls.trigger(moreCtx, { name = "more" })
    host.check("more: trigger hides", host.find(controls.render(moreCtx), "volume"), nil)

    -- "hide" leaves a tile out, expanded or not, with no chevron for it.
    local hideCtx = host.ctx({ volume = 40, settings = { volume = "hide" } })
    host.check("hide: volume gone", host.find(controls.render(hideCtx), "volume"), nil)
    host.check("hide: no chevron", host.find(controls.render(hideCtx), "more"), nil)
    hideCtx.state.more = true
    host.check("hide: gone expanded", host.find(controls.render(hideCtx), "volume"), nil)

    -- System Stats opens from Control Center and Live alerts, not the capsule.
    local statsCtx = host.ctx({ volume = 40, settings = { stats = "show" } })
    statsCtx.state.more = true
    host.check("stats: not a capsule tile", host.find(controls.render(statsCtx), "stats"), nil)

    -- Everything shown: no chevron.
    host.check("more: none set", host.find(controls.render(host.ctx({ volume = 40 })), "more"), nil)

    -- Low devices come out from behind More; the Mac's battery, not low, stays.
    local low = { { name = "Mouse", connected = true, battery = 5 } }
    local lowTree =
        controls.render(host.ctx({ battery = 80, bluetooth = { devices = low }, settings = { batteries = "more" } }))
    host.check("more: low device out", host.find(lowTree, "battery-low-Mouse") ~= nil, true)
    host.check("more: mac battery hidden", host.find(lowTree, "battery"), nil)
    local lowMac = controls.render(host.ctx({ battery = 5, settings = { batteries = "more" } }))
    host.check("more: low mac battery out", host.find(lowMac, "battery") ~= nil, true)
    local lowHidden =
        controls.render(host.ctx({ battery = 80, bluetooth = { devices = low }, settings = { batteries = "hide" } }))
    host.check("hide: low device stays out", host.find(lowHidden, "battery-low-Mouse"), nil)
    local function phone(charging: boolean): any
        return controls.render(host.ctx({
            battery = 80,
            settings = { batteries = "more" },
            vars = {
                ["mullion.idevices"] = host.encode({
                    at = host.now,
                    devices = {
                        { name = "iPhone", kind = "iphone", level = 5, charging = charging },
                    },
                }),
            },
        }))
    end
    host.check("more: low phone out", host.find(phone(false), "battery-low-iPhone") ~= nil, true)
    host.check("more: charging phone stays in", host.find(phone(true), "battery-low-iPhone"), nil)
    host.reset()
end

-- Wi-Fi and Bluetooth on "show" go behind More while the macOS menu bar
-- shows them, and come out again while Wi-Fi is off or not connected.
do
    local menu = host.encode({ at = host.now, items = { wifi = true, bluetooth = false } })
    local wifiData = { power = true, connected = true, ssid = "Home", rssi = -50 }
    local function tree(settings, data)
        return controls.render(
            host.ctx({ wifi = data or wifiData, vars = { ["mullion.menubar"] = menu }, settings = settings })
        )
    end
    host.check("show: in menu bar, under More", host.find(tree({}), "wifi"), nil)
    host.check("show: chevron", host.find(tree({}), "more") ~= nil, true)
    host.check("bogus choice: show", host.find(tree({ wifi = "always" }), "wifi"), nil)
    host.check("no reading: kept", host.find(controls.render(host.ctx({ wifi = wifiData })), "wifi") ~= nil, true)
    host.check("off: out from under More", host.find(tree({}, { power = false }), "wifi") ~= nil, true)
    host.check(
        "not connected: out",
        host.find(tree({ wifi = "more" }, { power = true, connected = false }), "wifi") ~= nil,
        true
    )
    host.check("off, hidden: stays out", host.find(tree({ wifi = "hide" }, { power = false }), "wifi"), nil)
    host.reset()
end

-- Bluetooth waits behind More by default: its panel cannot connect devices,
-- so the tile earns less room than Wi-Fi (2026-12-18).
do
    local btLib = host.lib("bluetooth")
    local prevBtState = btLib.state
    btLib.state = function()
        return { power = true, connected = 0, help = "Bluetooth: On" }
    end
    local tucked = controls.render(host.ctx({}))
    host.check("bluetooth default: behind More", host.find(tucked, "bluetooth"), nil)
    host.check("bluetooth default: chevron", host.find(tucked, "more") ~= nil, true)
    local shown = controls.render(host.ctx({ settings = { bluetooth = "show" } }))
    host.check("bluetooth on show: in the capsule", host.find(shown, "bluetooth") ~= nil, true)
    btLib.state = prevBtState
    host.reset()
end

-- The divider moves with the tiles around it. Without its own animate it
-- jumps to its new place while the capsule and the other tiles spring, and
-- slides across them.
do
    local divider = host.find(
        controls.render(host.ctx({
            volume = 40,
            battery = 80,
            inputSource = { short = "US", name = "U.S.", sources = { { id = "us" }, { id = "de" } } },
            bar = { style = { vertical = true } },
        })),
        "controls-divider"
    )
    host.check("divider animates", divider and divider.animate ~= nil and divider.animate ~= "none", true)
end

-- A bare "shell toggle mullion-controls", before any tile chose a panel, opens Sound:
-- a nil popout failed the widget and pushed the capsule off the bar.
do
    host.reset()
    local bare = controls.popout(host.ctx({ volume = 40 }))
    host.check("bare toggle: a panel", type(bare), "table")
    local unknown = host.ctx({ volume = 40 })
    unknown.state.panel = "nope"
    host.check("unknown panel: a panel", type(controls.popout(unknown)), "table")
    -- The Outputs and Input Source menus return nil with no entries.
    for _, panel in { "outputs", "layout" } do
        local empty = host.ctx({ volume = 40, audioOutputs = {}, inputSource = { id = "", sources = {} } })
        empty.state.panel = panel
        host.check(panel .. " with no entries: a panel", type(controls.popout(empty)), "table")
    end
    host.reset()
end

host.done("controls-widget")
