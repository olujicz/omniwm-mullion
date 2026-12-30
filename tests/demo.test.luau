-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Demo mode (vars.demo, lib/mullion/vars.luau): with mullion.demo set, the Wi-Fi name,
-- Mac name, calendar and reminders are made up; without it, untouched. Run:
-- just test, or zsh tests/sources.zsh && luau tests/demo.test.luau

local host = require("./host")
local check = host.check

local demo = host.lib("mullion/vars").demo

local wifi = { power = true, connected = true, ssid = "Home Net", rssi = -50 }
local calendar = {
    access = "full",
    events = { { id = "e", title = "Dentist", start = host.now + 600, ["end"] = host.now + 1800, allDay = false } },
    month = { title = "December 2026", year = 2026, month = 12, offset = 1, days = 31, today = 18, marked = { 3 } },
}
local reminders = { access = "full", items = { { id = "r", title = "Call mum", due = host.now, list = "Home" } } }

local off = host.ctx({})
check("off: wifi untouched", demo.wifi(off, wifi), wifi)
check("off: host untouched", demo.hostName(off, "My Mac"), "My Mac")
check("off: device untouched", demo.device(off, "Ana's iPhone"), "Ana's iPhone")
check("off: calendar untouched", demo.calendar(off, calendar), calendar)
check("off: reminders untouched", demo.reminders(off, reminders), reminders)

local on = host.ctx({ vars = { ["mullion.demo"] = host.encode({}) } })
check("on: network name", demo.wifi(on, wifi).ssid, "Studio")
check("on: real wifi kept", wifi.ssid, "Home Net")
check("on: no name stays none", demo.wifi(on, { power = true }).ssid, nil)
check("on: host", demo.hostName(on, "My Mac"), "Studio Mac")
check("on: device owner gone", demo.device(on, "Ana's iPhone"), "iPhone")
check("on: curly owner gone", demo.device(on, "Ana\u{2019}s AirPods Pro"), "AirPods Pro")
check("on: ownerless device kept", demo.device(on, "MX Master 3S"), "MX Master 3S")
local cal = demo.calendar(on, calendar)
check("on: events made up", #cal.events, 3)
for _, event in cal.events do
    check("on: no real event", event.title ~= "Dentist", true)
end
check("on: real calendar kept", calendar.events[1].title, "Dentist")
check("on: real marks gone", table.find(cal.month.marked, 3), nil)
check("on: denied calendar untouched", demo.calendar(on, { access = "denied" }).events, nil)
local due = demo.reminders(on, reminders)
check("on: reminders made up", #due.items, 2)
check("on: no real reminder", due.items[1].title ~= "Call mum" and due.items[2].title ~= "Call mum", true)

-- OmniWM's Wi-Fi model and the Controls tile tooltip carry the real SSID.
local function mentions(tree: any, text: string): boolean
    if type(tree) ~= "table" then
        return false
    end
    for k, v in tree do
        if (k == "text" or k == "title" or k == "help") and v == text then
            return true
        end
        if type(v) == "table" and mentions(v, text) then
            return true
        end
    end
    return false
end
local panels = host.lib("mullion/network-panels")
local model =
    { available = true, power = true, connected = true, name = "Home Net", details = {}, level = 2, actions = {} }
local rows = panels.wifiRows(host.ctx({ wifi = wifi, vars = { ["mullion.demo"] = host.encode({}) } }), model, 300)
check("on: wifi panel hides the SSID", mentions(rows, "Home Net"), false)
check("on: wifi panel shows the made-up name", mentions(rows, "Studio"), true)
check(
    "off: wifi panel shows the SSID",
    mentions(panels.wifiRows(host.ctx({ wifi = wifi }), model, 300), "Home Net"),
    true
)
local controls = host.widget("mullion-controls")
local bar = controls.render(host.ctx({ wifi = wifi, vars = { ["mullion.demo"] = host.encode({}) } }))
check("on: controls tooltip hides the SSID", mentions(bar, "Home Net"), false)

-- Device names in the Sound menu and panel, the Bluetooth panel and the
-- tooltips go without their owner.
do
    local data = {
        volume = 40,
        outputs = { { id = "1", name = "Ana's Beats", default = true, transport = "bluetooth" } },
        bluetooth = {
            access = "granted",
            power = true,
            devices = { { id = "b", name = "Ana's Beats", connected = true, battery = 10 } },
        },
        vars = { ["mullion.demo"] = host.encode({}) },
    }
    local function named(tree: any, text: string): boolean
        if type(tree) ~= "table" then
            return false
        end
        for k, v in tree do
            if
                (k == "text" or k == "title" or k == "help")
                and type(v) == "string"
                and string.find(v, text, 1, true)
            then
                return true
            end
            if type(v) == "table" and named(v, text) then
                return true
            end
        end
        return false
    end
    local audio = host.lib("audio")
    local controlCenter = host.lib("mullion/control-center")
    local ctx = host.ctx(data)
    local trees = {
        tiles = controls.render(ctx),
        sound = audio.content(ctx, nil, audio.model(ctx)),
        bluetooth = panels.bluetoothRows(ctx, controlCenter.bluetoothModel(ctx), 300),
    }
    for name, tree in trees do
        check("on: owner gone: " .. name, named(tree, "Ana"), false)
        check("on: device shown: " .. name, named(tree, "Beats"), true)
    end
end

host.done("demo")
