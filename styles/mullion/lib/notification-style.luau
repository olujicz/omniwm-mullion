-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
-- Copyright (C) 2026 olujicz
--
-- OmniWM's Default notification style. Local change: on the vertical bar
-- the bell is the controls pill's size and the count a small caption under
-- it (99+ above 99), like the battery and brightness levels, and the bell
-- shows as the helper's options say (lib/mullion/menubar.luau).

local look = require("./look")
local menubar = require("./mullion/menubar")

local function bar(ctx, props)
    if ctx.data.bar.style.vertical and not menubar.shows(ctx, "notifications") then
        return ui.box{ w = 0, h = 0 }
    end
    if ctx.data.bar.style.vertical then
        local count = props[2]
        if type(count) == "table" and count.text then
            local n = tonumber(count.text)
            props[2] = ui.text{ text = if n and n > 99 then "99+" else count.text, size = 9, weight = "bold",
                color = "secondaryForeground" }
        end
        props.gap = 1
    end
    return look.bar(ctx, props)
end

return require("./notification-presentation")({
    scale = look.scale,
    bar = bar,
    icon = function(issue, size, ctx)
        if ctx.data.bar and ctx.data.bar.style.vertical then
            size = look.controlGlyph * look.scale(ctx)
        end
        return look.barGlyph(ctx, { name = if issue then "bell.badge" else "bell", size = size,
            color = if ctx.data.bar and ctx.data.bar.style.vertical then look.controlTint else nil })
    end,
    hover = look.hover,
    buttonRadius = 7,
    group = look.group,
    panel = look.panel,
})
