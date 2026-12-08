-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
-- Copyright (C) 2026 olujicz
--
-- Mullion: the vertical workspace bar on Liquid Glass capsules. Built on the
-- Default skin; the hooks must be passed into skin() because the table it
-- returns is read-only. The parts live in lib/mullion/:
-- * glass.luau: the capsules' colours, sizes and motion;
-- * workspace-hooks.luau: workspaces, scratchpads and their window icons;
-- * pills.luau: the bottom pills, tiles, OmniWM's bar buttons and the clock;
-- * palette.luau: the command palette;
-- * system-stats.luau: the system stats panel's network section.
-- This file puts them together with the pop-up panels and sections.

local glass = require("./mullion/glass")
local pills = require("./mullion/pills")
local workspaceHooks = require("./mullion/workspace-hooks")
-- The command palette in the same glass (lib/mullion/palette.luau).
local palette = require("./mullion/palette")
local systemStats = require("./mullion/system-stats")

local HOVER, SEL_SYMBOL = glass.HOVER, glass.SEL_SYMBOL
local IDLE_SYMBOL, RADIUS = glass.IDLE_SYMBOL, glass.RADIUS

-- Footer action rows, which look.panel separates with a hairline.
local marks = require("./mullion/marks")
local SEPARATOR = "foreground/0.12"

-- One hairline above each run of footer action rows (lib/actions.luau) that
-- follows other content, as macOS sets its settings rows apart.
local function separateActions(column, hairline: number)
    local index = 2
    while column[index] ~= nil do
        local width = marks.actions[column[index]]
        if width and not marks.actions[column[index - 1]] then
            table.insert(column, index, ui.box{ w = width, h = hairline, fill = SEPARATOR })
            index += 1
        end
        index += 1
    end
end

local function separateIn(node, hairline: number, depth: number)
    separateActions(node, hairline)
    if depth <= 1 then
        return
    end
    for _, child in ipairs(node) do
        if type(child) == "table" and not marks.actions[child] then
            separateIn(child, hairline, depth - 1)
        end
    end
end

-- Pop-up panel motion: open and close times in seconds, matching macOS 27's
-- crisp cohesive popover sheets.
local PANEL_OPEN, PANEL_CLOSE = 0.22, 0.14

-- Filled in below; hooks reach the finished look helpers through it.
local L

local hooks = {
    -- Status glyphs in the bottom pills (before the bar scale): 15 pt on the
    -- bar, a step above the 13.6 pt workspace symbols, and secondary like them
    -- so nothing at rest outshines the selection.
    controlGlyph = 12,
    controlTint = IDLE_SYMBOL,
    capsules = true,
    -- Hover for buttons in the bottom pills and pop-up panels, the same as
    -- the workspace tiles.
    hover = HOVER,
    controlHover = HOVER,
    -- Circular Liquid Glass icon buttons inside popovers (matching
    -- primaryButton's 36x36 / radius 18 and Calendar's today circle) with a
    -- spring press dip.
    button = function(name, action, props)
        local color = props.color
        props.color = nil
        props.w = props.w or 28
        props.h = props.h or 28
        props.radius = props.radius or math.min(props.w, props.h) / 2
        if action ~= nil then
            props.hover = props.hover or HOVER
            glass.pressable(props)
        end
        props.onClick = action
        props[#props + 1] = L.glyph{ name = name, size = 14, weight = "medium", color = color }
        return ui.stack(props)
    end,
    -- Corner radius for tiles and buttons inside the capsules (concentric).
    tileRadius = RADIUS,
    modeChip = pills.modeChip,
    -- Pop-up panels like macOS 27 Control Center / menu bar popovers: pure
    -- Liquid Glass so NSGlassEffectView draws its own specular rim and shadow
    -- and follows the system glass clarity setting. pad = 14 matches OmniWM's
    -- stock panels (w = X + 28); radius 24 with group radius 10 stays concentric.
    panel = function(ctx, props)
        props.pad = props.pad or 14
        props.gap = props.gap or 10
        props.center = false
        props.radius = props.radius or 24
        props.material = "glass"
        props.open = props.open or PANEL_OPEN
        props.close = props.close or PANEL_CLOSE
        local style = ctx.data.bar and ctx.data.bar.style
        separateIn(props, glass.hairline(style), 3)
        return ui.column(props)
    end,
    -- A control module card inside a glass popover, matching macOS 27 Control
    -- Center: subtle inner fill with 12 pt padding (matching OmniWM's default
    -- skin so stock widgets' inner = width - 24 lines up flush on both sides).
    group = function(props)
        props.pad = props.pad or 12
        props.gap = props.gap or 8
        props.radius = props.radius or 10
        props.fill = props.fill or "foreground/0.05"
        props.center = false
        return ui.column(props)
    end,
    -- Bar scale is 1.375 at the default 44 pt (44 / 32): slot 22.4 -> 30.8 pt,
    -- within the 32 pt inner width of the panels (see glass.inner), so icons
    -- and their hover/focus growth stay inside. Icon 18.4 -> 25.3 pt leaves
    -- 2.75 pt around each glyph. The same holds at 40 and 48 pt, as both
    -- scale alike. barSymbol and symbol: OmniWM widgets' bar glyphs, the
    -- controls pill's 12 pt (16.5 pt on the bar) instead of the Default
    -- skin's larger ones.
    size = { icon = 18.4, slot = 22.4, barSymbol = 12, symbol = 12 },

    bar = pills.barButton,
    tileHeight = glass.tileHeight,
    captionSize = glass.captionSize,
    hairline = glass.hairline,
    glass = glass.props,
    clockBar = pills.clockBar,
    pillWidth = glass.pillWidth,
    pill = pills.pill,
    tile = pills.tile,
    captionedTile = pills.captionedTile,
    pressable = glass.pressable,
    presence = glass.presence,
    spring = glass.SPRING,

    -- Wi-Fi, Bluetooth and Control Center: OmniWM's own buttons on a glass
    -- tile (bar above), shown as the helper's options say (lib/mullion/menubar).
    wifiBar = pills.hiddenUnless("wifi"),
    bluetoothBar = pills.hiddenUnless("bluetooth"),
    controlCenterBar = pills.hiddenUnless("controlCenter"),

    -- Media, volume and stats are drawn by the shared controls pill
    -- (widgets/controls) on the vertical bar; these empty slots only
    -- anchor each widget's own panel.
    mediaBar = pills.anchor,
    volumeBar = pills.anchor,

    -- The system stats panel's network key and battery status
    -- (lib/mullion/system-stats.luau).
    systemStatsSection = function(ctx, kind, m, width)
        return systemStats.section(L, ctx, kind, m, width)
    end,

    systemStatsButton = function(ctx, _glyph)
        if not ctx.data.bar.style.vertical then
            return nil
        end
        return { w = 1, h = 1, opacity = 0 } -- frame for the widget's own glyph
    end,
}

for name, hook in workspaceHooks do
    hooks[name] = hook
end

L = require("./skin")(palette.add(hooks, {
    hover = HOVER,
    selected = "accent/0.85",
    selectedText = SEL_SYMBOL,
    press = glass.PRESS,
    spring = glass.SPRING,
    panel = function(ctx, props)
        return L.panel(ctx, props)
    end,
}))
pills.bind(L)

return L
