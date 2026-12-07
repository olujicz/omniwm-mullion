-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Logitech mouse and keyboard batteries through OpenLogi
-- (brew install --cask openlogi), for the batteries panel. Draws nothing.
return {
    title = "Logitech batteries",
    icon = "computermouse",
    views = { "bar" },
    capabilities = {
        provider = true,
    },
    provider = {
        command = { "provider.zsh" },
    },
}
