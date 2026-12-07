-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Kept so bars that still list "airpods" load without a missing-component
-- warning: the AirPods pill moved into the Mullion helper (widgets/helper,
-- lib/mullion/airpods.luau), whose provider runs pods-control. Draws
-- nothing; remove it from the bar at will.

return {
    views = {
        bar = function(_ctx)
            return ui.box{ w = 0, h = 0 }
        end,
    },
}
