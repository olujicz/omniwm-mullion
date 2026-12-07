-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- iPhone and iPad batteries through libimobiledevice (brew install
-- libimobiledevice), for the batteries panel. Draws nothing in the bar.
return {
    title = "iPhone and iPad batteries",
    icon = "iphone",
    views = { "bar" },
    capabilities = {
        provider = true,
    },
    provider = {
        command = { "provider.zsh" },
    },
}
