--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Small helpers Mullion's own widgets share. The files taken from OmniWM's
-- Default style (lib/audio.luau, lib/calendar.luau) keep their own copies,
-- so they stay easy to compare with upstream, except that both count scroll
-- steps with util.scrollSteps.

-- The tiles below come from pills and glass, not lib/look.luau: look
-- requires workspace-hooks, which requires this module.
local glass = require("./glass")
local pills = require("./pills")
local render = require("./workspace-render")
local service = require("./service")

local util = {}

-- A widget setting's value, or `default` when it is unset, of another type,
-- or not a number (NaN). It reads the one option, so a change to another
-- option doesn't redraw the widget.
function util.setting(ctx: any, key: string, default: any): any
    local value = ctx.select("settings", key)
    if type(value) ~= type(default) or value ~= value then
        return default
    end
    return value
end

-- Whole scroll steps from a scroll event: a mouse wheel notch is one step,
-- a trackpad `points` points. macOS sends a wheel notch as a line delta it
-- has accelerated (0.1 for a slow notch, 2 or more for a fast spin), so each
-- notch counts as one step, whatever its size. Trackpad fractions carry over
-- in ctx.state[key] until they make a step, and a change of direction drops
-- them. Positive is up.
function util.scrollSteps(ctx, key: string, event, points: number): number
    if not event.precise then
        ctx.state[key] = 0
        return if event.dy > 0 then 1 elseif event.dy < 0 then -1 else 0
    end
    local delta = event.dy / points
    local total = ctx.state[key] or 0
    if total * delta < 0 then
        total = 0
    end
    total += delta
    local steps = if total >= 0 then math.floor(total) else math.ceil(total)
    ctx.state[key] = total - steps
    return steps
end

-- Labels for keyboard layouts that OmniWM's clash on, as macOS writes them.
local LAYOUT_LABELS: { [string]: string } = table.freeze({
    ["com.apple.keylayout.Serbian"] = "СР",
    ["com.apple.keylayout.Serbian-Latin"] = "SR",
}) :: any

-- "GEA" for "German (Austria)", labelled "GER": two letters of the label and
-- the first of the name's last word. nil when the name has one word.
local function layoutInitials(name: string, short: string): string?
    local words = {}
    for word in string.gmatch(name, "%w+") do
        words[#words + 1] = word
    end
    if #words < 2 or not string.match(short, "^%w%w") then
        return nil
    end
    return string.sub(short, 1, 2) .. string.upper(string.sub(words[#words], 1, 1))
end

-- The short label of each keyboard layout, by its id. OmniWM falls back to a
-- name's first three letters when two layouts share a language, so Serbian
-- and Serbian (Latin) both read "SER"; here such labels are told apart.
function util.layoutLabels(sources: { any }): { [string]: string }
    local count: { [string]: number } = {}
    for _, source in sources do
        if source.short then
            count[source.short] = (count[source.short] or 0) + 1
        end
    end
    local labels: { [string]: string } = {}
    local taken: { [string]: boolean } = {}
    for _, source in sources do
        local short = source.short
        if short then
            local label = short
            if count[short] > 1 then
                label = LAYOUT_LABELS[source.id] or layoutInitials(source.name or "", short) or short
                -- Still the same as another: number it.
                local number = 2
                while taken[label] or (label ~= short and count[label]) do
                    label = (string.match(short, "^" .. utf8.charpattern) or "") .. number
                    number += 1
                end
            end
            taken[label] = true
            labels[source.id] = label
        end
    end
    return labels
end

-- The longest a tooltip may be, in characters (HIG > Offering help).
local HELP_MAX = 75

-- `before .. name .. after`, the name cut short (with an ellipsis) when the
-- whole would pass HELP_MAX. A name that is not valid UTF-8 is cut by bytes.
function util.fitHelp(before: string, name: string, after: string): string
    local room = math.max(1, HELP_MAX - (utf8.len(before) or #before) - (utf8.len(after) or #after))
    local length = utf8.len(name)
    if (length or #name) > room then
        local cut = if length then utf8.offset(name, room) :: number else room
        name = string.sub(name, 1, cut - 1) .. "…"
    end
    return before .. name .. after
end

-- The default sound output, if any.
function util.defaultOutput(ctx)
    for _, device in ctx.data.outputs or {} do
        if device.default then
            return device
        end
    end
    return nil
end

-- When each trigger last ran, by name (see util.once).
local ran: { [string]: number } = {}

-- True the first time `name` is asked for within `seconds`. A widget's
-- trigger hook runs once per display, so a command that acts on the Mac
-- (open a call, mute the microphone) uses this to act only once. The
-- displays' calls come a moment apart, so a fraction of a second covers
-- them and a quick second press (unmute right after mute) still acts.
-- os.clock(), not os.time(): whole seconds would merge presses up to 2 s
-- apart.
function util.once(name: string, seconds: number): boolean
    local now = os.clock()
    local last = ran[name]
    if last and now - last < seconds then
        return false
    end
    ran[name] = now
    return true
end

-- Runs `act` once for a trigger that opens a panel, on the display with
-- keyboard focus: the panel opens at the bar that asks for it, and OmniWM
-- asks the bars in no useful order. The other bars wait a moment and act
-- only when none has focus (it is on a display without a bar). Their window
-- is longer than the focused bar's, so a quick second press stays with it.
function util.onFocusedBar(ctx: any, name: string, act: () -> ())
    if render.barDisplayFocused(ctx) then
        if util.once(name, 0.25) then
            act()
        end
        return
    end
    service.after(0.05, function()
        if util.once(name, 0.35) then
            act()
        end
    end)
end

-- Opens, closes or switches the panels of a widget that has several.
-- `command` is its "shell toggle", which closes whichever panel is open, so
-- with another one open it must not run: OmniWM does not tell a widget
-- whether its panel is open, but draws it only then. `name` is for
-- onFocusedBar. Make one per widget; every display's bar shares it.
-- drew(panel): the popout calls it on every draw, with the panel it draws.
-- toggle(ctx, panel, value): a shortcut's trigger; sets ctx.state.panel to
-- `value`, which makes the popout draw `panel`.
function util.panelToggle(name: string, command: string)
    local last: string?, draws = nil, 0
    -- The press under way, taken down at the first bar's call, as the open
    -- panel may redraw before the focused bar's.
    local press: { panel: string, at: number, switch: boolean, draws: number }? = nil

    local function drew(panel: string)
        last = panel
        draws += 1
    end

    local function toggle(ctx: any, panel: string, value: string?)
        local now = os.clock()
        local this = press
        if not this or this.panel ~= panel or now - this.at >= 0.25 then
            this = { panel = panel, at = now, switch = last ~= panel, draws = draws }
            press = this
        end
        ctx.state.panel = value
        local current = this :: any
        util.onFocusedBar(ctx, name, function()
            if not current.switch then
                omniwm.run(command)
                return
            end
            -- A draw since the press: the open panel has switched already.
            service.after(0.1, function()
                if draws == current.draws then
                    omniwm.run(command)
                end
            end)
        end)
    end

    return drew, toggle
end

-- A tile in a bar pill (look.tile) that glides in and out (look.presence).
function util.slot(size: number, child: Element, props: any?, ctx: any)
    return pills.tile(size, child, glass.presence(props or {}), ctx)
end

-- A symbol with a caption in a bar pill (look.captionedTile), gliding in and
-- out like util.slot.
function util.captioned(
    ctx: any,
    size: number,
    glyph: number,
    symbol: string,
    text: string?,
    color: string?,
    props: any
)
    return pills.captionedTile(ctx, size, glyph, symbol, text, color, glass.presence(props))
end

-- A status tile (alerts, the meeting, flashes): on a vertical bar `child`
-- (the symbol, or a ring) in a tile as tall as it is wide; on a horizontal
-- bar the symbol beside `text` (util.captioned).
function util.statusTile(
    ctx: any,
    size: number,
    glyph: number,
    symbol: string,
    text: string?,
    color: string?,
    props: any,
    child: any
)
    if glass.isVertical(ctx) then
        props.h = size
        return util.slot(size, child, props, ctx)
    end
    return util.captioned(ctx, size, glyph, symbol, text, color, props)
end

-- An inset hairline between a pill's sections: put after the first `count`
-- items when both sections have any. Horizontal on a vertical bar, vertical
-- on a horizontal bar.
function util.insertDivider(ctx, items, count: number, size: number, key: string)
    if count > 0 and #items > count then
        local vertical = glass.isVertical(ctx)
        local divider = ui.stack {
            key = key,
            w = if vertical then size else 5,
            h = if vertical then 5 else size,
            decorative = true,
            animate = glass.GENTLE,
            glass.insetRule(ctx, size, not vertical),
        }
        table.insert(items, count + 1, divider)
    end
end

-- A lone single-symbol tile in a pill renders as a true circular macOS 27
-- glass orb (size x size inner) instead of a squashed oval.
local function loneOrb(items, size: number)
    if #items == 1 and type(items[1]) == "table" and items[1].h == glass.tileHeight(size) then
        items[1].h = size
        items[1].radius = size / 2
    end
end

-- A bar pill's capsule (look.pill) for `items`, a lone single-symbol tile
-- drawn as an orb (loneOrb); nothing when there are no items.
function util.pill(items, size: number, ctx: any)
    if #items == 0 then
        return ui.box { w = 0, h = 0 }
    end
    loneOrb(items, size)
    return glass.look.pill(items, ctx)
end

return table.freeze(util)
