-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
-- Copyright (C) 2026 olujicz
--
-- Modified by olujicz: 2026-12-07 to 2026-12-10. Takes the place of
-- OmniWM's Default lib/look.luau, which builds the Default skin
-- (lib/skin.luau) with capsules and a glass command palette panel; Mullion
-- keeps that start and passes in its own hooks, listed below.
--
-- Mullion: the vertical workspace bar on Liquid Glass capsules. Built on the
-- Default skin; the hooks must be passed into skin() because the table it
-- returns is read-only. The parts live in lib/mullion/:
-- * glass.luau: the capsules' colours, sizes and motion;
-- * workspace-hooks.luau: workspaces, scratchpads and their window icons;
-- * pills.luau: the bottom pills, tiles, OmniWM's bar buttons and the clock;
-- * palette.luau: the command palette;
-- * system-stats.luau: the system stats panel's network section;
-- * controls-ui.luau: the sliders and toggles in the popovers, and
--   media-panel.luau, network-panels.luau and control-center.luau, the
--   popovers built from them;
-- * weather-panel.luau: the Weather popover.
-- This file puts them together with the pop-up panels and sections.

local glass = require("./mullion/glass")
local controlsUI = require("./mullion/controls-ui")
local nowPlaying = require("./mullion/media-panel")
local networkPanels = require("./mullion/network-panels")
local controlCenter = require("./mullion/control-center")
local pills = require("./mullion/pills")
local workspaceHooks = require("./mullion/workspace-hooks")
-- The command palette in the same glass (lib/mullion/palette.luau).
local palette = require("./mullion/palette")
local systemStats = require("./mullion/system-stats")
local weatherPanel = require("./mullion/weather-panel")
-- Panel titles, section labels and list rows (lib/mullion/parts.luau).
local parts = require("./mullion/parts")

local HOVER, SEL_SYMBOL = glass.HOVER, glass.SEL_SYMBOL
local IDLE_SYMBOL = glass.IDLE_SYMBOL

-- Footer action rows, which look.panel separates with a hairline.
local marks = require("./mullion/marks")
local footerRow = require("./mullion/footer")
local SEPARATOR = glass.SEPARATOR

-- The hairlines separateActions drew, so footerOf can take one along.
local separators: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any

-- One hairline above each run of footer action rows (lib/actions.luau) that
-- follows other content, as macOS sets its settings rows apart.
local function separateActions(column, hairline: number)
    local index = 2
    while column[index] ~= nil do
        local width = marks.actions[column[index]]
        if width and not marks.actions[column[index - 1]] then
            local line = ui.box{ w = width, h = hairline, fill = SEPARATOR }
            separators[line] = true
            table.insert(column, index, line)
            index += 1
        end
        index += 1
    end
end

-- Takes the run of footer rows that ends a panel, with its hairline, out of
-- the panel's last child chain (columns without their own padding or
-- scrolling, `depth` deep), and returns it; nil when the panel does not end
-- with one.
local function footerOf(node, depth: number)
    local last = node[#node]
    if type(last) ~= "table" then
        return nil
    end
    if not marks.actions[last] then
        if depth <= 1 or (last.pad or 0) ~= 0 or last.scroll then
            return nil
        end
        return footerOf(last, depth - 1)
    end
    local first = #node
    while first > 1 and marks.actions[node[first - 1]] do
        first -= 1
    end
    if first > 1 and separators[node[first - 1]] then
        first -= 1
    end
    local footer = {}
    for index = first, #node do
        footer[#footer + 1] = node[index]
    end
    for _ = first, #node do
        table.remove(node)
    end
    return footer
end

-- Space around a panel's footer, from the macOS 27 UI Kit's menus: 6 pt
-- under the last row and 5 pt between the hairline and the first.
local FOOTER_BOTTOM, FOOTER_GAP = 6, 5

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

-- Row heights OmniWM's Default Hidden Bar menu
-- (widgets/hidden-bar-menu/init.luau) gives its separators and its rows, by
-- which hiddenMenuPanel tells them apart.
local HIDDEN_SEPARATOR_H, HIDDEN_ROW_H = 9, 28

-- Native macOS 27 Golden Gate popover widths (280 + 28 pad = 308 pt total).
local PANEL_WIDTH = 280
-- media: the least Now Playing's content takes beside its 104 pt artwork
-- (media-panel.luau); batteries: the Batteries panel (batteries-panel.luau).
local PANEL_WIDTHS = table.freeze({
    ["control-center"] = 280,
    ["system-stats"] = 280,
    batteries = 280,
    media = 304,
    workspaces = 252,
})

-- Tile fills behind status symbols in the bottom pills, by kind: an alert
-- (the Live Activity's CPU, memory, meeting, Wi-Fi, Keep Awake and Secure
-- Input tiles), a privacy indicator in use (camera, microphone), and muted.
local STATUS_FILL = table.freeze({ alert = 0.14, privacy = 0.16, muted = 0.18 })

-- Filled in below; hooks reach the finished look helpers through it.
local L

local hooks = {
    width = PANEL_WIDTH,
    widths = PANEL_WIDTHS,
    -- Status glyphs in the bottom pills (before the bar scale): 18 pt on the
    -- default 48 pt bar, a step above the workspace symbols, and secondary like
    -- them so nothing at rest outshines the selection.
    controlGlyph = 12,
    controlTint = IDLE_SYMBOL,
    -- A symbol alone in a pill tile takes the room a caption would: this
    -- times controlGlyph (pills.captionedTile, the AirPods orb).
    captionlessGlyph = 1.15,
    -- The volume tile's speaker and headphones: a step under that, since the
    -- vector speaker fills more of its box than an SF Symbol.
    volumeGlyph = 1.1,
    -- The keyboard layout chip in the controls pill, in points per 32 pt of
    -- tile width: its height and its text size.
    layoutChip = table.freeze({ base = 32, h = 17, text = 9 }),
    -- A status tile's fill: color at the opacity for kind (STATUS_FILL).
    statusFill = function(color: string, kind: string): string
        return color .. "/" .. tostring(STATUS_FILL[kind])
    end,
    capsules = true,
    -- Hover for buttons in the bottom pills and pop-up panels, the same as
    -- the workspace tiles.
    hover = HOVER,
    controlHover = HOVER,
    -- Circular Liquid Glass icon buttons inside popovers (matching
    -- primaryButton's 36x36 / radius 18 and Calendar's today circle) with a
    -- spring press dip. Active toggles (color == "accent") gain a soft tinted
    -- pill like macOS Control Center and Music.
    primaryButton = { w = 36, h = 36, radius = 18, fill = "foreground/0.12",
        hover = "foreground/0.18", pressFill = "foreground/0.24" },
    button = function(name, action, props)
        local color = props.color
        local size = props.size or 14
        local pulse = props.pulse
        local glyphDx = props.glyphDx
        props.color = nil
        props.size = nil
        props.pulse = nil
        props.glyphDx = nil
        props.w = props.w or 28
        props.h = props.h or 28
        props.radius = props.radius or math.min(props.w, props.h) / 2
        if color == "accent" and props.fill == nil and action ~= nil then
            props.fill = "accent/0.16"
            props.hover = props.hover or "accent/0.24"
            props.pressFill = props.pressFill or "accent/0.30"
        end
        if action ~= nil then
            props.hover = props.hover or HOVER
            glass.pressable(props)
        end
        props.onClick = action
        props[#props + 1] = L.glyph{ name = name, size = size, weight = "medium", color = color,
            dx = glyphDx, pulse = pulse, animate = glass.GENTLE }
        return ui.stack(props)
    end,
    modeChip = pills.modeChip,
    -- Pop-up panels matching native macOS 27 menu bar popovers: smoky Liquid
    -- Glass (NSGlassEffectView draws its own specular rim and shadow) with the
    -- crisp 20 pt corner curve used by Sound, Weather, Bluetooth and menus.
    panel = function(ctx, props)
        props.pad = props.pad or glass.PANEL_PAD
        props.gap = props.gap or 8
        props.center = false
        props.radius = props.radius or 20
        props.material = "glass"
        props.fill = props.fill or glass.popoverTint(ctx)
        props.open = props.open or PANEL_OPEN
        props.close = props.close or PANEL_CLOSE
        props.enter = props.enter or glass.panelEnter(ctx)
        separateIn(props, glass.hairlineFor(ctx), 3)
        -- A footer sits closer to the panel's edge than the content above
        -- it, as in macOS menus: the panel keeps FOOTER_BOTTOM padding, the
        -- content the rest of it.
        local footer = if props.pad > FOOTER_BOTTOM then footerOf(props, 3) else nil
        if footer then
            local inset = props.pad - FOOTER_BOTTOM
            local bleed = math.min(6, inset)
            local body = { pad = inset, gap = props.gap, center = false }
            for index, child in ipairs(props) do
                body[index] = child
            end
            for index = #props, 1, -1 do
                props[index] = nil
            end
            -- Rows follow each other with no gap, as menu rows do; only the
            -- hairline keeps FOOTER_GAP from the first one. Footer rows widen
            -- symmetrically by `bleed` into the panel margin so their text
            -- lines up flush with the panel header and hairline while hover
            -- highlights still keep comfortable horizontal padding.
            local aligned = { gap = 0, center = false }
            for index, child in ipairs(footer) do
                if separators[child] then
                    aligned[#aligned + 1] = ui.row{ gap = 0, center = false,
                        ui.box{ w = inset, h = 1 }, child }
                    if index == 1 then
                        aligned[#aligned + 1] = ui.box{ w = 1, h = FOOTER_GAP }
                    end
                elseif marks.actions[child] then
                    footerRow.widen(child, bleed)
                    aligned[#aligned + 1] = ui.row{ gap = 0, center = false,
                        ui.box{ w = inset - bleed, h = 1 }, child }
                else
                    aligned[#aligned + 1] = ui.row{ gap = 0, center = false,
                        ui.box{ w = inset, h = 1 }, child }
                end
            end
            props.pad, props.gap = FOOTER_BOTTOM, 0
            props[1] = ui.column(body)
            props[2] = ui.column(aligned)
        end
        return ui.column(props)
    end,
    -- A control module card inside a glass popover, matching macOS 27 Golden
    -- Gate Control Center: generous 14 pt corners, subtle inner fill, 12 pt
    -- padding (matching OmniWM's default skin so stock widgets' inner = width - 24
    -- lines up flush on both sides). Clickable cards get hover & spring press.
    group = function(props)
        props.pad = props.pad or 12
        props.gap = props.gap or 6
        props.radius = props.radius or 14
        props.fill = props.fill or "foreground/0.05"
        props.center = false
        if props.onClick or props.onRightClick then
            props.hover = props.hover or HOVER
            glass.pressable(props, 0.985)
        end
        return ui.column(props)
    end,
    -- System Stats: single smoky Liquid Glass sheet with hairline dividers
    -- between sections, matching Sound, Weather, Bluetooth, Wi-Fi and Batteries.
    systemStatsPanel = function(ctx, props, _m)
        local width = PANEL_WIDTHS["system-stats"]
        local divided = { w = glass.panelOuter(width), pad = glass.PANEL_PAD, gap = 10, scroll = props.scroll }
        for index, section in ipairs(props) do
            if index > 1 then
                divided[#divided + 1] = glass.divider(ctx, width)
            end
            divided[#divided + 1] = section
        end
        return L.panel(ctx, divided)
    end,
    -- Weather popover matching native macOS 27 Weather menu bar popover
    -- (weather-panel.luau).
    weatherPanel = function(ctx, m)
        return weatherPanel.panel(L, ctx, m, PANEL_WIDTH)
    end,
    -- Native macOS 27 Golden Gate Now Playing, Bluetooth, and Wi-Fi popovers
    -- (media-panel.luau, network-panels.luau).
    mediaPanel = function(ctx, m)
        return nowPlaying.panel(L, ctx, m, PANEL_WIDTHS.media)
    end,
    bluetoothPanel = function(ctx, m)
        return networkPanels.bluetoothPanel(L, ctx, m, PANEL_WIDTH)
    end,
    wifiPanel = function(ctx, m)
        return networkPanels.wifiPanel(L, ctx, m, PANEL_WIDTH)
    end,
    -- Control Center: native macOS 27 Golden Gate floating modular Liquid Glass
    -- Overview (capsules, white-on-active circular toggles, Now Playing
    -- squircle, Display/Sound slider pills) with a matching 308 pt floating tab
    -- switcher across all sub-tabs (control-center.luau).
    controlCenterPanel = function(ctx, props)
        return controlCenter.panel(L, ctx, props, PANEL_OPEN, PANEL_CLOSE)
    end,
    -- Hidden Bar menus styled like native macOS 27 menus (glass.MENU, as in
    -- Power): 24 pt rows with 8 pt corners, solid accent hover with white
    -- text, 11 pt separators and a 13 pt menu curve.
    hiddenMenuPanel = function(ctx, rows)
        local menu = glass.MENU
        rows.radius = menu.radius
        rows.pad = menu.pad
        rows.gap = 0
        local hairline = glass.hairlineFor(ctx)
        local height = menu.pad * 2
        local inner = if type(rows.w) == "number" then rows.w - menu.pad * 2 else nil
        for index, child in ipairs(rows) do
            if type(child) == "table" then
                if inner and type(child.w) == "number" then
                    child.w = inner
                end
                if child.h == HIDDEN_SEPARATOR_H and type(child[1]) == "table" then
                    child.h = menu.separatorH
                    child.pad = 5
                    if inner then
                        child[1].w = math.max(1, inner - 10)
                    end
                    child[1].h = hairline
                    child[1].fill = SEPARATOR
                elseif child.h == HIDDEN_ROW_H then
                    if child.onClick ~= nil then
                        glass.menuRow(ctx, child, child.key or ("row" .. index))
                    else
                        child.h = menu.rowH
                    end
                end
                height += child.h or menu.rowH
            end
        end
        local hidden = ctx.data.hiddenBar
        local most = hidden and hidden.maxHeight or 0
        rows.h = if most > 0 then math.min(height, most) else height
        return L.panel(ctx, rows)
    end,
    hiddenMenuRow = function(row, item, kind)
        if kind == "separator" then
            if type(row[1]) == "table" then
                row[1].fill = SEPARATOR
            end
        elseif kind == "title" then
            -- Title rows are single-child ui.box nodes in OmniWM's default
            -- Hidden Bar menu, so wrap the label in a row with 6 pt side
            -- spacers instead of inserting sibling boxes into the ui.box.
            local label = row[1]
            row.pad = 0
            if type(label) == "table" then
                label.weight = "semibold"
                row[1] = ui.row{ gap = 0, ui.box{ w = 6, h = 1 }, label, ui.box{ w = 6, h = 1 } }
            end
        elseif kind == "item" or kind == "back" then
            -- Wrap children in an inner row inside a gap = 0 outer row with
            -- 6 pt side spacers so 24 pt menu rows keep exact 6 pt side insets
            -- regardless of row.gap and full vertical room for 13 pt labels.
            local inner = { gap = row.gap, grow = 1 }
            for index, child in ipairs(row) do
                if type(child) == "table" and child.size == 13 then
                    child.weight = "medium"
                end
                inner[index] = child
            end
            for index = #row, 1, -1 do
                row[index] = nil
            end
            row.pad = 0
            row.gap = 0
            row[1] = ui.box{ w = 6, h = 1 }
            row[2] = ui.row(inner)
            row[3] = ui.box{ w = 6, h = 1 }
        end
    end,
    -- Multi-window picker: lead the header with the app's icon and make rows
    -- match Mullion's list row radius, highlighting the focused window subtly.
    pickerHeader = function(header, item)
        local title = header[1]
        if type(title) == "table" then
            title.size = 13
            if item and item.bundle and type(title.maxWidth) == "number" then
                title.maxWidth = math.max(40, title.maxWidth - 28)
            end
        end
        if item and item.bundle then
            table.insert(header, 1, ui.icon{ app = item.bundle, w = 20, h = 20, placeholder = "app.fill" })
        end
    end,
    pickerRow = function(row, window, _item)
        row.radius = L.radius(10)
        if window and window.focused then
            row.fill = "foreground/0.07"
            row.hover = "foreground/0.12"
            if type(row[1]) == "table" then
                row[1].weight = "medium"
            end
        end
        glass.pressable(row, 0.98)
    end,
    -- Bar scale is 1.5 at the default 48 pt (48 / 32): icon 16.5 -> 24.75 pt
    -- (~59% of the 42 pt glass capsule, matching the macOS 27 Dock's ~62%
    -- icon-to-glass ratio) in a 27.75 pt slot (18.5), keeping multi-app active
    -- workspaces compact while leaving clean breathing room for the focused-app
    -- Dock dot. The same ratio holds at 40, 44 and 50 pt. barSymbol and symbol:
    -- OmniWM widgets' bar glyphs, the controls pill's 12 pt (18 pt on the
    -- 48 pt bar) instead of the Default skin's larger ones.
    size = { icon = 16.5, slot = 18.5, barSymbol = 12, symbol = 12 },

    bar = pills.barButton,
    barSymbolProps = function(ctx, props)
        if props.size == nil then
            props.size = L.px(ctx, "barSymbol")
        end
        if props.weight == nil then
            props.weight = L.barWeight
        end
        return props
    end,
    isVertical = glass.isVertical,
    barTextSize = glass.barTextSize,
    tileHeight = glass.tileHeight,
    captionSize = glass.captionSize,
    hairline = glass.hairline,
    -- A panel's width around content this wide (glass.panelOuter).
    panelOuter = glass.panelOuter,
    -- A section divider in a panel: look.divider(ctx, width); look.separator
    -- is its colour, for hairlines of other shapes.
    hairlineFor = glass.hairlineFor,
    divider = glass.divider,
    separator = SEPARATOR,
    -- A panel's title, with an optional status on its right; heading matches
    -- panelTitle so stock widgets (Control Center sub-tabs) share one scale.
    heading = function(text: string, width: number?)
        return ui.row{ w = width, L.text{ text = text, size = 13, weight = "semibold", maxWidth = width } }
    end,
    panelTitle = function(text: string, width: number, status: string?)
        return parts.panelTitle(L, text, width, status)
    end,
    -- A section's grey label in a panel.
    sectionLabel = function(text: string, width: number?, grow: number?)
        return parts.sectionLabel(L, text, width, grow)
    end,
    -- A panel's list row: badge, name, optional line under it and trailing
    -- elements (parts.ListRow).
    listRow = function(props: parts.ListRow)
        return parts.listRow(L, props)
    end,
    -- A row asking for a permission, with a lock (parts.promptRow).
    promptRow = function(text: string, command: string, width: number, symbol: string?)
        return parts.promptRow(L, text, command, width, symbol)
    end,
    -- A panel row's icon on a round badge, accent when on (glass.badge).
    badge = function(symbol: string, on: boolean, pulseKey: (string | number)?)
        return glass.badge(on, L.glyph{ name = symbol, size = 13, w = 15, h = 15,
            color = if on then "accentForeground" else "secondaryForeground",
            animate = glass.GENTLE }, nil, pulseKey)
    end,
    -- A speaker button that mutes and unmutes, red while muted. symbol
    -- replaces the unmuted speaker, as the app mixer's rows show a level.
    muteButton = function(muted: boolean, command: string, props, symbol: string?)
        props = props or {}
        props.size = props.size or 12
        props.fill = if muted then L.statusFill("error", "muted") else nil
        props.hover = if muted then "error/0.26" else props.hover
        props.pressFill = if muted then "error/0.32" else props.pressFill
        props.color = if muted then "error" else "secondaryForeground"
        props.help = if muted then "Unmute" else "Mute"
        props.pulse = props.pulse or glass.mutePulse(muted, props.key or command)
        local name = if muted then "speaker.slash.fill" else (symbol or "speaker.fill")
        return L.button(name, command, props)
    end,
    glass = glass.props,
    selectionFill = glass.selectionFill,
    slider = controlsUI.slider,
    -- The output volume row: mute, slider, max-volume glyph (controls-ui).
    volumeRow = function(ctx, opts)
        return controlsUI.volumeRow(L, ctx, opts)
    end,
    toggle = controlsUI.toggle,
    clockBar = pills.clockBar,
    pillWidth = glass.pillWidth,
    pill = pills.pill,
    tile = pills.tile,
    captionedTile = pills.captionedTile,
    pressable = glass.pressable,
    presence = glass.presence,
    bounce = glass.bounce,
    mutePulse = glass.mutePulse,
    speakerIcon = glass.speakerIcon,
    spring = glass.SPRING,
    gentle = glass.GENTLE,

    -- Control Center and Weather: standalone circular/captioned glass tiles.
    controlCenterBar = pills.controlCenterBar,
    weatherBar = pills.weatherBar,

    -- Wi-Fi, Bluetooth, Media and Volume are drawn inside the shared System
    -- and Live Activity capsules on the vertical bar; these empty slots only
    -- anchor each widget's own panel for "shell toggle" keyboard shortcuts.
    wifiIcon = pills.wifiIcon,
    bluetoothIcon = pills.bluetoothIcon,
    wifiBar = pills.anchor,
    bluetoothBar = pills.anchor,
    mediaBar = pills.anchor,
    volumeBar = pills.anchor,

    -- The system stats panel's network key and battery status
    -- (lib/mullion/system-stats.luau).
    systemStatsSection = function(ctx, kind, m, width)
        return systemStats.section(L, ctx, kind, m, width)
    end,

    systemStatsButton = function(_ctx, _glyph)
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
    hairline = glass.hairline,
    popoverTint = glass.popoverTint,
    panel = function(ctx, props)
        return L.panel(ctx, props)
    end,
}))
pills.bind(L)

return L
