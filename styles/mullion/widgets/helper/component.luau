-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Mullion's helper (see component.manifest.luau). The provider publishes
-- its readings as the shell values "mullion.menubar" (read by
-- lib/mullion/menubar.luau), "mullion.airpods" (read by
-- lib/mullion/airpods.luau for the Sound panel), "mullion.idevices" and
-- "mullion.logitech" (read by lib/mullion/power.luau), since widgets cannot
-- read a component's provider or options; it gets the options from OmniWM
-- when it starts, and OmniWM restarts it when they change. The bar view
-- draws nothing and bridges AirPods refresh and mode-switch requests to the
-- provider (lib/mullion/airpods.luau), so everything shares one approval.

local airpods = require("../lib/mullion/airpods")

return {
    views = {
        bar = airpods.ancPill,
    },
}
