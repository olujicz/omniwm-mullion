-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Mullion's helper (see component.manifest.luau). The provider publishes
-- its readings as the shell values "mullion.menubar" (read by
-- lib/mullion/menubar.luau), "mullion.idevices" and "mullion.logitech" (read
-- by lib/mullion/power.luau), since widgets cannot read a component's
-- provider or options; it gets the options from OmniWM when it starts, and
-- OmniWM restarts it when they change. The bar view draws nothing.

return {
    views = {
        bar = function(_ctx)
            return ui.box{ w = 0, h = 0 }
        end,
    },
}
