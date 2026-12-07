-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Logitech batteries. The provider (provider.zsh) reads them from OpenLogi,
-- which is optional: without it, or while its app is not running, no
-- devices are listed. It publishes each reading as the shell value
-- "mullion.logitech" (JSON), which lib/mullion/power.luau reads, since
-- widgets cannot read a component's provider. The bar view draws nothing.

return {
    views = {
        bar = function(_ctx)
            return ui.box{ w = 0, h = 0 }
        end,
    },
}
