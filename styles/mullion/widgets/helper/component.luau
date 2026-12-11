--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Mullion's helper (see component.manifest.luau). The provider publishes
-- its readings as the shell values "mullion.menubar" (read by
-- lib/mullion/menubar.luau), "mullion.idevices" and "mullion.logitech"
-- (read by lib/mullion/power.luau), "mullion.meetings" (read by
-- lib/mullion/meetings.luau), "mullion.hyper" and "mullion.scratchpadHints"
-- (read by lib/mullion/workspace-hooks.luau), since widgets cannot read a
-- component's provider or options; it gets the options from OmniWM when it
-- starts, and OmniWM restarts it when they change. The bar view is the
-- AirPods noise control orb (lib/mullion/airpods.luau), which reads the
-- provider's "mode" state and sends it refresh and mode-switch actions, so
-- everything shares one approval.

local airpods = require("../lib/mullion/airpods")

return {
    views = {
        bar = airpods.ancPill,
    },
}
