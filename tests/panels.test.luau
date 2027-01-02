-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- The panels no other test draws with data: Reminders in the calendar
-- panel, Batteries, Bluetooth and Wi-Fi. What each shows when, and what its
-- rows do. Run: just test, or
-- zsh tests/sources.zsh && luau tests/panels.test.luau

local host = require("./host")
local check = host.check
local glass = host.lib("mullion/glass")

-- Every text drawn in a tree, joined with "|", in order.
local function texts(tree: any): string
    local found = {}
    local function walk(node: any)
        if type(node) ~= "table" then
            return
        end
        for _, key in { "text", "title", "subtitle" } do
            if type(node[key]) == "string" then
                table.insert(found, node[key])
            end
        end
        for _, child in node do
            if type(child) == "table" then
                walk(child)
            elseif
                type(child) == "string"
                and child ~= node.kind
                and child ~= node.text
                and child ~= node.title
                and child ~= node.subtitle
            then
                -- look.promptRow(text, command, …) and look.panelTitle(text, …)
                table.insert(found, child)
            end
        end
    end
    walk(tree)
    return table.concat(found, "|")
end

local function has(name: string, tree: any, text: string, want: boolean?)
    check(name, string.find(texts(tree), text, 1, true) ~= nil, want ~= false)
end

-- The first node holding exactly this text, for its colour.
local textNode = host.text

local function color(tree: any, text: string): string?
    local node = textNode(tree, text)
    return node and node.color
end

-- Whether a node in the tree has exactly this tooltip.
local function helped(tree: any, help: string): boolean
    if type(tree) ~= "table" then
        return false
    elseif tree.help == help then
        return true
    end
    for _, child in tree do
        if helped(child, help) then
            return true
        end
    end
    return false
end

-- The first node that does something on a click with this help text.
local function button(tree: any, help: string): any
    if type(tree) ~= "table" then
        return nil
    elseif tree.help == help and tree.onClick then
        return tree
    end
    for _, child in tree do
        local found = button(child, help)
        if found then
            return found
        end
    end
    return nil
end

local function context(data: { [string]: any }): any
    local ctx = host.ctx(data)
    ctx.format = {
        date = function(t: number, format: string?): string
            -- As OmniWM: local time, and a template it puts in the locale's
            -- own order (here German), never the order it was written in.
            return (
                os.date(
                    if format == "yyyyMMdd"
                        then "%d.%m.%Y"
                        elseif format == "jmm" then "%H:%M"
                        elseif format == "EEEdMMM" then "%d.%m"
                        else "%d.%m %H:%M",
                    t
                )
            ) :: string
        end,
        percent = function(v: number): string
            return string.format("%d%%", math.round(v * 100))
        end,
        number = function(v: number, digits: number): string
            return string.format("%." .. digits .. "f", v)
        end,
        measure = function(text: string): number
            return #text * 7
        end,
    }
    return ctx
end

-- The time of a local date (os.time reads a table as UTC in Luau).
local function at(year: number, month: number, day: number, hour: number): number
    local utc = os.time({ year = year, month = month, day = day, hour = hour })
    return utc - (os.time(os.date("*t", utc) :: any) - utc)
end

-- ---- Reminders ----

do
    local reminders = host.lib("mullion/reminders")
    local DAY = 86400
    local noon = at(2026, 12, 7, 12)
    local midnight = noon - DAY / 2
    local real = host.now
    host.now = noon
    local function item(id: string, due: number?, more: { [string]: any }?): any
        local made: { [string]: any } = {
            id = id,
            title = "Task " .. id,
            due = due,
            allDay = false,
            list = "Home",
            color = "#FF0000FF",
            priority = 0,
            canComplete = true,
        }
        for key, value in more or ({} :: { [string]: any }) do
            made[key] = value
        end
        return made
    end
    local function draw(items: { any }, more: { [string]: any }?): (any, any)
        local data: { [string]: any } = { access = "full", items = items }
        for key, value in more or ({} :: { [string]: any }) do
            data[key] = value
        end
        local ctx = context({ reminders = data, settings = { reminders = 5 } })
        return reminders.section(ctx, 300), ctx
    end

    check("reminders: no data, no section", reminders.section(context({}), 300), nil)
    check(
        "reminders: turned off",
        reminders.section(context({ reminders = { access = "full", items = {} }, settings = { reminders = 0 } }), 300),
        nil
    )
    has("reminders: asks for access", draw({}, { access = "notDetermined" }), "reminders authorize")
    -- A failed read says so in words, without "Nothing due today" above it.
    local failed = draw({}, { error = "read_failed" })
    has("reminders: read failed, in words", failed, "Couldn't read Reminders")
    has("reminders: read failed, not none due", failed, "Nothing due today", false)
    has("reminders: no raw code", failed, "read_failed", false)
    -- On light glass the system red is too faint for small text.
    local light = context({
        appearance = "light",
        reminders = { access = "full", items = {}, error = "read_failed" },
        settings = { reminders = 5 },
    })
    check("reminders: read failed, light", color(reminders.section(light, 300), "Couldn't read Reminders"), "#9E0010")
    -- OmniWM keeps an action's error until the next action ends: a tick
    -- made after it survives the next draw.
    do
        local due = { item("a", noon - 60) }
        local _, c = draw(due, { error = "save_failed" })
        c.state.completing = { a = { due = noon - 60, at = host.clock } }
        c.data.reminders = { access = "full", items = due, error = "save_failed" }
        reminders.section(c, 300)
        check("reminders: old error keeps a new tick", c.state.completing.a ~= nil, true)
        -- That action failing the same way sends nothing: the wait ends it.
        host.clock += 6
        reminders.section(c, 300)
        check("reminders: same error, tick ends", c.state.completing.a, nil)
    end
    has("reminders: refused, opens settings", draw({}, { access = "denied" }), "reminders settings")
    has("reminders: none due", draw({ item("z", noon + DAY), item("u", nil) }), "Nothing due today")

    local tree = draw({
        item("old", noon - DAY),
        item("late", noon - 60),
        item("soon", noon + 60),
        item("tomorrow", noon + DAY),
        item("undated", nil),
    })
    check("reminders: overdue from before", host.find(tree, "reminder:old") ~= nil, true)
    -- The row makes room for the 15 pt ring, not its 20 pt target, so the ring
    -- sits on the panel's text edge.
    local ring = host.find(tree, "reminder:old")[1]
    check("reminders: ring on the text edge", ring.w, 15)
    check("reminders: 20 pt target", ring[1].w, 20)
    check("reminders: later today", host.find(tree, "reminder:soon") ~= nil, true)
    check("reminders: not tomorrow's", host.find(tree, "reminder:tomorrow"), nil)
    check("reminders: not undated ones", host.find(tree, "reminder:undated"), nil)
    local function whenColor(id: string, when: string): any
        local node = textNode(host.find(tree, "reminder:" .. id), when)
        return node and node.color
    end
    check(
        "reminders: overdue in red, with its day",
        whenColor("old", os.date("%d.%m %H:%M", noon - DAY) :: string),
        "error"
    )
    check("reminders: overdue today in red", whenColor("late", "11:59"), "error")
    check("reminders: not yet due in grey", whenColor("soon", "12:01"), glass.SECONDARY_TEXT)
    has("reminders: one list, not named", tree, "Home", false)

    tree = draw({ item("a", midnight, { allDay = true, priority = 1 }), item("b", noon, { list = "Work" }) })
    check(
        "reminders: all day today is not overdue",
        color(host.find(tree, "reminder:a"), "Today"),
        glass.SECONDARY_TEXT
    )
    has("reminders: priority", host.find(tree, "reminder:a"), "!!!")
    has("reminders: two lists, named", host.find(tree, "reminder:b"), " · Work")

    -- Over the limit: the rest is in Reminders.
    local many = {}
    for index = 1, 7 do
        many[index] = item(tostring(index), noon + index)
    end
    tree = draw(many)
    check("reminders: up to the option", host.find(tree, "reminder:6"), nil)
    has("reminders: the rest counted", tree, "2 more in Reminders…")
    host.reset()
    host.find(tree, "reminders-more").onClick()
    check("reminders: more opens the app", host.calls[1] and host.calls[1][1], "open")

    -- Completing one: ticked at once, and asked for.
    local ctx
    tree, ctx = draw({ item("a", noon - DAY * 3), item("fixed", noon, { canComplete = false }) })
    check("reminders: a list that can't change", button(tree, "This list can't be changed"), nil)
    host.reset()
    button(tree, "Complete").onClick(ctx)
    check("reminders: completed by id", host.calls[1] and host.calls[1][2], "reminders complete a")
    tree = reminders.section(ctx, 300)
    check("reminders: ticked at once", button(tree, "Complete"), nil)
    check("reminders: dimmed at once", host.find(tree, "reminder:a").opacity, 0.55)
    -- A repeating one keeps its id and comes back with its next date.
    ctx.data.reminders = { access = "full", items = { item("a", noon - DAY * 2) } }
    tree = reminders.section(ctx, 300)
    check("reminders: the next repeat is unticked", button(tree, "Complete") ~= nil, true)
    -- A refused completion: unticked again, with the reason.
    button(tree, "Complete").onClick(ctx)
    ctx.data.reminders = { access = "full", items = { item("a", noon - DAY * 2) }, error = "save_failed: Not allowed" }
    tree = reminders.section(ctx, 300)
    check("reminders: a failed one is unticked", button(tree, "Complete") ~= nil, true)
    has("reminders: and says why", tree, "Couldn't update the reminder: Not allowed")

    -- Across a month's and a year's end the days still sort.
    for name, days in
        {
            month = { at(2027, 1, 31, 12), at(2027, 2, 1, 12) },
            year = { at(2026, 12, 31, 12), at(2027, 1, 1, 12) },
        }
    do
        host.now = days[1]
        tree = draw({ item("last", days[1] + 60), item("next", days[2]) })
        check("reminders: " .. name .. " end, today's", host.find(tree, "reminder:last") ~= nil, true)
        check("reminders: " .. name .. " end, not tomorrow's", host.find(tree, "reminder:next"), nil)
        host.now = days[2]
        tree = draw({ item("last", days[1], { allDay = true }) })
        check(
            "reminders: " .. name .. " end, yesterday's is overdue",
            color(host.find(tree, "reminder:last"), os.date("%d.%m", days[1]) :: string),
            "error"
        )
    end
    host.now = real
end

-- ---- Batteries ----

do
    local panel = host.lib("mullion/batteries-panel").panel
    -- OmniWM's battery.model: nil without a battery.
    host.lib("battery").model = function(ctx: any): any
        return if ctx.data.battery
            then {
                level = ctx.data.battery,
                charging = ctx.data.charging == true,
                status = "Status",
                settings = "battery settings",
            }
            else nil
    end

    has("batteries: nothing to show", panel(context({})), "No connected device reports its battery.")
    local tree = panel(context({ bluetooth = { access = "notDetermined", devices = {} } }))
    has("batteries: asks for Bluetooth", tree, "bluetooth authorize")
    has("batteries: asking, not empty", tree, "No connected device", false)

    tree = panel(context({
        battery = 18,
        power = {
            source = "battery",
            remaining = 125,
            full = 30,
            health = 75,
            cycles = 312,
            temperature = 30.4,
            watts = -7.25,
            lowPower = true,
        },
    }))
    check("batteries: low in orange", color(tree, "18%"), "warning")
    has("batteries: time left", tree, "Time Remaining 2h 5m")
    has("batteries: cycles", tree, "312")
    has("batteries: temperature", tree, "30°")
    has("batteries: draw", tree, "7.2 W")
    has("batteries: low power", tree, "Low Power")
    -- A mode, but amber as macOS shows it (the owner's call).
    check("batteries: low power in orange", color(tree, "On"), "warning")
    -- On light glass the system orange is too faint for text.
    local light = panel(context({ appearance = "light", battery = 18, power = { source = "battery", health = 75 } }))
    check("batteries: low, light", color(light, "18%"), "#8F2500")
    check("batteries: worn health, light", color(light, "75%"), "#8F2500")
    check("batteries: worn health in orange", color(tree, "75%"), "warning")
    check("batteries: opens settings", (button(tree, "Open Battery Settings") or {} :: any).onClick, "battery settings")
    has("batteries: with a Mac, no empty text", tree, "No connected device", false)

    tree =
        panel(context({ battery = 80, charging = true, power = { source = "ac", full = 61, adapter = 96, watts = 0 } }))
    has("batteries: time to full", tree, "Time to Full 1h 1m")
    -- Under an hour, minutes only, as System Stats says it.
    tree = panel(context({ battery = 80, charging = true, power = { source = "ac", full = 45, adapter = 96 } }))
    has("batteries: under an hour", tree, "Time to Full 45m")
    has("batteries: no watts, the adapter's", tree, "96 W")
    tree = panel(context({ battery = 100, charging = true, power = { source = "ac", full = 0, charged = true } }))
    has("batteries: full, no time", tree, "Time to Full", false)

    -- Devices, lowest first, AirPods by their lower bud; not disconnected ones.
    tree = panel(context({
        bluetooth = {
            access = "granted",
            devices = {
                { name = "Keys", kind = "keyboard", connected = true, battery = 60 },
                { name = "Pods", kind = "headphones", connected = true, left = 9, right = 50, case = 70 },
                { name = "Away", kind = "mouse", connected = false, battery = 5 },
            },
        },
        vars = {
            ["mullion.idevices"] = host.encode({
                at = host.now,
                devices = {
                    { id = "p", name = "Phone", kind = "iphone", level = 42, charging = true },
                },
            }),
        },
    }))
    local drawn = texts(tree)
    local pods, phone, keys =
        string.find(drawn, "Pods", 1, true), string.find(drawn, "Phone", 1, true), string.find(drawn, "Keys", 1, true)
    check(
        "batteries: every source, lowest first",
        pods ~= nil and phone ~= nil and keys ~= nil and pods < phone and phone < keys,
        true
    )
    check("batteries: critical in red", color(tree, "9%"), "error")
    has("batteries: both buds", tree, "L 9%")
    has("batteries: not a disconnected one", tree, "Away", false)

    -- A device's name gets the room its percentage leaves: the room for a
    -- charging bolt only while it charges, so a long name is not cut short.
    local function nameRoom(charging: boolean): number?
        local found
        local function walk(node: any)
            if type(node) ~= "table" or found then
                return
            end
            if node.text == "Long Device Name" then
                found = node.maxWidth
                return
            end
            for _, child in node do
                walk(child)
            end
        end
        walk(panel(context({
            vars = {
                ["mullion.idevices"] = host.encode({
                    at = host.now,
                    devices = {
                        { id = "d", name = "Long Device Name", kind = "iphone", level = 50, charging = charging },
                    },
                }),
            },
        })))
        return found
    end
    local idle, charging = nameRoom(false), nameRoom(true)
    check("batteries: name room measured", idle ~= nil and charging ~= nil, true)
    check("batteries: no bolt, more room", (idle or 0) > (charging or 0), true)
end

-- ---- Text fitting ----

-- A long title gives way to its status: the layout finds the width, on one
-- line, and the status stays whole.
do
    local title = host.lib("mullion/parts").panelTitle("A long name", 280, "Connected")
    local name, status = host.text(title, "A long name"), host.text(title, "Connected")
    check("fitting: the title gives way", name.wrap, true)
    check("fitting: on one line", name.lines, 1)
    check("fitting: no width of its own", name.maxWidth, nil)
    check("fitting: the status stays whole", status.wrap or status.maxWidth, nil)
end

-- ---- Bluetooth and Wi-Fi ----

do
    local panels = host.lib("mullion/network-panels")
    local L = host.look
    local settings = { { text = "Settings…", command = "x settings" } }
    local ask = { text = "Allow access", command = "x authorize", prompt = true }

    has("bluetooth: no model", panels.bluetoothRows(context({}), nil, 300), "Unavailable")
    local function bluetooth(m: { [string]: any }): any
        m.actions = m.actions or settings
        m.devices = m.devices or {}
        return panels.bluetoothRows(context({}), m, 300)
    end
    has("bluetooth: on, no devices", bluetooth({ power = true }), "No Devices")
    has("bluetooth: off, says nothing of devices", bluetooth({ power = false }), "No Devices", false)
    local rows = bluetooth({ power = true, actions = { settings[1], ask } })
    has('bluetooth: no access, not "No Devices"', rows, "No Devices", false)
    has("bluetooth: asks for access", rows, "x authorize")
    local drawn = texts(rows)
    check(
        "bluetooth: the prompt above settings",
        (string.find(drawn, "Allow access", 1, true) or math.huge) < (string.find(drawn, "Settings…", 1, true) or 0),
        true
    )
    rows = bluetooth({
        power = true,
        devices = {
            { id = "sp-1", name = "Speaker", kind = "speaker", connected = false },
            {
                id = "mm-1",
                name = "Magic Mouse",
                kind = "other",
                connected = true,
                battery = 15,
                batteryText = "15%",
                lowBattery = true,
            },
        },
    })
    has("bluetooth: device", rows, "Magic Mouse")
    has("bluetooth: its battery", rows, "15%")
    -- Paired but not connected devices are listed too, after the connected ones.
    has("bluetooth: not connected listed", rows, "Speaker")
    drawn = texts(rows)
    check(
        "bluetooth: connected first",
        (string.find(drawn, "Magic Mouse", 1, true) or math.huge) < (string.find(drawn, "Speaker", 1, true) or 0),
        true
    )
    -- A click connects or disconnects the device by its id.
    has("bluetooth: click connects", rows, "bluetooth connect sp-1")
    has("bluetooth: click disconnects", rows, "bluetooth disconnect mm-1")
    rows = bluetooth({
        power = true,
        devices = { { id = "sp-1", name = "Speaker", kind = "speaker", connected = false } },
    })
    has("bluetooth: none connected, still listed", rows, "Speaker")
    has("bluetooth: none connected, no empty note", rows, "No Devices", false)
    -- As Wi-Fi's, the header names the state only when it is not On.
    local function words(tree: any): { [string]: boolean }
        local set = {}
        for word in string.gmatch(texts(tree), "[^|]+") do
            set[word] = true
        end
        return set
    end
    check('bluetooth: on, no "On" in the header', words(bluetooth({ power = true, status = "On" })).On, nil)
    check("bluetooth: off, says so", words(bluetooth({ power = false, status = "Off" })).Off, true)

    has("wifi: no model", panels.wifiRows(context({}), nil, 300), "Unavailable")
    local function wifi(m: { [string]: any }, data: any?, back: any?): any
        m.actions, m.details, m.level = m.actions or settings, m.details or {}, 2
        return panels.wifiRows(context({ wifi = data }), m, 300, back)
    end
    -- OmniWM's model writes "Location Access"; every other prompt says "access".
    rows = wifi({
        available = true,
        power = true,
        actions = {
            { text = "Allow Location Access to show the network name", command = "wifi authorize", prompt = true },
        },
    })
    has("wifi: asks for access like the others", rows, "Allow Location access to show the network name")
    has("wifi: off, no network line", wifi({ available = true, power = false }), "Not Connected", false)
    has("wifi: on, not connected", wifi({ available = true, power = true }), "Not Connected")
    has("wifi: the network's name", wifi({ available = true, power = true, connected = true, name = "Attic" }), "Attic")
    rows = wifi({ wired = true, available = false })
    has("wifi: Ethernet", rows, "Ethernet")
    has("wifi: Ethernet only, no Wi-Fi", rows, "Wi-Fi", false)

    -- In Control Center: one Back button, on the header it pins; the rows
    -- leave out the hairline Control Center draws under it.
    local back = function() end
    local light = context({ appearance = "light" })
    local header: any
    for name, open in
        {
            wifi = function()
                return panels.wifiRows(
                    light,
                    { available = true, power = true, actions = settings, details = {}, level = 2 },
                    300,
                    back
                )
            end,
            bluetooth = function()
                return panels.bluetoothRows(
                    light,
                    { power = true, granted = true, devices = {}, actions = settings },
                    300,
                    back
                )
            end,
        } :: { [string]: any }
    do
        rows, header = open()
        check(name .. ": the header goes back", header.onClick, back)
        check(name .. ": no hairline under the pinned one", rows[1].decorative, nil)
    end
    -- Without Bluetooth access the prompt comes first, and its hairline would
    -- double the pinned one; the panel's own title keeps it.
    local locked = {
        power = true,
        granted = false,
        devices = {},
        actions = { { symbol = "lock.fill", text = "Allow", command = "bluetooth authorize", prompt = true } },
    }
    rows = panels.bluetoothRows(light, locked, 300, back)
    check("bluetooth prompt: no hairline under the pinned one", rows[1].decorative, nil)
    rows = panels.bluetoothRows(light, locked, 300)
    check("bluetooth prompt: a hairline under the title", rows[2].decorative, true)
    rows, header = wifi({ wired = true, available = true, power = false }, nil, back)
    local count = 0
    local function walk(node: any)
        if type(node) == "table" then
            if node.help == "Back" and node.onClick == back then
                count += 1
            end
            for _, child in node do
                walk(child)
            end
        end
    end
    walk({ rows, header })
    check("wifi: one Back", count, 1)

    -- Networks to join, once Location is allowed; not the connected one.
    local function net(id: string, ssid: string, secured: boolean?): any
        return {
            id = id,
            ssid = ssid,
            rssi = -65,
            secured = secured == true,
            enterprise = false,
            known = false,
            opensSettings = false,
        }
    end
    local networks =
        { known = { net("a", "Attic", true), net("h", "Home") }, other = { net("c", "Cafe") }, scanning = false }
    local on = { power = true, connected = true, ssid = "Attic", location = "authorized" }
    local appearance: string? = nil
    local function listed(status: any, nets: any?): any
        local m = {
            available = true,
            power = status.power,
            connected = status.connected,
            name = status.ssid,
            actions = settings,
            details = {},
            level = 2,
        }
        local c = context({ wifi = status, wifiNetworks = nets or networks, appearance = appearance })
        -- Other Networks open, as most checks read its rows.
        c.state.wifiOthers = true
        return panels.wifiRows(c, m, 300)
    end
    -- Other Networks folds while a known network is at hand, as in macOS,
    -- and shows while there is none; a click on its chevron flips it.
    do
        local function folded(status: any, nets: any, open: boolean?): any
            local m = {
                available = true,
                power = status.power,
                connected = status.connected,
                name = status.ssid,
                actions = settings,
                details = {},
                level = 2,
            }
            local c = context({ wifi = status, wifiNetworks = nets })
            c.state.wifiOthers = open
            return panels.wifiRows(c, m, 300), c
        end
        local nets = { known = { net("k", "Work") }, other = { net("o", "Cafe") }, scanning = false }
        local tree, c = folded(on, nets)
        has("wifi: others fold while connected", tree, "Cafe", false)
        has("wifi: known still listed", tree, "Work")
        local fold = host.find(tree, "wifi-others")
        check("wifi: a chevron shows them", fold and fold.help, "Show Other Networks")
        -- The fake look keeps a button's action beside its props.
        local function action(node: any): any
            if type(node) ~= "table" then
                return nil
            end
            if node.kind == "look.button" and node[1] == "chevron.right" and type(node[2]) == "function" then
                return node[2]
            end
            for _, child in node do
                local found = action(child)
                if found then
                    return found
                end
            end
            return nil
        end
        local click = action(tree)
        if click then
            click(c)
        end
        check("wifi: the click opens them", c.state.wifiOthers, true)
        -- The panel grows around its tile, so the chevron moves away and a
        -- row lands under the pointer: a double click must not join it.
        local function joins(): any
            local m = { available = true, power = true, connected = true, name = "Attic", actions = settings }
            m.details, m.level = {}, 2
            return host.find(panels.wifiRows(c, m, 300), "wifi-network-o").onClick
        end
        check("wifi: just opened, no click joins", joins(), nil)
        host.fire(2)
        check("wifi: a moment later it joins", joins(), "wifi join o")
        has("wifi: open, others listed", folded(on, nets, true), "Cafe")
        local away = { power = true, connected = false, location = "authorized" }
        has(
            "wifi: others show with nothing known",
            folded(away, { known = {}, other = { net("o", "Cafe") }, scanning = false }),
            "Cafe"
        )
    end
    rows = listed(on)
    has("wifi: known networks", rows, "Home")
    has("wifi: other networks", rows, "Cafe")
    local home = host.find(rows, "wifi-network-h")
    check("wifi: a click joins", home and home.onClick, "wifi join h")
    drawn = texts(rows)
    local _, attics = string.gsub(drawn, "Attic", "")
    check("wifi: the connected one once", attics, 1)
    has(
        "wifi: no list without Location",
        listed({ power = true, connected = false, location = "denied" }),
        "Other Networks",
        false
    )
    has("wifi: no list when off", listed({ power = false, location = "authorized" }), "Other Networks", false)
    rows = listed(on, { known = {}, other = { net("c", "Cafe") }, scanning = false, joining = "c" })
    has("wifi: joining", rows, "Joining…")
    local cafe = host.find(rows, "wifi-network-c")
    check("wifi: no second join while joining", cafe and cafe.onClick, nil)
    check("wifi: the joining one stays lit", cafe and cafe.opacity, nil)
    rows = listed(on, { known = {}, other = { net("c", "Cafe"), net("d", "Deli") }, scanning = false, joining = "c" })
    local deli = host.find(rows, "wifi-network-d")
    check("wifi: the others dim while joining", deli and deli.opacity, 0.5)
    rows = listed(on, { known = {}, other = {}, scanning = false, failure = { id = "x", message = "Wrong" } })
    has("wifi: nothing else found while connected", rows, "No Other Networks")
    rows = listed(
        { power = true, connected = false, location = "authorized" },
        { known = {}, other = {}, scanning = false }
    )
    has("wifi: nothing found", rows, "No Networks Found")
    rows = listed(
        on,
        { known = {}, other = { net("c", "Cafe") }, scanning = false, failure = { id = "c", message = "Wrong" } }
    )
    has("wifi: a failure reads as an error", host.find(rows, "wifi-network-c"), "error")
    -- On light glass the system red is too faint for small text.
    appearance = "light"
    rows = listed(
        on,
        { known = {}, other = { net("c", "Cafe") }, scanning = false, failure = { id = "c", message = "Wrong" } }
    )
    has("wifi: a failure, light", host.find(rows, "wifi-network-c"), "#9E0010")
    appearance = nil
    rows = listed(on, { known = { net("a", "Attic") }, other = {}, scanning = false })
    has("wifi: no empty known heading", rows, "Known Networks", false)
    has("wifi: nothing else found", rows, "No Other Networks")
    rows = listed(on, { known = {}, other = { net("c", "Cafe") }, scanning = false, joining = "c" })
    has("wifi: a scan when idle", listed(on), "wifi scan")
    -- A row with a line under its name is taller, and the scrolling list still
    -- ends on a whole row.
    do
        local function scroller(node: any): any
            if type(node) ~= "table" then
                return nil
            end
            if node.scroll then
                return node
            end
            for _, child in node do
                local found = scroller(child)
                if found then
                    return found
                end
            end
            return nil
        end
        local many = {}
        for index = 1, 12 do
            many[index] = net("m" .. index, "Net " .. index)
        end
        for name, extra in
            {
                joining = { joining = "m2" },
                failed = { failure = { id = "m2", message = "Wrong" } },
                ["failed, two lines"] = { failure = { id = "m2", message = string.rep("Could not join. ", 6) } },
            } :: { [string]: any }
        do
            extra.known, extra.other, extra.scanning = {}, many, false
            local list = scroller(listed(on, extra))
            local least = if name == "failed, two lines" then 50 else 38
            check("wifi " .. name .. ": the row has room", (list[3].h or 0) >= least, true)
            local ends, bottom = false, -list.gap
            for _, item in ipairs(list) do
                bottom += list.gap + (item.h or 0)
                ends = ends or bottom == list.h
            end
            check("wifi " .. name .. ": the list ends on a whole row", ends, true)
        end
    end
    -- A network the click hands to Wi-Fi Settings says so in its tooltip only.
    local handed = net("s", "Shop")
    handed.opensSettings = true
    local r2 = listed(on, { known = {}, other = { handed }, scanning = false })
    has("wifi: no settings line under the name", r2, "Opens Wi-Fi Settings", false)
    check("wifi: settings in the tooltip", helped(r2, "Shop: opens Wi-Fi Settings"), true)
    -- Known and Other Networks have space between them.
    local both = listed(on, { known = { net("k", "Work") }, other = { net("o", "Cafe") }, scanning = false })
    local function gapIn(node: any): boolean
        if type(node) ~= "table" then
            return false
        end
        if node.decorative and node.h == 6 then
            return true
        end
        for _, child in node do
            if gapIn(child) then
                return true
            end
        end
        return false
    end
    check("wifi: space before Other Networks", gapIn(both), true)
    check(
        "wifi: no space without Known Networks",
        gapIn(listed(on, { known = {}, other = { net("o", "Cafe") }, scanning = false })),
        false
    )
    -- "On" says nothing the panel doesn't show; "Off" does.
    local shown
    local spy = setmetatable({
        panelTitle = function(_, _, status)
            shown = status
            return {}
        end,
    }, { __index = L })
    local function headed(m: { [string]: any }): string?
        shown = nil
        m.actions, m.details, m.level = settings, {}, 2
        glass.bindLook(spy)
        panels.wifiRows(context({ wifi = { power = m.power } }), m, 300)
        glass.bindLook(L)
        return shown
    end
    check("wifi: no On in the header", headed({ available = true, power = true, status = "On" }), nil)
    check("wifi: Off in the header title", headed({ available = true, power = false, status = "Off" }), "Off")
    -- The scrolling list ends on a whole row: a 22 pt label, then 32 pt
    -- rows 2 pt apart, up to 300 pt.
    local many = {}
    for index = 1, 12 do
        many[index] = net("n" .. index, "Net " .. index)
    end
    r2 = listed(on, { known = {}, other = many, scanning = false })
    local scroller
    local function seek(node: any)
        if type(node) ~= "table" then
            return
        end
        if node.scroll == true then
            scroller = node
        end
        for _, child in node do
            seek(child)
        end
    end
    seek(r2)
    check("wifi: list ends on a whole row", scroller and scroller.h, 24 + 8 * 34)
    has("wifi: no scan while joining", rows, "wifi scan", false)
end

-- ---- Truncated listRow expansion tooltips ----

do
    local parts = host.lib("mullion/parts")
    local ctx = context({})
    -- context().format.measure returns #text * 7.
    -- BADGE_ROOM = 42, so with w = 142 and reserve = 0, room = 100.
    local exact = string.rep("a", 14) -- 14 * 7 = 98 <= 100
    local exactRow = parts.listRow(ctx, { w = 142, badge = {}, title = exact })
    check("listRow: exact fit has no tooltip", exactRow.help, nil)

    local over = string.rep("a", 15) -- 15 * 7 = 105 > 100
    local overRow = parts.listRow(ctx, { w = 142, badge = {}, title = over })
    check("listRow: truncated gets full title tooltip", overRow.help, over)
    -- The badge sits on the panel's text edge: the row reaches its padding
    -- into the margin on each side.
    local inner = overRow[1]
    check("listRow: reaches into the margin", inner and inner.w, 142 + 2 * host.lib("mullion/glass").ROW_BLEED)
    check("listRow: shifted by its padding", inner and inner.dx, -host.lib("mullion/glass").ROW_BLEED)
    check("listRow: keeps its width", overRow.w, 142)

    -- Trailing reserve shrinks room: 142 - 42 - 30 = 70, so 11 * 7 = 77 > 70.
    local medium = string.rep("b", 11)
    check("listRow: fits without reserve", parts.listRow(ctx, { w = 142, badge = {}, title = medium }).help, nil)
    check(
        "listRow: truncated with reserve",
        parts.listRow(ctx, { w = 142, badge = {}, title = medium, reserve = 30 }).help,
        medium
    )

    -- Explicit help is preserved.
    check(
        "listRow: explicit help kept",
        parts.listRow(ctx, { w = 142, badge = {}, title = over, help = "Custom" }).help,
        "Custom"
    )
end

-- ---- Calendar header button ----

do
    local calendar = host.lib("calendar")
    local ctx = context({
        seconds = host.now,
        calendar = {
            access = "full",
            month = {
                title = "December 2026",
                year = 2026,
                month = 12,
                weekdays = { "M", "T", "W", "T", "F", "S", "S" },
                offset = 1,
                days = 31,
                today = 16,
                marked = {},
            },
            events = {},
        },
    })
    local tree = calendar.content(ctx, 280)
    -- look.button(name, action, props) records { kind = "look.button", [1] = name, [2] = action, [3] = props }.
    local function findOpenButton(node: any): any
        if type(node) ~= "table" then
            return nil
        end
        if node.kind == "look.button" and node[2] == "calendar open" then
            return node
        end
        for _, child in node do
            local found = findOpenButton(child)
            if found then
                return found
            end
        end
        return nil
    end
    local openBtn = findOpenButton(tree)
    check("calendar header: button emits calendar open", openBtn ~= nil, true)
    check("calendar header: uses calendar glyph", openBtn and openBtn[1], "calendar")
    local btnProps = openBtn and openBtn[3]
    -- look.smallButton returns a lookNode wrapping its props at [1].
    local help = if type(btnProps) == "table" then (btnProps.help or (btnProps[1] and btnProps[1].help)) else nil
    check("calendar header: Open Calendar tooltip", help, "Open Calendar")
end

-- ---- Calendar agenda: today and tomorrow across a month's end ----

do
    local calendar = host.lib("calendar")
    local function event(title: string, start: number): any
        return {
            id = title,
            title = title,
            start = start,
            ["end"] = start + 3600,
            allDay = false,
            day = "Day",
            time = "",
            color = "#FF0000FF",
        }
    end
    for name, days in
        {
            month = { at(2027, 1, 31, 8), at(2027, 2, 1, 8), at(2027, 2, 3, 8) },
            year = { at(2026, 12, 31, 8), at(2027, 1, 1, 8), at(2027, 1, 3, 8) },
        }
    do
        local model = calendar.model(context({
            seconds = days[1],
            calendar = {
                access = "full",
                events = { event("today", days[1] + 60), event("tomorrow", days[2]), event("later", days[3]) },
            },
        }))
        local titles = {}
        for index, entry in model.agenda do
            titles[index] = entry.title
        end
        check("agenda: " .. name .. " end", table.concat(titles, ","), "today,tomorrow")
    end
end

-- ---- Calendar grid: the weekend's days are dimmed ----

do
    local calendar = host.lib("calendar")
    local LATIN = { "S", "M", "T", "W", "T", "F", "S" }
    local HEBREW = { "א׳", "ב׳", "ג׳", "ד׳", "ה׳", "ו׳", "ש׳" }
    -- The first seven days of December 2026 (the 1st is a Tuesday) that are
    -- dimmed, with first (1 Sunday … 7 Saturday) in the first column.
    local function dimmed(first: number, symbols: { string }, year: number?): string
        local weekdays = {}
        for column = 0, 6 do
            weekdays[column + 1] = symbols[(first - 1 + column) % 7 + 1]
        end
        local tree = calendar.content(
            context({
                seconds = host.now,
                calendar = {
                    access = "denied",
                    events = {},
                    month = {
                        title = "Month",
                        year = year or 2026,
                        month = 12,
                        weekdays = weekdays,
                        offset = (3 - first) % 7,
                        days = 31,
                        today = 16,
                        marked = {},
                    },
                },
            }),
            280
        )
        local days = {}
        for day = 1, 7 do
            if color(tree, tostring(day)) == glass.SECONDARY_TEXT then
                table.insert(days, day)
            end
        end
        return table.concat(days, ",")
    end
    check("weekend: Monday first", dimmed(2, LATIN), "5,6")
    check("weekend: Sunday first", dimmed(1, LATIN), "5,6")
    check("weekend: Sunday first in Hebrew is Friday and Saturday", dimmed(1, HEBREW), "4,5")
    check("weekend: Saturday first is Friday and Saturday", dimmed(7, LATIN), "4,5")
    check("weekend: not guessed in another calendar", dimmed(2, LATIN, 1448), "")
end

-- ---- Calendar grid: six weeks tall in every month ----

do
    local calendar = host.lib("calendar")
    -- The grid's height: its rows, each as tall as its tallest cell, and the
    -- gaps between them. It sets where everything below it sits, and with the
    -- panel's bottom edge fixed, where the month buttons above it sit.
    local function height(offset: number, days: number): number
        local tree = calendar.content(
            context({
                seconds = host.now,
                calendar = {
                    access = "denied",
                    events = {},
                    month = {
                        title = "Month",
                        year = 2027,
                        month = 1,
                        weekdays = { "M", "T", "W", "T", "F", "S", "S" },
                        offset = offset,
                        days = days,
                        today = 0,
                        marked = {},
                    },
                },
            }),
            280
        )
        local grid = tree[1][2]
        local total = grid.gap * (#grid - 1)
        for _, row in grid do
            if type(row) ~= "table" then
                continue
            end
            local tallest = 0
            for _, cell in row do
                if type(cell) == "table" then
                    tallest = math.max(tallest, cell.h)
                end
            end
            total += tallest
        end
        return total
    end
    -- The weekday header, six 30 pt weeks and six 2 pt gaps.
    check("calendar grid: 4 weeks", height(0, 28), 212)
    check("calendar grid: 5 weeks", height(4, 31), 212)
    check("calendar grid: 6 weeks", height(5, 31), 212)
end

-- System Stats' network graph: the peak's label has a strip of its own above
-- the plot, so a line at the peak never runs through it.
do
    local stats = host.lib("mullion/system-stats")
    local plotH
    local network = {
        peak = 87000,
        total = "1 GB",
        graph = function(_: number, height: number): (string?, string?)
            plotH = height
            return "M0 0", "M0 1"
        end,
    }
    local graph
    for _, section in stats.addRows(host.ctx({}), {}, { metrics = {}, displays = {}, network = network }, 300) do
        for _, node in if type(section) == "table" then section else {} do
            if type(node) == "table" and type(node[3]) == "table" and node[3].d then
                graph = node
            end
        end
    end
    local paths, low, label = 0, true, nil
    for _, node in graph or {} do
        if type(node) == "table" and node.d then
            paths += 1
            low = low and node.align == "bottom" and node.h == plotH
        elseif type(node) == "table" and node.kind == "look.text" then
            label = node[1]
        end
    end
    check("network graph: both lines and the fill", paths, 3)
    check("network graph: plotted at the bottom", low, true)
    check("network graph: the peak at the top", label and label.align, "topLeading")
    check(
        "network graph: room above the plot",
        graph ~= nil and label ~= nil and graph.h - plotH >= label.size * 1.3,
        true
    )
end

-- A permission row sits on the panel's text edge, as listRow does: it
-- reaches glass.ROW_BLEED into the margin (it sat 6 pt in), with 13 pt text.
do
    local parts = host.lib("mullion/parts")
    local bleed = host.lib("mullion/glass").ROW_BLEED
    local prompt = parts.promptRow("Allow Calendar access", "calendar authorize", 200)
    local inner = prompt[1]
    check("promptRow: keeps its width", prompt.w, 200)
    check("promptRow: reaches into the margin", inner and inner.w, 200 + 2 * bleed)
    check("promptRow: shifted by its padding", inner and inner.dx, -bleed)
    check("promptRow: padding is the bleed", inner and inner.pad, bleed)
    check("promptRow: row title size", inner and inner[2] and inner[2][1] and inner[2][1].size, 13)
end

host.done("panels")
