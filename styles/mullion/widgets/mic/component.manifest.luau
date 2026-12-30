--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Privacy indicators: one tile while an app uses the camera, the microphone,
-- screen or system audio recording, or location. Green camera; orange mic when
-- live, red and slashed when muted; click the mic to mute or unmute the default
-- input. Purple recording, blue location.
return {
    title = "Privacy Indicators",
    icon = "mic.fill",
    views = { "bar" },
    options = {
        -- Off: one tile, with a dot for each of the others.
        separate = {
            type = "boolean",
            title = "Show each indicator separately",
            default = false,
        },
    },
    -- The right-click opens Sound settings: OmniWM lets a component open a
    -- link (omniwm.open) only with this.
    capabilities = { files = true },
}
