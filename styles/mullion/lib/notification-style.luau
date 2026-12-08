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
        -- The count is the child whose text is a number, wherever the
        -- Default presentation puts it, so a reordered bar keeps it.
        local w = look.pillWidth(ctx)
        local hasCount = false
        for index, child in ipairs(props) do
            local n = if type(child) == "table" and type(child.text) == "string" then tonumber(child.text) else nil
            if n then
                hasCount = true
                props[index] = ui.text{ text = if n > 99 then "99+" else child.text, size = look.captionSize(w),
                    weight = "semibold", color = "secondaryForeground", maxWidth = w - 2 }
                break
            end
        end
        if not hasCount and type(props[1]) == "table" and type(props[1].size) == "number" then
            props[1].size = props[1].size * 1.3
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
    buttonRadius = 10,
    group = look.group,
    panel = look.panel,
})
