-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- iPhone, iPad and Apple Watch batteries through libimobiledevice (brew install
-- libimobiledevice), for the batteries panel. Draws nothing in the bar.
return {
    title = "iPhone, iPad and Apple Watch batteries",
    icon = "iphone",
    views = { "bar" },
    capabilities = {
        provider = true,
    },
    provider = {
        command = { "provider.zsh" },
    },
}
