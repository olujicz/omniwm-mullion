-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Mullion's helper (see component.manifest.luau). The provider publishes
-- its readings as the shell values "mullion.menubar" (read by
-- lib/mullion/menubar.luau), "mullion.idevices" and "mullion.logitech" (read
-- by lib/mullion/power.luau), since widgets cannot read a component's
-- provider or options; it gets the options from OmniWM when it starts, and
-- OmniWM restarts it when they change. The bar view is the AirPods pill
-- (lib/mullion/airpods.luau), the one view that talks to the provider: a
-- component can only reach its own provider, so the pill lives here and
-- everything shares one approval.

local airpods = require("../lib/mullion/airpods")

return {
    views = {
        bar = airpods.pill,
    },
}
