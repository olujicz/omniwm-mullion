-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 OmniNull — https://github.com/OmniNull/OmniWM
-- Copyright (C) 2026 olujicz
--
-- Mullion: the vertical workspace bar on Liquid Glass capsules. Built on the
-- Default skin; the hooks must be passed into skin() because the table it
-- returns is read-only.

-- Workspace labels by name; see lib/mullion/workspaces.luau to customize them.
local WORKSPACES = require("./mullion/workspaces")
-- Whether tiles that repeat a menu bar item show (widgets/helper).
local menubar = require("./mullion/menubar")
-- The command palette in the same glass (lib/mullion/palette.luau).
local palette = require("./mullion/palette")
local util = require("./mullion/util")
local systemStats = require("./mullion/system-stats")

-- The label for a workspace: its configured symbol, or else its name as text
-- (a number, or a name). nil keeps the default label.
local function workspaceLabel(name: string)
    local info = WORKSPACES[name]
    -- An entry needs a symbol (or text); anything else keeps the default label.
    if type(info) == "table" and (type(info.symbol) == "string" or type(info.text) == "string") then
        return info
    end
    if string.match(name, "^%d+$") then
        return { text = name }
    end
    -- Any other name as text: short ones in full at the label size, longer
    -- ones smaller and cut to the group's width (the tooltip has it all).
    if name ~= "" then
        return { text = name, long = utf8.len(name) ~= nil and utf8.len(name) > 3 }
    end
    return nil
end

-- How a symbol label shows its hint: "corner", "row" or "symbol" (hint in the tooltip only).
local MARKER = "row"

-- Liquid Glass, like the macOS 26 Dock: the bar itself is only a faint frost
-- (backgroundOpacity in shell.luau), and the workspaces and the bottom
-- controls each sit on a dark-tinted glass capsule with a faint light rim and
-- a soft shadow. The frost is too faint to show the bar's square corners, so
-- they don't clash with the rounded shapes.
-- A light tint (40%), like the Dock: the glass blur keeps busy wallpapers
-- in the background, and the wallpaper's colour still shows through.
local GLASS_TINT = "background/0.4"
-- Hints in secondary grey: muted grey was too faint at 10 pt on dark glass.
local IDLE_SYMBOL, IDLE_HINT = "secondaryForeground", "secondaryForeground"

-- Rim width for a bar this wide. 0.5 pt is one pixel on Retina, but half a
-- pixel on a 1x display such as a 1080p monitor, where it blurs into a faint,
-- broken edge. OmniWM doesn't tell styles the display's scale, so the bar width
-- stands in for it: 48 pt and wider is the width for a 1x display
-- (docs/bar-size.md) and gets a 1 pt rim, one pixel there too. The 44 pt
-- default and anything narrower are taken as Retina.
local function hairline(style): number
    return if style and (style.height or 44) >= 48 then 1 else 0.5
end

local function glassProps(items, style)
    items.material = "glass"
    items.fill = GLASS_TINT
    items.radius = 12 -- rounded rectangle like the windows beside it, not a full pill
    items.pad = 3
    items.border = "foreground/0.24"
    items.borderWidth = hairline(style)
    items.shadow = "#00000059"
    items.shadowRadius = 8
    return items
end

-- The bar is 44 pt wide and the default item 40 pt. Tiles are 32 pt, just
-- wider than the 30.8 pt icon slot; with the capsule's 3 pt padding the glass
-- is 38 pt wide.
local INSET = 8
local function inner(m) return m.item - INSET end

-- Inner width of the bottom pills, from the bar width like the workspace
-- metrics (item = bar width - 4), so the pills line up with the workspace tiles.
local function pillWidth(ctx)
    return math.max(16, ctx.data.bar.style.height - 4) - INSET
end

-- Tile corners: 9 = the capsule's 12 minus its 3 pt padding, so tiles follow
-- the capsule's curve.
local RADIUS = 9

-- Selection like a glass button: the active workspace is blue-tinted glass
-- with a white symbol and number; the focused app sits on a lighter plate.
-- Other groups stay bare until hovered; hover is strong enough to read on glass.
local HOVER, SELECTED, FOCUSED = "foreground/0.16", "accent/0.45", "accentForeground/0.25"
local SEL_SYMBOL, SEL_HINT = "accentForeground", "accentForeground"

-- Motion, after the Liquid Glass feel of the Dock and Control Center:
-- springs instead of fixed fades. SPRING settles quickly with a small
-- overshoot; buttons dip to PRESS while held, like a pressed glass key.
local SPRING = table.freeze({ response = 0.32, bounce = 0.3 })
local GENTLE = table.freeze({ response = 0.28, bounce = 0.12 })
local PRESS = 0.92

-- A soft shadow under large text on the glass.
local TEXT_SHADOW = "#00000040"
local TEXT_LIFT = table.freeze({ x = 0, y = 1 })

-- Adds press and hover motion to a button's props.
local function pressable(props, scale: number?)
    props.pressScale = scale or PRESS
    props.pressAnimate = SPRING
    props.animate = props.animate or GENTLE
    return props
end

-- Tiles and pills that come and go (alerts, the AirPods and mic pills,
-- menu bar tiles) grow in from slightly smaller and fade, and leave the
-- same way, instead of popping.
local function presence(props)
    props.appear = { opacity = 0, scale = 0.8, animate = SPRING }
    props.exit = { opacity = 0, scale = 0.8, animate = GENTLE }
    return props
end

-- Column shared by the workspaces and scratchpads: one glass capsule.
local function panelProps(items, style)
    items.pad = 0
    glassProps(items, style)
    -- Darker than the bottom capsules (55%): it is tall and crosses more of
    -- the wallpaper, and holds the most small symbols and hints.
    items.fill = "background/0.55"
    return items
end

local function panel(items, style)
    return ui.column(panelProps(items, style))
end

-- Group look shared by workspaces and scratchpads: tinted glass with a light
-- rim when active, bare otherwise.
local function paintGroup(node, active, style)
    node.radius = RADIUS
    if active then
        node.material = "glass"
        node.fill = SELECTED
        node.border = "foreground/0.28"
        node.borderWidth = hairline(style)
    end
    -- Hover: frosted glass, bright enough to read on the glass capsule.
    node.hover = HOVER
    node.hoverMaterial = "glass"
    -- The selection glides between workspaces; a click dips the group.
    pressable(node, 0.96)
end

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

-- Trackpad points per workspace step; a mouse wheel notch is one step.
local SCROLL_POINTS = 30

-- Scrolling steps through this bar's own workspaces, in bar order, and
-- stops at either end. It names the target workspace, so it works on the
-- display under the pointer, not only the one with keyboard focus.
local function scrollWorkspaces(ctx, event)
    local steps = util.scrollSteps(ctx, "workspaceScroll", event, SCROLL_POINTS)
    if steps == 0 then
        return
    end
    local list = ctx.data.bar.workspaces
    local current
    for index, workspace in list do
        if workspace.focused then
            current = index
        end
    end
    if not current then
        return
    end
    -- Up (positive) goes to the previous workspace, down to the next.
    local target = list[math.clamp(current - steps, 1, #list)]
    if target and not target.focused then
        omniwm.run("switch-workspace " .. target.id)
    end
end

-- Whether a workspace's display has keyboard focus. The bar marks each
-- display's active workspace focused; ctx.data.workspaces marks only the one
-- that has keyboard focus. Worked out afresh wherever it is needed (both
-- callers get ctx), so it is never stale: OmniWM calls workspaceMarker only
-- for some workspaces (labels on, or no window icons), so state handed over
-- from it went stale with labels off.
local function displayHasFocus(ctx, workspace): boolean
    if not workspace.focused then
        return true
    end
    for _, entry in ctx.data.workspaces or {} do
        if entry.id == workspace.id and entry.focused then
            return true
        end
    end
    return false
end

-- How much smaller than its slot windowIcon draws the focused window.
local FOCUSED_SHRINK = 2

-- The active workspace's glass as one shape behind the groups, which glides
-- (and stretches a little) to the next active workspace instead of fading
-- out on one group and in on another. cells gives each group's length along
-- the bar; gap is the space between groups. Calmer than SPRING, as a jump
-- from the first workspace to the last crosses most of the bar.
local SLIDE = table.freeze({ response = 0.36, bounce = 0.14 })

local function slidingSelection(ctx, cells, pills, style, m)
    local offset, active, activeIndex, measured = 0, nil, nil, true
    for index, cell in cells do
        local length = cell.length
        if length then
            -- windowIcon draws a focused window 2 pt shorter than the slot
            -- OmniWM counted for it.
            for _, item in cell.workspace.windows do
                if item.focused and not m.compact then
                    length -= FOCUSED_SHRINK
                end
            end
        end
        if cell.workspace.focused then
            active = { start = offset, length = length, away = not displayHasFocus(ctx, cell.workspace) }
            activeIndex = index
        end
        if length == nil then
            measured = false
        else
            offset += length + pills.gap
        end
    end
    if not measured then
        active = nil
    end
    if not active then
        -- No lengths (or no active workspace here): the group carries the
        -- glass itself, without the slide.
        local pill = activeIndex and pills[activeIndex]
        if pill then
            paintGroup(pill, true, style)
        end
        return nil
    end
    -- The active workspace of a display without keyboard focus: a plain
    -- frost, so only one display shows the accent.
    local away = active.away
    return ui.box{ key = "selection", align = "top", dy = active.start, w = inner(m), h = active.length,
        radius = RADIUS, material = "glass", fill = if away then "foreground/0.14" else SELECTED,
        border = if away then nil else "foreground/0.28", borderWidth = if away then nil else hairline(style),
        animate = SLIDE, trail = true }
end

-- Background tabs: windows of a tabbed column other than its active tab, by
-- window ID. A column is tabbed when one of its windows is the active tab.
-- windowIcon gets no ctx, so workspaceMetrics, which runs first in the same
-- render, fills this from the bar's workspaces; rebuilt on every render.
local backgroundTab: { [string]: boolean } = {}

local function findBackgroundTabs(ctx)
    table.clear(backgroundTab)
    local bar = ctx.data.bar
    for _, workspace in (bar and bar.workspaces) or {} do
        local tabbed = {}
        for _, item in workspace.windows do
            if item.column ~= nil and item.activeTab then
                tabbed[item.column] = true
            end
        end
        for _, item in workspace.windows do
            if item.column ~= nil and tabbed[item.column] and not item.activeTab then
                backgroundTab[item.id] = true
            end
        end
    end
end

-- Height of a one-symbol tile in the bottom pills (see widgets/controls).
local function tileHeight(w: number): number
    return math.round(w * 0.8)
end

-- Window mode / prefix / paused chip, shaped like a workspace tile: a faint
-- green (amber when paused) tile with the symbol. Drawn by the controls pill.
local function modeChip(style, w: number)
    local mode = style.keyboardMode
    if mode == nil or mode == "normal" then
        return nil
    end
    local tint = if mode == "paused" then "warning" else "success"
    local help = if mode == "paused" then omniwm.l10n("OmniWM shortcuts are paused.")
        elseif mode == "prefix" then omniwm.l10n("Prefix: the next key runs an OmniWM command. Escape cancels.")
        elseif mode == "named" then omniwm.l10n("Key mode: its keys run their commands until you press Escape.")
        else omniwm.l10n("Window mode: keys run OmniWM commands until you press Escape.")
    return ui.stack{ key = "mode", w = w, h = tileHeight(w), radius = RADIUS, fill = tint .. "/0.18",
        help = help,
        ui.symbol{ name = if mode == "paused" then "pause.fill" else "keyboard", size = math.round(w * 0.5),
            weight = "semibold", color = tint } }
end

-- Filled in below; hooks reach the finished look helpers through it.
local L

-- Content on its own glass capsule in the vertical bar, with `space` points
-- above and below; it grows in and fades out as it comes and goes.
local function capsule(column, space: number, style)
    table.insert(column, 1, ui.box{ w = 1, h = space })
    column[#column + 1] = ui.box{ w = 1, h = space }
    return ui.column(presence(glassProps({ ui.column(column) }, style)))
end

-- A tile in the bottom pills (see widgets/controls): `size` wide, one symbol
-- tall, with the hover and press motion of a button when it is one.
local function tile(size: number, child, props)
    props = props or {}
    props.w = size
    props.h = props.h or tileHeight(size)
    props.radius = RADIUS
    if props.onClick or props.onRightClick or props.onScroll then
        props.hover = props.hover or HOVER
        pressable(props)
    end
    props[1] = child
    return ui.stack(props)
end

-- Symbol over a small caption, as the alerts, batteries and headphones in
-- the bottom pills show them. text nil: the symbol alone, larger, centred
-- in a plain tile (the room the caption took goes to the symbol).
local CAPTIONLESS = 1.3

local function captionedTile(ctx, size: number, glyph: number, symbol: string, text: string?, color: string?, props)
    if not text then
        return tile(size, L.barGlyph(ctx, { name = symbol, size = glyph * CAPTIONLESS,
            color = color or IDLE_SYMBOL }), props)
    end
    props = props or {}
    props.w = size
    props.gap = 1
    props.center = true
    props.radius = RADIUS
    if props.onClick or props.onRightClick or props.onScroll then
        props.hover = props.hover or HOVER
        pressable(props)
    end
    props[1] = ui.box{ w = 1, h = 2 }
    props[2] = L.barGlyph(ctx, { name = symbol, size = glyph, color = color or IDLE_SYMBOL })
    props[3] = ui.text{ text = text, size = 9, weight = "bold", color = color or "secondaryForeground" }
    props[4] = ui.box{ w = 1, h = 2 }
    return ui.column(props)
end

-- Hook for an OmniWM bar widget that repeats a menu bar item: on the
-- vertical bar it draws nothing while the helper's option for `key` hides
-- it (lib/mullion/menubar), otherwise OmniWM's own button.
local function hiddenUnless(key: string)
    return function(ctx, _state)
        if ctx.data.bar.style.vertical and not menubar.shows(ctx, key) then
            return ui.box{ w = 0, h = 0 }
        end
        return nil
    end
end

-- Hook for a widget the controls pill draws on the vertical bar: an empty
-- slot that only anchors the widget's own panel.
local function anchor(ctx, _state)
    if not ctx.data.bar.style.vertical then
        return nil
    end
    return ui.box{ w = 1, h = 1 }
end

-- Bar button of any OmniWM widget (clock, Wi-Fi, Bluetooth, weather,
-- notifications, Control Center…) on the vertical bar: one tile on its own
-- glass capsule, the same footprint as the bottom pills, so a widget added
-- in Settings > Styles & Widgets > Bar fits in. The widget sets its click
-- and tooltip on the returned capsule.
local function barButton(ctx, props)
    local style = ctx.data.bar.style
    if props.symbol then
        table.insert(props, 1, L.glyph{ name = props.symbol, size = L.px(ctx, "symbol"), color = props.tint })
    end
    props.symbol, props.tint, props.hue, props.joined = nil, nil, nil, nil
    if props.onClick or props.onRightClick then
        props.hover = props.hover or HOVER
    end
    if not style.vertical then
        -- Mullion is drawn for a side bar; on a top or bottom bar, a plain row.
        props.gap = props.gap or 5
        props.pad = props.pad or 4
        props.radius = RADIUS
        props.h = props.h or style.height - 4
        return ui.row(props)
    end
    local w = pillWidth(ctx)
    props.w = w
    props.gap = props.gap or 1
    props.pad = 0
    props.center = true
    props.radius = RADIUS
    if props.onClick or props.onRightClick or props.onScroll then
        pressable(props)
    end
    -- A lone symbol sits in a tile like the controls pill's; more than one
    -- child (symbol and caption) stacks with a little room above and below.
    if #props <= 1 then
        props.h = props.h or tileHeight(w)
        return ui.column(presence(glassProps({ ui.stack(props) }, style)))
    end
    return capsule({ ui.column(props) }, 3, style)
end

L = require("./skin")(palette.add({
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
    modeChip = modeChip,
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
        props.borderWidth = hairline(ctx.data.bar and ctx.data.bar.style)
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
    -- within the 32 pt inner width of the panels (see inner()), so icons and
    -- their hover/focus growth stay inside. Icon 18.4 -> 25.3 pt leaves 2.75 pt
    -- around each glyph. The same holds at 40 and 48 pt, as both scale alike.
    -- barSymbol and symbol: OmniWM widgets' bar glyphs, the controls pill's
    -- 12 pt (16.5 pt on the bar) instead of the Default skin's larger ones.
    size = { icon = 18.4, slot = 22.4, barSymbol = 12, symbol = 12 },

    bar = barButton,
    tileHeight = tileHeight,
    glass = glassProps,

    -- Clock on the vertical bar: hours over minutes, then the weekday and
    -- day when the clock's "Show date" option is on. Click opens the
    -- calendar (month, events and reminders).
    clockBar = function(ctx, m)
        if not ctx.data.bar.style.vertical then
            return nil
        end
        if not menubar.shows(ctx, "clock") then
            return ui.box{ w = 0, h = 0 }
        end
        -- hover: the clock widget adds its click after this returns.
        local props = { gap = 0, hover = HOVER }
        if m.showIcon then
            props[#props + 1] = L.glyph{ name = "calendar", size = 11, color = IDLE_SYMBOL }
            props[#props + 1] = ui.box{ w = 1, h = 2 }
        end
        -- The hour leads, bold; the minutes sit lighter under it. A 1 pt
        -- shadow keeps both crisp over bright wallpaper through the glass.
        props[#props + 1] = ui.text{ text = m.hour, size = 16, weight = "bold", style = "rounded",
            shadow = TEXT_SHADOW, shadowRadius = 2, shadowOffset = TEXT_LIFT }
        props[#props + 1] = ui.text{ text = m.minute, size = 15, weight = "medium", style = "rounded",
            color = "foreground/0.8", shadow = TEXT_SHADOW, shadowRadius = 2, shadowOffset = TEXT_LIFT }
        if m.meridiem then
            props[#props + 1] = ui.text{ text = m.meridiem, size = 9, weight = "semibold", color = IDLE_HINT }
        end
        if m.showDate then
            local now = os.time()
            props[#props + 1] = ui.box{ w = 1, h = 3 }
            props[#props + 1] = ui.text{ text = ctx.format.date(now, "EEE") or "", size = 9, weight = "semibold",
                color = IDLE_HINT }
            props[#props + 1] = ui.text{ text = ctx.format.date(now, "d") or "", size = 9, weight = "semibold",
                color = IDLE_HINT }
        end
        props.help = m.date .. " " .. m.time
        return barButton(ctx, props)
    end,

    workspaceGroup = function(ctx, pills, cells, style, m)
        if not m.vertical then
            return nil
        end
        pills.gap = 4
        -- Scroll over the panel to step through this display's workspaces:
        -- up for the previous one, down for the next.
        pills.onScroll = scrollWorkspaces
        local selection = slidingSelection(ctx, cells, pills, style, m)
        if not selection then
            return panel(pills, style)
        end
        local column = { onScroll = scrollWorkspaces,
            ui.stack{ align = "top", selection, ui.column(pills) } }
        return panel(column, style)
    end,

    pillWidth = pillWidth,

    -- Shared column for the bottom pills (controls, AirPods, mic).
    pill = function(items, ctx)
        -- Same footprint as a workspace group, on its own glass capsule like
        -- the workspaces.
        items.w = pillWidth(ctx)
        return capsule(items, 2, ctx.data.bar.style)
    end,
    tile = tile,
    captionedTile = captionedTile,
    pressable = pressable,
    presence = presence,
    spring = SPRING,

    -- SF Symbols instead of emoji for workspace labels (HIG: sidebars use
    -- familiar SF Symbols, tinted with the accent color when selected).
    workspaceMarker = function(ctx, workspace, style, m, occupied)
        if not style.vertical then
            return nil
        end
        local displayFocused = displayHasFocus(ctx, workspace)
        local info = workspaceLabel(workspace.name)
        if not info then
            return nil
        end
        -- Active workspace on a display without keyboard focus: grey, like a
        -- Finder selection in an inactive window, so blue means "keys go here".
        local soft = workspace.focused and not displayFocused
        -- Empty workspaces get a compact row so they take less room.
        local compact = not occupied and not workspace.focused
        local size = math.round(m.icon * (if compact then 0.5 else 0.7))
        -- A text colour chosen in Settings > Bar replaces the idle grey.
        local idle = if style.textColor ~= nil then "foreground" else IDLE_SYMBOL
        local color = if workspace.focused then SEL_SYMBOL else idle
        local hint = if workspace.focused and not soft then SEL_HINT
            elseif soft then "secondaryForeground" elseif style.textColor ~= nil then "foreground" else IDLE_HINT
        local weight = if workspace.focused then "semibold" else "medium"
        local h = if compact then math.round(m.icon * 0.55) else math.round(m.icon * 0.8)
        local help = omniwm.l10n("Focus workspace %@", workspace.name)
        if info.shortcut then
            help ..= " (" .. info.shortcut .. ")"
        end
        local frame = { w = inner(m), h = h, target = "workspace " .. workspace.id, help = help }
        if info.text then
            -- A number or a short name, sized like a symbol; a longer name
            -- smaller, cut to fit.
            frame[1] = ui.text{ text = info.text, weight = weight, color = color,
                size = if info.long then math.max(9, math.round(size * 0.6)) else size,
                maxWidth = inner(m) - 4 }
        elseif MARKER == "row" and info.hint then
            -- Symbol and hint side by side, centred together.
            frame[1] = ui.row{ gap = 2, center = true,
                ui.symbol{ name = info.symbol, size = size * 0.85, weight = weight, color = color },
                ui.text{ text = info.hint, size = if compact then 8 else 10, weight = "semibold", color = hint } }
        elseif MARKER == "corner" and info.hint then
            -- Symbol, with the hint tucked into the corner clear of it.
            frame[1] = ui.symbol{ name = info.symbol, size = size * 0.85, weight = weight, color = color, dx = -3 }
            frame[2] = ui.text{ text = info.hint, size = if compact then 7 else 8, weight = "bold",
                align = "topTrailing", dx = -1, dy = 0, color = hint }
        else
            frame[1] = ui.symbol{ name = info.symbol, size = size, weight = weight, color = color }
        end
        return ui.stack(frame)
    end,

    -- No hairlines between the workspace label and its app icons.
    workspaceMetrics = function(ctx, style, _m)
        findBackgroundTabs(ctx)
        if style.vertical then
            -- "pills" pads each group 6 pt top and bottom, room for the focus
            -- zoom; focusCue skips its accent border (paintGroup draws the look).
            return { separator = false, indicator = "pills", focusCue = true }
        end
        return nil
    end,

    workspacePill = function(pill, workspace, style, m, occupied)
        if style.vertical then
            pill.w = inner(m)
        end
        -- On the vertical bar the active workspace's glass is the sliding
        -- selection behind the groups (slidingSelection), not the group's own.
        paintGroup(pill, workspace.focused and not style.vertical, style)
        pill.gap = 4
        -- Empty workspaces stay in place but recede.
        pill.opacity = if occupied or workspace.focused then 1 else 0.45
    end,

    -- Scratchpads: same panel, group shape and symbol style as the workspaces.
    scratchpadGroup = function(_ctx, items, style, _m)
        if not style.vertical or #items == 0 then
            return nil -- no empty frame when nothing is in a scratchpad
        end
        items.gap = 4
        return panel(items, style)
    end,

    scratchpadPill = function(node, scratchpad, style, m)
        if not style.vertical then
            return
        end
        node.w = inner(m)
        paintGroup(node, scratchpad.revealed or scratchpad.focused, style)
    end,

    scratchpadLabel = function(scratchpad, style, m, _text, _width)
        if not style.vertical then
            return nil
        end
        local active = scratchpad.revealed or scratchpad.focused
        return ui.stack{ w = inner(m), h = math.round(m.icon * 0.8),
            ui.symbol{ name = "tray.fill", size = math.round(m.icon * 0.6),
                weight = if active then "semibold" else "medium",
                -- White on the blue tile when open, like the active workspace symbol.
                color = if active then SEL_SYMBOL else "secondaryForeground" } }
    end,

    -- Wi-Fi, Bluetooth and Control Center: OmniWM's own buttons on a glass
    -- tile (bar above), shown as the helper's options say (lib/mullion/menubar).
    wifiBar = hiddenUnless("wifi"),
    bluetoothBar = hiddenUnless("bluetooth"),
    controlCenterBar = hiddenUnless("controlCenter"),

    -- Media, volume and stats are drawn by the shared controls pill
    -- (widgets/controls) on the vertical bar; these empty slots only
    -- anchor each widget's own panel.
    mediaBar = anchor,
    volumeBar = anchor,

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

    -- App badges (unread etc.) sit inside the icon's top-right corner like the
    -- Dock, ringed in the glass capsule's dark tint so they read against any icon.
    notificationBadge = function(item, mode, m)
        local ring = "background"
        if mode == "dot" then
            local size = math.max(7, math.round(m.icon * 0.32))
            -- 2 pt in from the corner, so the dot stays inside the workspace tile.
            return ui.box{ align = "topTrailing", dx = -2, dy = 2, w = size, h = size, radius = size / 2, fill = "badge",
                border = ring, borderWidth = 1.5 }
        end
        local height = math.max(12, math.round(m.icon * 0.5))
        return ui.row{ align = "topTrailing", dy = -2, h = height, radius = height / 2, fill = "badge",
            border = ring, borderWidth = 1,
            ui.box{ w = 3, h = 1 },
            ui.text{ text = item.badge, size = 9, weight = "bold", color = "#FFFFFFFF", maxWidth = m.slot - 6 },
            ui.box{ w = 3, h = 1 } }
    end,

    -- Window-count badge as a small grey capsule: it is information, not an
    -- alert, so it stays neutral and leaves the accent to the active workspace.
    countBadge = function(text, m)
        local size = math.max(12, math.round(m.icon * 0.5))
        -- Bottom-right, so it never covers an app badge (top-right).
        return ui.row{ align = "bottomTrailing", dx = 1, dy = 1, h = size, radius = size / 2,
            fill = "secondaryForeground", border = "background", borderWidth = 1,
            ui.box{ w = 3, h = 1 },
            ui.text{ text = text, size = 9, weight = "bold", color = "background" },
            ui.box{ w = 3, h = 1 } }
    end,

    -- Floating windows: a small, quiet marker instead of a full-size glyph and tray.
    floatingGroup = function(icons, style, m)
        if not style.vertical then
            return nil
        end
        local symbol = math.max(9, math.round(m.icon * 0.42))
        local group = { gap = 3, w = inner(m),
            ui.box{ w = 1, h = 2 },
            ui.symbol{ name = "macwindow.on.rectangle", size = symbol, w = symbol, h = symbol, weight = "regular",
                color = "mutedForeground", help = omniwm.l10n("Floating windows") } }
        for _, icon in ipairs(icons) do
            group[#group + 1] = icon
        end
        group[#group + 1] = ui.box{ w = 1, h = 2 }
        return ui.column(group), 4 + symbol + #icons * m.slot + (#icons + 2) * 3
    end,

    -- Dock-like hover growth; the focused app sits on a grey selection tile,
    -- 2 pt smaller than the slot so the focus zoom (1.1x) stays in the group.
    -- Radius 8: 1 pt inside the 9 pt group corner, so the two stay concentric.
    windowIcon = function(icon, _glyph, item, style, m)
        icon.hoverScale = 1.14
        icon.hoverAnimate = SPRING
        -- No pressScale here: on this inner node it takes the click, so the
        -- slot's "window focus" never ran. OmniWM's slot has no press motion.
        icon.radius = 8
        if style.vertical and item.focused then
            icon.w = m.slot - FOCUSED_SHRINK
            icon.h = m.slot - FOCUSED_SHRINK
            icon.fill = FOCUSED
        end
        -- A tab behind the active one recedes, so a tabbed column reads apart
        -- from a stacked one; hovering brings it back, as clicking shows it.
        if backgroundTab[item.id] then
            icon.opacity = 0.55
            icon.hoverOpacity = 1
        end
    end,
}, {
    hover = HOVER,
    selected = SELECTED,
    selectedText = SEL_SYMBOL,
    press = PRESS,
    spring = SPRING,
    panel = function(ctx, props)
        return L.panel(ctx, props)
    end,
}))

return L
