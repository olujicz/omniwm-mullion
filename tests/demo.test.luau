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
local calendar = { access = "full", events = { { id = "e", title = "Dentist", start = host.now + 600,
    ["end"] = host.now + 1800, allDay = false } },
    month = { title = "December 2026", year = 2026, month = 12, offset = 1, days = 31, today = 18, marked = { 3 } } }
local reminders = { access = "full", items = { { id = "r", title = "Call mum", due = host.now, list = "Home" } } }

local off = host.ctx({})
check("off: wifi untouched", demo.wifi(off, wifi), wifi)
check("off: host untouched", demo.hostName(off, "My Mac"), "My Mac")
check("off: calendar untouched", demo.calendar(off, calendar), calendar)
check("off: reminders untouched", demo.reminders(off, reminders), reminders)

local on = host.ctx({ vars = { ["mullion.demo"] = host.encode({}) } })
check("on: network name", demo.wifi(on, wifi).ssid, "Studio")
check("on: real wifi kept", wifi.ssid, "Home Net")
check("on: no name stays none", demo.wifi(on, { power = true }).ssid, nil)
check("on: host", demo.hostName(on, "My Mac"), "Studio Mac")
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

host.done("demo.test.luau")
