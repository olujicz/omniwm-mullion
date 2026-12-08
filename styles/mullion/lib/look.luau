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

local HOVER, SELECTED, SEL_SYMBOL = glass.HOVER, glass.SELECTED, glass.SEL_SYMBOL
local IDLE_SYMBOL, RADIUS = glass.IDLE_SYMBOL, glass.RADIUS

-- Sections and footer action rows, which look.panel treats specially.
local marks = require("./mullion/marks")
local sectionBody = marks.sections
local SEPARATOR = "foreground/0.16"

-- One hairline above each run of footer action rows (lib/actions.luau) that
-- follows other content, as macOS sets its settings rows apart.
local function separateActions(column)
    local index = 2
    while column[index] ~= nil do
        local width = marks.actions[column[index]]
        if width and not marks.actions[column[index - 1]] then
            table.insert(column, index, ui.box{ w = width, h = 1, fill = SEPARATOR })
            index += 1
        end
        index += 1
    end
end

-- Pop-up panel motion: open and close times in seconds, and the stagger of
-- its first sections, as fractions of the open time.
local PANEL_OPEN, PANEL_CLOSE = 0.3, 0.16
local PANEL_STEP, PANEL_STAGGERED = 0.07, 6

-- Filled in below; hooks reach the finished look helpers through it.
local L

local hooks = {
    -- Status glyphs in the bottom pills (before the bar scale): 15 pt on the
    -- bar, a step above the 13.6 pt workspace symbols, and secondary like them
    -- so nothing at rest outshines the selection.
    controlGlyph = 12,
    controlTint = IDLE_SYMBOL,
    capsules = true,
    -- Hover for buttons in the bottom pills, the same as the workspace tiles.
    controlHover = HOVER,
    -- Corner radius for tiles and buttons inside the capsules (concentric).
    tileRadius = RADIUS,
    modeChip = pills.modeChip,
    -- Pop-up panels like macOS menu bar panels: lighter, clearer glass with a
    -- faint rim and soft shadow. Sections are flat, split by hairlines, not
    -- set on tiles.
    panel = function(ctx, props)
        props.pad = props.pad or 14
        props.gap = props.gap or 10
        props.center = false
        props.radius = 16 -- same curve as the windows
        props.material = "glass"
        props.fill = "background/0.45"
        props.border = "foreground/0.16"
        props.borderWidth = glass.hairline(ctx.data.bar and ctx.data.bar.style)
        props.shadow = "#00000059"
        props.shadowRadius = 16
        -- Opens a little slower than it closes, and its sections come in one
        -- after another, drifting out from the bar.
        props.open = props.open or PANEL_OPEN
        props.close = props.close or PANEL_CLOSE
        local style = ctx.data.bar and ctx.data.bar.style
        -- A section at the very top needs no line above it, also when the
        -- panel's content wraps its sections in a column (audio, Wi-Fi).
        local parent = props
        for _ = 1, 3 do
            separateActions(parent)
            local first = parent[1]
            if type(first) ~= "table" then
                break
            end
            if sectionBody[first] then
                parent[1] = sectionBody[first]
                break
            end
            parent = first
        end
        local drift = if style and style.position == "right" then 8 else -8
        for index, child in ipairs(props) do
            if index > PANEL_STAGGERED then
                break
            end
            if type(child) == "table" and child.enter == nil then
                local start = (index - 1) * PANEL_STEP
                child.enter = { opacity = 0, dx = drift, from = start, to = math.min(1, 0.55 + start),
                    curve = "fastSpatial" }
            end
        end
        return ui.column(props)
    end,
    -- A section: flat and flush with the panel's title, under a hairline.
    -- One that is clickable as a whole keeps a little padding so its hover
    -- highlight has room.
    group = function(props)
        local clickable = props.onClick ~= nil or props.hover ~= nil
        props.pad = props.pad or (if clickable then 6 else 0)
        props.gap = props.gap or 8
        props.radius = 10
        props.center = false
        local body = ui.column(props)
        if not props.w then
            return body
        end
        local section = ui.column{ w = props.w, gap = 10, center = false,
            ui.box{ w = props.w, h = 1, fill = SEPARATOR }, body }
        sectionBody[section] = body
        return section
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
    selected = SELECTED,
    selectedText = SEL_SYMBOL,
    press = glass.PRESS,
    spring = glass.SPRING,
    panel = function(ctx, props)
        return L.panel(ctx, props)
    end,
}))
pills.bind(L)

return L
