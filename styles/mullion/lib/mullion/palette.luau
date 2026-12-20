-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
-- Copyright (C) 2026 olujicz
--
-- Modified by olujicz: 2026-12-07 to 2026-12-13.
-- The command palette in plain Liquid Glass, as OmniWM's Default (no rim or
-- shadow on top of the glass), with the selected row, mode and tile in a
-- strong accent fill and white text like Spotlight (stronger than the bar's
-- translucent workspace selection). No rims on the selection: a hairline blurs
-- on a 1x display, and Spotlight has none. Rows, badges and tiles follow
-- OmniWM's Default command palette (widgets/command-palette), with these
-- local changes; the search field and sections keep the Default look.
-- add(hooks, theme) puts the palette hooks into a skin's hook table; theme
-- gives the colours and motion (hover, pressFill, selected, selectedText,
-- separator, press, spring, hairline, popoverTint).

local glass = require("./glass")

local ICON = 28
local INNER = 8
local SEARCH = 56
local SPOTLIGHT_FIELD = 40
local CONTROL = 28
local TAB = 36
local TRAILING = 200
local DISABLED = 0.55
local MUTED = 0.6
local TILE = 75
local TILE_SYMBOL = 36
local CELL_PAD = 6
local CELL_GAP = 7
local TOGGLE = 24
local RADIUS = 28
local ROW_RADIUS = 14 -- concentric with 28 pt app icons (~6 pt curve) + 8 pt pad
local ROW_MOTION = table.freeze({ duration = 0.12, curve = "fastEffects" })
local PALETTE_ENTER = table.freeze({ opacity = 0, scale = 0.97, dy = -6, curve = "fastSpatial" })

-- Fills OmniWM's Default palette (widgets/command-palette/init.luau) draws,
-- by which the hooks find its dividers and its segmented tracks.
local DEFAULT_DIVIDER = "foreground/0.10"
local DEFAULT_TRACK = "foreground/0.06"

local SHORTCUT = { fill = glass.FILL.control, color = "secondaryForeground", mono = true }

local TONES = {
    neutral = { fill = "secondaryForeground/0.18" },
    accent = { fill = "accent/0.12", color = "accent" },
    danger = { fill = "error/0.18", border = "error/0.65", color = "error" },
    warning = { fill = "warning/0.16", color = "warning" },
    shortcut = SHORTCUT,
    shortcutMuted = { fill = SHORTCUT.fill, color = SHORTCUT.color, mono = true, opacity = MUTED },
}

local palette = {}

function palette.add(hooks, theme)
    -- Gives a control its pointer feedback: `hover` (nil for none) fading in
    -- smoothly, a dip to `scale` (nil for none) on the theme's spring while
    -- pressed, `pressFill` (defaulting to theme.pressFill on standard hover),
    -- and `animate` for its own changes.
    local function pressable(props, hover: string?, scale: number?, animate: any?, pressFill: string?)
        props.hover = hover
        props.hoverAnimate = "smooth"
        props.pressScale = scale
        props.pressAnimate = theme.spring
        props.animate = animate
        if pressFill ~= nil then
            props.pressFill = pressFill
        elseif hover == theme.hover and theme.pressFill ~= nil then
            props.pressFill = theme.pressFill
        end
        return props
    end

    -- On a selected (accent) row, badges turn to white on a faint white,
    -- keeping danger badges red so destructive actions stay distinct.
    local function badge(item, selected: boolean)
        local tone = TONES[item.tone] or TONES.neutral
        local color = if selected then theme.selectedText else tone.color
        local fill = if selected
            then (if item.tone == "danger" then "error/0.75" else "accentForeground/0.18")
            else tone.fill
        local row = {
            gap = 4,
            pad = 4,
            radius = glass.RADIUS.chip,
            fill = fill,
            border = if selected then nil else tone.border,
            borderWidth = if tone.border and not selected then 1 else nil,
            opacity = tone.opacity,
        }
        if item.symbol then
            row[#row + 1] = ui.symbol { name = item.symbol, size = 10, weight = "semibold", color = color }
        end
        row[#row + 1] = ui.text {
            text = item.text,
            size = if tone.mono then 10 else 11,
            weight = "semibold",
            color = color,
            style = if tone.mono then "mono" else nil,
        }
        return ui.row(row)
    end

    -- Plain Liquid Glass, as OmniWM's Default palette: the material draws
    -- its own rim. A border or drop shadow on top of it doubled the rim into
    -- a dark and a light ring at the corners. Crisp Spotlight enter/exit and
    -- Retina hairline dividers.
    hooks.commandPalettePanel = function(ctx, content)
        content.radius = RADIUS
        content.material = "glass"
        content.fill = content.fill or (if theme.popoverTint then theme.popoverTint(ctx) else nil)
        content.center = false
        content.open = content.open or 0.18
        content.close = content.close or 0.12
        content.enter = content.enter or PALETTE_ENTER
        local hairline = if theme.hairline
            then theme.hairline(ctx and { height = ctx.select("bar", "style", "height") })
            else 0.5
        local divider = content[2]
        if type(divider) == "table" and divider.h == 1 and divider.fill == DEFAULT_DIVIDER then
            divider.h = hairline
            divider.fill = theme.separator
        end
        local last = content[#content]
        if
            type(last) == "table"
            and type(last[2]) == "table"
            and last[2].w == 1
            and last[2].fill == DEFAULT_DIVIDER
        then
            last[2].w = hairline
            last[2].fill = theme.separator
        end
        return ui.column(content)
    end

    -- Spotlight search bar: regular weight (HIG avoids Light/Thin weights)
    -- and circular pressable controls.
    hooks.commandPaletteSearch = function(_ctx, m, input, width)
        input.h = SPOTLIGHT_FIELD
        input.size = 28
        input.weight = "regular"
        local row = { w = width, h = SEARCH, gap = 10, pad = 0, ui.box { w = 14, h = 1 } }
        if not m.unified then
            local symbol = "magnifyingglass"
            for _, mode in m.modes do
                if m.expanded and mode.selected then
                    symbol = mode.symbol
                end
            end
            row[#row + 1] = ui.symbol { name = symbol, size = 20, weight = "medium", color = "secondaryForeground" }
        end
        row[#row + 1] = ui.input(input)
        if m.browseModes then
            row[#row + 1] = ui.stack(pressable({
                w = CONTROL,
                h = CONTROL,
                radius = CONTROL / 2,
                onClick = "palette menu modes",
                help = "Browse modes",
                ui.symbol { name = "square.grid.2x2", size = 16, color = "secondaryForeground" },
            }, theme.hover, theme.press))
        end
        if m.query ~= "" then
            row[#row + 1] = ui.stack(pressable(
                glass.circle(22, {
                    onClick = "palette clear",
                    help = "Clear",
                    ui.symbol { name = "xmark.circle.fill", size = 15, color = "secondaryForeground" },
                }),
                theme.hover,
                theme.press
            ))
        end
        row[#row + 1] = ui.box { w = 14, h = 1 }
        return ui.row(row)
    end

    hooks.commandPaletteAction = function(_ctx, item)
        local node = {
            gap = 6,
            pad = 6,
            radius = 12,
            fill = glass.FILL.control,
            ui.symbol { name = item.symbol, size = 12, weight = "medium" },
            ui.text { text = item.title, size = 12, weight = "medium" },
        }
        local hover, pressFill = glass.raise(node.fill)
        pressable(node, hover, theme.press, theme.spring, pressFill)
        if item.shortcut ~= "" then
            node[#node + 1] = badge({ text = item.shortcut, tone = "shortcut" }, false)
        end
        return ui.row(node)
    end

    -- Make launcher filter/view segmented tracks concentric with 24 pt toggles (12 + 2 = 14).
    hooks.commandPaletteToolbar = function(_ctx, _m, props)
        for _, child in ipairs(props) do
            if type(child) == "table" and child.pad == 2 and child.fill == DEFAULT_TRACK then
                child.radius = TOGGLE / 2 + 2
            end
        end
        return ui.row(props)
    end

    hooks.commandPaletteBadge = function(_ctx, item)
        return badge(item, false)
    end

    hooks.commandPaletteTabs = function(_ctx, m)
        local row = { gap = 8, h = 56 }
        for _, mode in m.modes do
            local live = mode.enabled and not mode.selected
            row[#row + 1] = ui.stack(
                pressable(
                    {
                        key = "mode-" .. mode.id,
                        w = TAB,
                        h = TAB,
                        radius = TAB / 2,
                        fill = if mode.selected then theme.selected else "foreground/0.06",
                        opacity = if mode.enabled then 1 else 0.38,
                        onClick = if mode.enabled then "palette mode " .. mode.id else nil,
                        help = mode.title .. " (" .. mode.shortcut .. ")",
                        ui.symbol {
                            name = mode.symbol,
                            size = 15,
                            weight = if mode.selected then "semibold" else "medium",
                            color = if mode.selected then theme.selectedText else "secondaryForeground",
                        },
                    },
                    if live then "foreground/0.12" else nil,
                    if live then theme.press else nil,
                    theme.spring,
                    if live then "foreground/0.18" else nil
                )
            )
        end
        return ui.row(row)
    end

    hooks.commandPaletteChip = function(_ctx, item, kind)
        if item.symbol ~= "" then
            return ui.stack(pressable({
                w = TOGGLE,
                h = TOGGLE,
                radius = TOGGLE / 2,
                fill = if item.selected then "foreground/0.14" else nil,
                ui.symbol {
                    name = item.symbol,
                    size = 12,
                    color = if item.selected then "foreground" else "secondaryForeground",
                },
            }, if item.selected then nil else theme.hover, theme.press, theme.spring))
        end
        local accentSelected = item.selected and kind == "chip"
        local selected = if kind == "chip" then theme.selected else "foreground/0.14"
        local fill = if item.selected then selected elseif kind == "chip" then "secondaryForeground/0.12" else nil
        local hover, pressFill = theme.hover, nil
        if item.selected then
            hover = nil
        elseif fill ~= nil then
            hover, pressFill = glass.raise(fill)
        end
        return ui.row(pressable({
            pad = 6,
            radius = 12,
            fill = fill,
            ui.text {
                text = item.title,
                size = 11,
                weight = "medium",
                color = if accentSelected then theme.selectedText else nil,
            },
        }, hover, theme.press, theme.spring, pressFill))
    end

    -- The width of a badge's text, as badge() draws it.
    local function badgeTextWidth(ctx, item): number
        local tone = TONES[item.tone] or TONES.neutral
        return glass.textWidth(ctx, item.text or "", if tone.mono then 10 else 11, "semibold")
    end

    hooks.commandPaletteRow = function(ctx, item, width)
        local selected = item.selected
        local text = if selected then theme.selectedText else nil
        local faint = if selected then "accentForeground/0.8" else "secondaryForeground"
        local trailing = { gap = 8 }
        if item.hint then
            trailing[#trailing + 1] = ui.text { text = item.hint, size = 11, weight = "medium", color = faint }
            if item.hintShortcut and item.hintShortcut ~= "" then
                trailing[#trailing + 1] = badge({ text = item.hintShortcut, tone = "shortcut" }, selected)
            end
        end
        for _, entry in item.badges do
            trailing[#trailing + 1] = badge(entry, selected)
        end
        local right = { gap = 4 }
        if #trailing > 0 then
            right[#right + 1] = ui.row(trailing)
        end
        for _, mark in item.marks do
            right[#right + 1] = badge(mark, selected)
        end
        local hasIcon = item.kind ~= "menu"
        local hasTrailing = item.hint ~= nil or #item.badges > 0 or #item.marks > 0
        local reserved = 0
        if hasTrailing then
            local est = 0
            if item.hint then
                est += glass.textWidth(ctx, item.hint, 11, "medium") + 12
                if item.hintShortcut and item.hintShortcut ~= "" then
                    est += badgeTextWidth(ctx, { text = item.hintShortcut, tone = "shortcut" }) + 16
                end
            end
            for _, entry in item.badges do
                est += badgeTextWidth(ctx, entry) + (if entry.symbol then 14 else 0) + 16
            end
            for _, mark in item.marks do
                est += badgeTextWidth(ctx, mark) + (if mark.symbol then 14 else 0) + 16
            end
            reserved = math.clamp(est, 48, TRAILING)
        end
        local titleW = math.max(width - 2 * INNER - (if hasIcon then ICON + 10 else 0) - reserved, 1)
        local title = ui.text {
            text = item.title,
            size = 13,
            weight = "medium",
            color = text,
            maxWidth = math.max(titleW - (if item.pinned then 14 else 0), 1),
        }
        local label = {
            grow = 1,
            gap = 2,
            center = false,
            if item.pinned
                then ui.row { gap = 4, title, ui.symbol { name = "pin.fill", size = 10, color = faint } }
                else title,
        }
        if item.subtitle ~= "" then
            label[#label + 1] = ui.text { text = item.subtitle, size = 11, color = faint, maxWidth = titleW }
        end
        -- Keyboard selection snaps instantaneously like native Spotlight; mouse
        -- hover and click press stay smooth.
        local body = {
            w = width,
            gap = 10,
            pad = INNER,
            radius = ROW_RADIUS,
            fill = if selected then theme.selected else nil,
            opacity = if item.enabled then nil else DISABLED,
        }
        pressable(
            body,
            if item.enabled and not selected then theme.hover else nil,
            if item.enabled then glass.PRESS_ROW else nil
        )
        if hasIcon then
            body[#body + 1] = if item.icon.bitmap
                then ui.image { image = item.icon.bitmap, w = ICON, h = ICON, radius = 6 }
                elseif item.icon.symbol then ui.stack {
                    w = ICON,
                    h = ICON,
                    ui.symbol { name = item.icon.symbol, size = 20, color = faint },
                }
                else ui.icon {
                    app = item.icon.app,
                    pid = item.icon.pid,
                    w = ICON,
                    h = ICON,
                    placeholder = "app.fill",
                }
        end
        body[#body + 1] = ui.column(label)
        if hasTrailing then
            body[#body + 1] = ui.column(right)
        end
        return ui.row(body)
    end

    hooks.commandPaletteCell = function(_ctx, item, width, height)
        local tile = if item.icon.bitmap
            then ui.image { image = item.icon.bitmap, w = TILE, h = TILE, radius = 16 }
            elseif item.icon.app or item.icon.pid then ui.icon {
                app = item.icon.app,
                pid = item.icon.pid,
                w = TILE,
                h = TILE,
                placeholder = "app.fill",
            }
            else ui.symbol {
                name = item.icon.symbol or "app.fill",
                size = TILE_SYMBOL,
                weight = "regular",
                color = if item.selected then theme.selectedText else "secondaryForeground",
            }
        return ui.column(pressable({
            w = width,
            h = height,
            gap = CELL_GAP,
            pad = CELL_PAD,
            radius = 22,
            fill = if item.selected then theme.selected else nil,
            ui.stack {
                w = TILE,
                h = TILE,
                radius = 16,
                fill = if item.selected then "accentForeground/0.14" else "secondaryForeground/0.12",
                tile,
            },
            ui.text {
                text = item.title,
                size = 12,
                weight = "medium",
                maxWidth = width - 2 * CELL_PAD,
                color = if item.selected then theme.selectedText else nil,
                lines = if item.kind == "file" then 2 else 1,
            },
        }, if item.selected then nil else theme.hover, theme.press, ROW_MOTION))
    end

    return hooks
end

return table.freeze(palette)
