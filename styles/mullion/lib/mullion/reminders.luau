-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- The calendar panel's Reminders section: Apple Reminders that are overdue
-- or due today, up to the clock's "Reminders shown" option (2 by default,
-- 0 hides the section). Click the round checkbox to complete one: it fills
-- in the list's colour, and the row fades out once Reminders has it. The
-- plus in the header opens the Reminders app to add one.

local look = require("../look")

local reminders = {}
local SHOWN = 2
-- Opens the Reminders app.
local APP = "x-apple-reminderkit://"
-- The checkbox, level with the title's line.
local CHECK = 16
local ROW_PAD = 3

local function openApp()
    omniwm.open(APP)
end

-- Fill the circle at once, then ask Reminders to complete it; the row goes
-- when the next snapshot leaves it out.
local function complete(id: string)
    return function(ctx)
        ctx.state.completing = ctx.state.completing or {}
        ctx.state.completing[id] = true
        omniwm.run("reminders complete " .. id)
    end
end

local function checkbox(item, done: boolean)
    if done then
        return ui.stack{ w = CHECK, h = CHECK, radius = CHECK / 2, fill = item.color,
            look.glyph{ name = "checkmark", size = 9, weight = "bold", color = "#FFFFFF" } }
    end
    -- Identifiers carry no spaces, so the id goes in as one word.
    return ui.stack{ w = CHECK, h = CHECK, radius = CHECK / 2, hover = look.hover,
        onClick = if item.canComplete then complete(item.id) else nil,
        help = if item.canComplete then "Complete" else "This list can't be changed",
        ui.box{ w = CHECK, h = CHECK, radius = CHECK / 2, border = item.color, borderWidth = 1.5 } }
end

-- Title, then the date (red while overdue) and, with reminders from more
-- than one list, the list's name in grey.
local function row(item, when: string, overdue: boolean, list: string?, done: boolean, width: number)
    local room = width - CHECK - 8 - 2 * ROW_PAD
    return ui.row{ key = "reminder:" .. item.id, w = width, gap = 8, pad = ROW_PAD, center = false,
        align = "top", opacity = if done then 0.55 else nil,
        exit = { opacity = 0, animate = look.gentle },
        checkbox(item, done),
        ui.column{ gap = 2, center = false,
            look.text{ text = item.title, size = 13, weight = "medium", maxWidth = room },
            ui.row{ gap = 0,
                look.text{ text = when, size = 11, maxWidth = room,
                    color = if overdue then "error" else "secondaryForeground" },
                if list then look.text{ text = " · " .. list, size = 11,
                    color = "secondaryForeground" } else nil } } }
end

-- "Reminders" with a plus at the end, like the header of a macOS widget.
local function header(width: number)
    return ui.row{ w = width, gap = 8,
        look.sectionLabel("Reminders", width - 30, 1),
        look.button("plus", openApp, { w = 22, h = 20, radius = 10, size = 10,
            color = "secondaryForeground", help = "New Reminder" }) }
end

function reminders.section(ctx: any, width: number)
    local data = ctx.data.reminders
    local shown = tonumber((ctx.data.settings or {}).reminders) or SHOWN
    if not data or shown < 1 then
        return nil
    end
    if data.access == "notDetermined" then
        return look.promptRow("Allow Reminders Access", "reminders authorize", width, "checklist")
    elseif data.access ~= "full" then
        return look.promptRow("Open Reminders Privacy Settings", "reminders settings", width, "lock.fill")
    end
    local now = os.time()
    local today = ctx.format.date(now, "yyyyMMdd") or ""
    -- Items come sorted by due date, undated last: stop at the first one
    -- after today.
    local due = {}
    for _, item in data.items do
        if not item.due then
            break
        end
        local day = ctx.format.date(item.due, "yyyyMMdd") or today
        if day > today then
            break
        end
        due[#due + 1] = { item = item, day = day }
    end
    local lists = {}
    local count = 0
    for index = 1, math.min(shown, #due) do
        local name = due[index].item.list
        if not lists[name] then
            lists[name] = true
            count += 1
        end
    end
    -- A failed completion leaves the reminder unticked again.
    local completing = if data.error then {} else (ctx.state.completing or {})
    local list = { key = "reminders", w = width, gap = 2, center = false, animate = look.gentle, header(width) }
    for index = 1, math.min(shown, #due) do
        local item, day = due[index].item, due[index].day
        local overdue = if item.allDay then day < today else item.due < now
        local when = if item.allDay then "Today" else (ctx.format.date(item.due, "jmm") or "")
        if day < today then
            when = ctx.format.date(item.due, if item.allDay then "EEEdMMM" else "EEEdMMMjmm") or when
        end
        local name = if count > 1 and item.list ~= "" then item.list else nil
        list[#list + 1] = row(item, when, overdue, name, completing[item.id] == true, width)
    end
    if #due == 0 then
        list[#list + 1] = ui.row{ key = "reminders-none", w = width, pad = ROW_PAD,
            look.text{ text = "Nothing due today", size = 13, color = "secondaryForeground",
                maxWidth = width - 2 * ROW_PAD } }
    elseif #due > shown then
        list[#list + 1] = ui.row{ key = "reminders-more", w = width, pad = ROW_PAD, radius = look.radius(8),
            hover = look.hover, onClick = openApp,
            look.text{ text = string.format("%d more in Reminders", #due - shown), size = 11,
                color = "secondaryForeground", maxWidth = width - 2 * ROW_PAD } }
    end
    if data.error then
        list[#list + 1] = look.text{ text = data.error, size = 11, color = "error", maxWidth = width, lines = 2 }
    end
    return ui.column(list)
end

return table.freeze(reminders)
