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

-- Native macOS 27 capsule buttons for Notification Center: a compact circular
-- dismiss glyph for "×", prominent accent capsule for Send, and soft glass
-- capsules for secondary actions.
local function button(title: string, action, enabled: boolean?)
    local active = enabled ~= false
    if title == "×" then
        local props = { w = 22, h = 22, radius = 11, fill = "foreground/0.07",
            hover = if active then look.hover else nil,
            opacity = if active then 1 else 0.35, onClick = action,
            help = omniwm.l10n("Close"),
            look.glyph{ name = "xmark", size = 10, weight = "semibold", color = "secondaryForeground" } }
        return ui.stack(if active then look.pressable(props) else props)
    end
    local prominent = title == omniwm.l10n("Send")
    local props = { h = 26, radius = 13, gap = 0,
        fill = if prominent then "accent" else "foreground/0.08",
        hover = if not active then nil elseif prominent then "accent/0.86" else "foreground/0.14",
        opacity = if active then 1 else 0.4, onClick = action,
        ui.box{ w = 10, h = 1 },
        look.text{ text = title, size = 11, weight = if prominent then "semibold" else "medium",
            color = if prominent then "accentForeground" else "foreground" },
        ui.box{ w = 10, h = 1 } }
    return ui.row(if active then look.pressable(props, 0.96) else props)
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
    button = button,
    hover = look.hover,
    buttonRadius = 12,
    group = look.group,
    panel = look.panel,
})
