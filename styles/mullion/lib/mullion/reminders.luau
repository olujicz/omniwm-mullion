--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- The calendar panel's Reminders section: Apple Reminders that are overdue
-- or due today, up to the clock's "Reminders shown" option (2 by default,
-- 0 hides the section). Click the round checkbox to complete one: it fills
-- in the list's colour, and the row fades out once Reminders has it. The
-- plus in the header opens the Reminders app to add one.

local agenda = require("./agenda")
local demo = require("./vars").demo
local glass = require("./glass")
local look = require("../look")
local service = require("./service")

local reminders = {}
local SHOWN = 2
-- Opens the Reminders app.
local APP = "x-apple-reminderkit://"
-- The checkbox: 20×20 macOS hit target around a crisp 15 pt ring, optically
-- aligned with the title's first line.
local HIT, RING = 20, 15
local ROW_PAD, ROW_GAP = 3, 6

local function openApp()
    omniwm.open(APP)
end

-- EventKit priority marks (1–4 high, 5 medium, 6–9 low), matching Apple Reminders.
local function priorityMark(priority: number?): string?
    if not priority or priority <= 0 then
        return nil
    elseif priority <= 4 then
        return "!!!"
    elseif priority == 5 then
        return "!!"
    end
    return "!"
end

-- Fill the circle at once, then ask Reminders to complete it; the row goes
-- when the next snapshot leaves it out. A repeating reminder keeps its id and
-- moves to its next date, so the date is remembered: the next one shows
-- unticked.
-- How long a tick waits for OmniWM to drop the reminder. OmniWM sends
-- nothing when an action fails with the error it already shows, so a tick
-- still there after this, with an error showing, failed.
local CONFIRM = 5

local function complete(id: string, due: number)
    return function(ctx)
        local state = ctx.state
        state.completing = state.completing or {}
        state.completing[id] = { due = due, at = os.clock() }
        -- Redraw once the wait is over, in case no new reading does.
        service.rearm(state, "remindersConfirm", CONFIRM + 0.05, function()
            state.remindersWoke = os.clock()
        end)
        omniwm.run("reminders complete " .. id)
    end
end

local function checkbox(item: any, done: boolean)
    if done then
        return ui.stack {
            w = HIT,
            h = HIT,
            dy = -1.5,
            ui.stack {
                w = RING,
                h = RING,
                radius = RING / 2,
                fill = item.color,
                animate = look.spring,
                pulse = look.bounce("done:" .. item.id),
                look.glyph { name = "checkmark", size = 8.5, weight = "bold", color = "accentForeground" },
            },
        }
    end
    -- Identifiers carry no spaces, so the id goes in as one word.
    local props: { [any]: any } = {
        w = HIT,
        h = HIT,
        dy = -1.5,
        radius = HIT / 2,
        help = if item.canComplete then "Complete" else "This list can't be changed",
        ui.box { w = RING, h = RING, radius = RING / 2, border = item.color, borderWidth = 1.5 },
    }
    if item.canComplete then
        props.hover = look.hover
        props.onClick = complete(item.id, item.due)
        look.pressable(props)
    end
    return ui.stack(props)
end

-- Title (with EventKit priority marks when set), then the date (red while
-- overdue) and, with reminders from more than one list, the list's name in grey.
local function row(ctx: Context, item: any, when: string, overdue: boolean, list: string?, done: boolean, width: number)
    local room = width - HIT - ROW_GAP - 2 * ROW_PAD - 2
    local mark = priorityMark(item.priority)
    local titleNode
    if mark then
        local markW = ctx.format.measure(mark, { size = 13, weight = "semibold" })
        local titleRoom = math.max(24, room - markW - 4)
        titleNode = ui.row {
            gap = 4,
            look.text { text = mark, size = 13, weight = "semibold", color = item.color },
            look.rowTitle { text = item.title, maxWidth = titleRoom, lines = 2 },
        }
    else
        titleNode = look.rowTitle { text = item.title, maxWidth = room, lines = 2 }
    end
    local whenRoom = room
    local listNode = nil
    if list then
        local whenW = ctx.format.measure(when, { size = 11 })
        whenRoom = math.max(24, math.min(room - 24, math.ceil(whenW) + 2))
        local listRoom = math.max(24, room - whenRoom)
        listNode = look.caption { text = " · " .. list, maxWidth = listRoom }
    end
    local props: { [any]: any } = {
        key = "reminder:" .. item.id,
        w = width,
        gap = ROW_GAP,
        pad = ROW_PAD,
        radius = glass.RADIUS.row,
        center = false,
        align = "top",
        opacity = if done then 0.55 else nil,
        exit = { opacity = 0, animate = look.gentle },
        checkbox(item, done),
        ui.column {
            gap = 2,
            grow = 1,
            center = false,
            titleNode,
            ui.row {
                gap = 0,
                look.text {
                    text = when,
                    size = 11,
                    maxWidth = whenRoom,
                    color = if overdue then glass.statusText(ctx, "error") else "secondaryForeground",
                },
                listNode,
            },
        },
    }
    if not done then
        props.hover = look.hover
        props.onClick = openApp
        props.help = "Open in Reminders"
        look.pressable(props, glass.PRESS_ROW)
    end
    return glass.bleed(props, width)
end

-- "Reminders" with a plus matching the calendar header's 24×24 add button.
local function header(width: number)
    return ui.row {
        w = width,
        gap = 8,
        look.sectionLabel("Reminders", width - 32, 1),
        look.button("plus", openApp, look.smallButton(glass.circle(24, { size = 10, help = "New Reminder" }))),
    }
end

-- OmniWM's reminder error codes as a sentence; a cancelled read says nothing.
local function errorText(code: string?): string?
    if code == nil or code == "cancelled" then
        return nil
    elseif code == "read_failed" then
        return "Couldn't read Reminders"
    elseif string.find(code, "^access_") or string.find(code, "^authorize") then
        return "Mullion has no access to Reminders"
    end
    -- "save_failed: <the system's reason>"
    local reason = string.match(code, "^[%w_]+: (.+)$")
    return if reason then "Couldn't update the reminder: " .. reason else "Couldn't update the reminder"
end

function reminders.section(ctx: any, width: number): Element?
    local data = demo.reminders(ctx, ctx.data.reminders)
    local shown = tonumber(ctx.select("settings", "reminders")) or SHOWN
    if not data or shown < 1 then
        return nil
    end
    if data.access == "notDetermined" then
        return look.promptRow("Allow Reminders access", "reminders authorize", width, "checklist")
    elseif data.access ~= "full" then
        return look.promptRow("Open Reminders Privacy Settings…", "reminders settings", width, "lock.fill")
    end
    local now = os.time()
    local today = agenda.dayKey(now)
    -- Items come sorted by due date, undated last: stop at the first one
    -- after today.
    local due = {}
    local activeIds = {}
    for _, item in data.items do
        if not item.due then
            break
        end
        local day = agenda.dayKey(item.due)
        if day > today then
            break
        end
        due[#due + 1] = { item = item, day = day }
        activeIds[item.id] = true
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
    -- A failed completion leaves the reminder unticked again; finished ones
    -- are pruned. OmniWM keeps an action's error until the next action ends,
    -- so a tick made under an old error stays until a new error comes or it
    -- waited CONFIRM seconds.
    local completing = ctx.state.completing or {}
    local newError = data.error ~= nil and data.error ~= ctx.state.remindersError
    for id, tick in completing do
        if not activeIds[id] or newError or (data.error and os.clock() - tick.at >= CONFIRM) then
            completing[id] = nil
        end
    end
    ctx.state.remindersError = data.error
    local list = { key = "reminders", w = width, gap = 2, center = false, animate = look.gentle, header(width) }
    for index = 1, math.min(shown, #due) do
        local item, day = due[index].item, due[index].day
        local overdue = if item.allDay then day < today else item.due < now
        local when = if item.allDay then "Today" else (ctx.format.date(item.due, "jmm") or "")
        if day < today then
            when = ctx.format.date(item.due, if item.allDay then "EEEdMMM" else "EEEdMMMjmm") or when
        end
        local name = if count > 1 and item.list ~= "" then item.list else nil
        list[#list + 1] = row(
            ctx,
            item,
            when,
            overdue,
            name,
            completing[item.id] ~= nil and completing[item.id].due == item.due,
            width
        )
    end
    local problem = errorText(data.error)
    if #due == 0 and not (problem and data.error == "read_failed") then
        list[#list + 1] = ui.row {
            key = "reminders-none",
            w = width,
            look.text { text = "Nothing due today", size = 13, color = "secondaryForeground", maxWidth = width },
        }
    elseif #due > shown then
        list[#list + 1] = ui.box { w = 1, h = 2 }
        list[#list + 1] = glass.bleed(
            look.pressable({
                key = "reminders-more",
                h = 24,
                gap = 0,
                pad = 0,
                radius = glass.RADIUS.row,
                hover = look.hover,
                onClick = openApp,
                ui.box { w = glass.ROW_BLEED, h = 1 },
                look.rowTitle {
                    text = string.format("%d more in Reminders…", #due - shown),
                    color = "secondaryForeground",
                    grow = 1,
                    maxWidth = width - 26,
                },
                look.glyph {
                    name = "chevron.right",
                    size = 10,
                    weight = "semibold",
                    color = "secondaryForeground/0.65",
                    w = 8,
                },
                ui.box { w = glass.ROW_BLEED, h = 1 },
            }, glass.PRESS_ROW),
            width
        )
    end
    if problem then
        local color = glass.statusText(ctx, "error")
        list[#list + 1] = look.text { text = problem, size = 11, color = color, maxWidth = width, lines = 2 }
    end
    return ui.column(list)
end

return table.freeze(reminders)
