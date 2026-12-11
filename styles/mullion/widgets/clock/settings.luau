--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
-- Copyright (C) 2026 olujicz
--
-- Modified by olujicz: 2026-12-11.
-- OmniWM's clock options, plus the calendar panel's: the events from
-- OmniWM's calendar widget, and the reminders (lib/mullion/reminders.luau).

return {
    options = {
        date = {
            type = "boolean",
            title = "Show date",
            default = true,
        },
        icon = {
            type = "boolean",
            title = "Show calendar icon",
            default = false,
        },
        agendaEvents = {
            type = "number",
            title = "Upcoming events shown",
            default = 6,
            min = 1,
            max = 12,
            step = 1,
        },
        reminders = {
            type = "number",
            title = "Reminders shown (0: off)",
            default = 2,
            min = 0,
            max = 10,
            step = 1,
        },
    },
}
