-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- iPhone, iPad and Apple Watch batteries. The provider (provider.zsh) reads them with
-- libimobiledevice, which is optional: without it no devices are listed.
-- It publishes each reading as the shell value "mullion.idevices" (JSON),
-- which lib/mullion/power.luau reads for the controls pill and the batteries
-- panel, since widgets cannot read a component's provider. The bar view
-- draws nothing.

return {
    views = {
        bar = function(_ctx)
            return ui.box{ w = 0, h = 0 }
        end,
    },
}
