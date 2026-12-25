-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Workspace and scratchpad labels (the workspaceMarker and scratchpadLabel
-- hooks, which workspace-hooks.luau hands on): an SF Symbol or text label,
-- its tone by focus, and the shortcut hint it swaps to in place while Hyper
-- is held or OmniWM is in a keyboard mode.

local glass = require("./glass")
local vars = require("./vars")
local nav = require("./workspace-nav")
local render = require("./workspace-render")
-- Workspace labels by name; see lib/mullion/workspaces.luau to customize them.
local WORKSPACES = require("./workspaces")

local marks = {}

local inner = glass.inner

-- The vertical bar's idle monochrome tones; WORKSPACE_IDLE, for workspace
-- and scratchpad labels, is a step quieter than glass.IDLE_SYMBOL.
local WORKSPACE_IDLE = "foreground/0.82"
marks.WORKSPACE_IDLE = WORKSPACE_IDLE
-- Label tones: inactive labels in Duo, the active one on a display without
-- keyboard focus, and a shown shortcut hint. When auto-hide reveals the bar
-- over app windows, inactive tones step up so workspace sections stay crisp.
local QUIET_SYMBOL, SOFT_SYMBOL, HINT_TONE = "foreground/0.76", "foreground/0.88", "foreground/0.92"
local OVER_WINDOW_IDLE, OVER_WINDOW_QUIET = "foreground/0.92", "foreground/0.86"
-- Label symbol sizes and frame heights, as parts of the icon size; quiet
-- ones for inactive labels in Duo.
local LABEL_SIZE, QUIET_LABEL_SIZE = 0.62, 0.60
local LABEL_H, QUIET_LABEL_H = 0.80, 0.68

-- The label for a workspace: its configured symbol, or else its name as text
-- (a number, or a name). nil keeps the default label.
local function workspaceLabel(name: string): nav.Label?
    return nav.label(name, WORKSPACES)
end

-- A label's symbol (props for ui.symbol) and its shortcut hint (props for
-- ui.text) in one frame, crossfading and scaling in place into each other
-- when `show` changes, so the frame never changes size.
local HINT_SWAP = table.freeze({ response = 0.20, bounce = 0.08 })
local HINT_HIDDEN_SCALE = 0.65

-- A label's symbol or text node. The accent tone is drawn in layers for
-- contrast (glass.activeSymbolLayers): a foreground copy underneath, the
-- accent over it, so the frame's motion props go on the stack holding both.
local function labelNode(ctx, kind: string, props)
    if kind == "text" then
        props.fontSmoothing = glass.fontSmoothing(ctx)
    end
    local layers = if props.color == glass.sidebarActiveSymbol(ctx) then glass.activeSymbolLayers(ctx) else nil
    if layers == nil then
        return if kind == "text" then ui.text(props) else ui.symbol(props)
    end
    local holder: { [any]: any } = {
        key = props.key,
        opacity = props.opacity,
        scale = props.scale,
        animate = props.animate,
        decorative = props.decorative,
    }
    props.key, props.opacity, props.scale, props.animate = nil, nil, nil, nil
    for _, color in layers do
        local layer = table.clone(props)
        layer.color = color
        holder[#holder + 1] = if kind == "text" then ui.text(layer) else ui.symbol(layer)
    end
    return ui.stack(holder)
end

local function hintSwap(ctx, frame, show: boolean, symbol, hint)
    local multi = (utf8.len(hint.text) or #hint.text) > 1
    hint.size = if multi
        then math.max(10, math.round(symbol.size * 0.78))
        else math.max(10, math.round(symbol.size * 1.04))
    hint.maxWidth = frame.w - 4
    symbol.key, hint.key = "symbol", "hint"
    symbol.opacity, hint.opacity = if show then 0 else 1, if show then 1 else 0
    symbol.scale, hint.scale = if show then HINT_HIDDEN_SCALE else 1, if show then 1 else HINT_HIDDEN_SCALE
    symbol.animate, hint.animate = HINT_SWAP, HINT_SWAP
    symbol.decorative, hint.decorative = true, true
    frame[#frame + 1] = labelNode(ctx, "symbol", symbol)
    frame[#frame + 1] = labelNode(ctx, "text", hint)
    return frame
end

-- Whether shortcut hints show: Hyper held (the helper's mullion.hyper) or
-- an OmniWM keyboard mode. mullion.hyper is read without an age limit:
-- aging it would read os.time(), which OmniWM counts as ctx.data.seconds,
-- and redraw the workspaces every second. The helper publishes hyper=false
-- when it stops instead.
local function hintsActive(ctx, style): boolean
    local hyper = if ctx then vars.read(ctx, "mullion.hyper") else nil
    if hyper ~= nil and hyper.enabled == false then
        return false
    end
    local mode = style.keyboardMode
    return (hyper ~= nil and hyper.hyper == true) or mode == "prefix" or mode == "window" or mode == "named"
end

-- A label's symbol (or text) tone and its hint's: the accent symbol tone
-- when `active` on the display with keyboard focus, SOFT_SYMBOL (and
-- `softHint`) when active on another display, so accent unambiguously marks
-- where keyboard input goes, and `idle` (and HINT_TONE) otherwise.
local function labelTone(
    ctx,
    active: boolean,
    displayFocused: boolean,
    idle: string,
    softHint: string
): (string, string)
    if active and displayFocused then
        local accent = glass.sidebarActiveSymbol(ctx)
        return accent, accent
    elseif active then
        return SOFT_SYMBOL, softHint
    end
    return idle, HINT_TONE
end

-- A label's shortcut hint: `value` when it is text, else nil.
local function labelHint(value: any): string?
    return if type(value) == "string" and value ~= "" then value else nil
end

-- A workspace header's text size: a number or a short name sized like a
-- symbol (`size`), a longer name smaller, and never under the 10 pt floor.
local function labelTextSize(info: nav.Label, size: number, vertical: boolean): number
    return math.max(10, if info.long then math.round(size * (if vertical then 0.6 else 0.85)) else size)
end

-- A workspace header's frame: as wide as the group on the vertical bar, and
-- on a horizontal bar as tall, and as wide as a longer text label needs.
local function markerFrame(
    ctx,
    info: nav.Label,
    m,
    vertical: boolean,
    quiet: boolean,
    size: number,
    weight: string
): (number, number)
    local cross = inner(m)
    if vertical then
        return cross, math.round(m.icon * (if quiet then QUIET_LABEL_H else LABEL_H))
    end
    local text = info.text
    if text and (info.long or (utf8.len(text) or #text) > 2) then
        local measured = ctx.format.measure(text, { size = labelTextSize(info, size, false), weight = weight })
        return math.clamp(math.ceil(measured) + 8, math.round(cross * 0.72), math.round(cross * 2.4)), cross
    end
    return math.max(18, math.round(cross * 0.72)), cross
end

-- SF Symbols for workspace headers: monochrome by default on Liquid Glass
-- (HIG › Liquid Glass › Color on glass), with only the active workspace on the
-- keyboard-focused display taking the accent color.
function marks.workspaceMarker(ctx, workspace, style, m, occupied)
    local info = workspaceLabel(workspace.name)
    if not info then
        return nil
    end
    local vertical = style.vertical
    local focused = workspace.focused == true
    -- Empty workspaces stay compact so they take less space; on the vertical
    -- bar inactive occupied headers also step down slightly for Duo hierarchy.
    local compact = not occupied and not focused
    local duoQuiet = vertical and not focused and occupied
    -- Refined header scale matching macOS 27's 13 pt sidebar/toolbar symbols.
    local size = math.round(
        m.icon
            * (
                if compact
                    then (if vertical then 0.50 else QUIET_LABEL_SIZE)
                    elseif duoQuiet then QUIET_LABEL_SIZE
                    else LABEL_SIZE
            )
    )
    local floating = glass.overWindow(ctx)
    local idle = if style.textColor ~= nil
        then "foreground"
        elseif duoQuiet then (if floating then OVER_WINDOW_QUIET else QUIET_SYMBOL)
        else (if floating then OVER_WINDOW_IDLE else WORKSPACE_IDLE)
    local color, hintColor = labelTone(ctx, focused, render.displayHasFocus(ctx, workspace), idle, "foreground/0.9")
    local weight = if focused then "semibold" else "medium"
    local help = string.format("Focus workspace %s", workspace.name)
    if info.shortcut then
        help ..= " (" .. info.shortcut .. ")"
    end

    local frameW, frameH = markerFrame(ctx, info, m, vertical, compact or duoQuiet, size, weight)
    local frame = { w = frameW, h = frameH, target = "workspace " .. workspace.id, help = help }
    if info.text then
        -- Cut to fit. Numeric labels use rounded numerals to match the clock
        -- and badge counts.
        frame[1] = labelNode(ctx, "text", {
            text = info.text,
            weight = weight,
            color = color,
            style = if info.numeric then "rounded" else nil,
            size = labelTextSize(info, size, vertical),
            maxWidth = frameW - 4,
        })
        return ui.stack(frame)
    end
    local hint = labelHint(info.hint)
    if hint then
        -- Crossfade and scale between the SF Symbol and its shortcut hint
        -- in place when Hyper is held (mullion.hyper) or OmniWM enters a
        -- keyboard mode (prefix, window, named), keeping the frame size
        -- fixed so there is zero layout shift.
        hintSwap(
            ctx,
            frame,
            hintsActive(ctx, style),
            { name = info.symbol, size = size, weight = weight, color = color },
            {
                text = hint,
                weight = if focused then "bold" else "semibold",
                style = if string.match(hint, "^%d+$") ~= nil then "rounded" else nil,
                color = hintColor,
            }
        )
    else
        frame[1] = labelNode(ctx, "symbol", { name = info.symbol, size = size, weight = weight, color = color })
    end
    return ui.stack(frame)
end

-- A scratchpad's tray label, or its shortcut hint (the helper's
-- mullion.scratchpadHints, else workspaces.luau's). OmniWM passes no ctx:
-- it takes the render's (workspace-render.luau).
function marks.scratchpadLabel(scratchpad, style, m, _text, _width)
    local ctx = render.ctx
    local vertical = style.vertical
    local active = scratchpad.revealed or scratchpad.focused
    local duoQuiet = vertical and not active
    local floating = glass.overWindow(ctx)
    local color, hintColor = labelTone(
        ctx,
        active,
        render.displayFocused,
        if duoQuiet
            then (if floating then OVER_WINDOW_QUIET else QUIET_SYMBOL)
            else (if floating then OVER_WINDOW_IDLE else WORKSPACE_IDLE),
        HINT_TONE
    )
    local cross = inner(m)
    local w = if vertical then cross else math.max(18, math.round(cross * 0.72))
    local h = if vertical then math.round(m.icon * (if duoQuiet then QUIET_LABEL_H else LABEL_H)) else cross
    local size = math.round(m.icon * (if duoQuiet then QUIET_LABEL_SIZE else LABEL_SIZE))
    local weight = if active then "semibold" else "medium"
    local hints = if ctx then vars.read(ctx, "mullion.scratchpadHints") else nil
    local info = WORKSPACES[scratchpad.name]
    local hint = labelHint(hints and hints[tostring(scratchpad.id)])
        or labelHint(if type(info) == "table" then info.hint else nil)
    if hint then
        return ui.stack(
            hintSwap(
                ctx,
                { w = w, h = h },
                hintsActive(ctx, style),
                { name = "tray.fill", size = size, weight = weight, color = color },
                { text = hint, weight = if active then "bold" else "semibold", style = "rounded", color = hintColor }
            )
        )
    end
    return ui.stack {
        w = w,
        h = h,
        labelNode(ctx, "symbol", { name = "tray.fill", size = size, weight = weight, color = color }),
    }
end

return table.freeze(marks)
