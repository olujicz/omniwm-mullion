--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Microphone and camera: one pill while an app uses either. Green camera;
-- orange mic when live, red and slashed when muted; click the mic to mute or
-- unmute the default input.
return {
    title = "Microphone",
    icon = "mic.fill",
    views = { "bar" },
    options = {
        camera = {
            type = "boolean",
            title = "Show the camera while it is in use",
            default = true,
        },
    },
}
