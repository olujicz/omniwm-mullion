-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Tests for the workspace capsule's hooks (styles/mullion/lib/mullion/
-- workspace-*.luau) with a stub ui, as tests/text-floor.test.luau loads
-- them: display focus (workspace-render), the sliding selection lens
-- (workspace-capsule), Duo's compression (workspace-duo), the overflow
-- viewport (workspace-overflow), and the render state the hooks without a
-- ctx rely on. Run: luau tests/workspace-hooks.test.luau

local test = require("./check")
local glass = require("../styles/mullion/lib/mullion/glass")
local render = require("../styles/mullion/lib/mullion/workspace-render")
local capsule = require("../styles/mullion/lib/mullion/workspace-capsule")
local overflow = require("../styles/mullion/lib/mullion/workspace-overflow")
local duo = require("../styles/mullion/lib/mullion/workspace-duo")
local badges = require("../styles/mullion/lib/mullion/workspace-badges")
local hooks = require("../styles/mullion/lib/mullion/workspace-hooks")
local marks = require("../styles/mullion/lib/mullion/workspace-marks")

-- ui.<kind>(props) returns props marked with their kind. The CLI gives each
-- module an environment of its own, so each one gets the stub.
local ui = setmetatable({}, {
    __index = function(_, kind: string)
        return function(props)
            props._kind = kind
            return props
        end
    end,
})
for _, fn in
    {
        glass.panel,
        capsule.slidingSelection,
        overflow.wrap,
        duo.group,
        badges.countBadge,
        hooks.windowIcon,
        marks.workspaceMarker,
    }
do
    (getfenv(fn) :: any).ui = ui
end

local check = test.check

-- A workspace on this bar; `windows` its windows.
local function workspace(id: string, focused: boolean?, windows: { any }?)
    return { id = id, name = id, focused = focused == true, windows = windows or {} }
end

local function window(id: string, badge: string?)
    return { id = id, name = "App " .. id, bundle = "app." .. id, badge = badge or "", count = 1, hidden = 0 }
end

-- A context for a 48 pt vertical bar (or horizontal) showing `workspaces`,
-- with keyboard focus on `keyboard` (an id; nil for another display).
local function context(workspaces: { any }, keyboard: string?, room: number?, vertical: boolean?)
    local style = { height = 48, vertical = vertical ~= false, transparent = true, position = "left" }
    local data = {
        bar = { workspaces = workspaces, workspacesRoom = room, badges = "count", style = style },
        workspaces = { { id = keyboard, focused = true } },
        appearance = "dark",
    }
    return {
        data = data,
        state = {},
        select = function(...)
            local found: any = data
            for _, part in { ... } do
                if type(found) ~= "table" then
                    return nil
                end
                found = found[part]
            end
            return found
        end,
    }
end

-- OmniWM's metrics for a 48 pt bar (look.size: icon 16.5 and slot 19.5 per
-- 32 pt; the item is the bar less 4 pt).
local M = { icon = 24.75, slot = 29.25, item = 44, vertical = true }

-- The first node with `key` in a tree, depth first.
local function find(node: any, key: string): any
    if type(node) ~= "table" then
        return nil
    end
    if node.key == key then
        return node
    end
    for _, child in ipairs(node) do
        local found = find(child, key)
        if found then
            return found
        end
    end
    return nil
end

-- ---- displayHasFocus, barDisplayFocused ----
do
    local a, b = workspace("1", true), workspace("2")
    local ctx = context({ a, b }, "1")
    check("inactive workspace: focus", render.displayHasFocus(ctx, b), true)
    check("active, keyboard here", render.displayHasFocus(ctx, a), true)
    check("bar focused", render.barDisplayFocused(ctx), true)
    local away = context({ a, b }, "9")
    check("active, keyboard elsewhere", render.displayHasFocus(away, a), false)
    check("bar away", render.barDisplayFocused(away), false)
    check("no active workspace: focused", render.barDisplayFocused(context({ b }, "9")), true)
end

-- ---- slidingSelection ----
do
    local cells = {
        { workspace = workspace("1"), length = 30 },
        { workspace = workspace("2", true), length = 50 },
        { workspace = workspace("3"), length = 20 },
    }
    local ctx = context({}, "2")
    local lens = capsule.slidingSelection(ctx, cells, {}, M, 7)
    check("lens kind", lens and lens._kind, "box")
    check("lens offset", lens and lens.dy, 37)
    check("lens length", lens and lens.h, 50)
    check("lens cross", lens and lens.w, glass.inner(M))
    check("lens decorative", lens and lens.decorative, true)
    check("lens focused fill", lens and lens.fill, glass.sidebarSelectionFill(ctx, false))
    local horizontal = capsule.slidingSelection(ctx, cells, {}, M, 7, true)
    check("horizontal lens offset", horizontal and horizontal.dx, 37)
    check("horizontal lens length", horizontal and horizontal.w, 50)
    -- On a display without keyboard focus the lens is the softer one.
    local away = capsule.slidingSelection(context({}, "9"), cells, {}, M, 7)
    check("away lens fill", away and away.fill, glass.sidebarSelectionFill(ctx, true))
    -- Exact rendered fill, rim, and active symbol colors in Dark and Light Mode
    -- (focused vs. away), including scratchpads and scratchpad counts.
    local lightFocused = context({}, "2")
    lightFocused.data.appearance = "light"
    local lightAway = context({}, "9")
    lightAway.data.appearance = "light"
    local darkLens = capsule.slidingSelection(ctx, cells, {}, M, 7)
    local darkAwayLens = capsule.slidingSelection(context({}, "9"), cells, {}, M, 7)
    local lightLens = capsule.slidingSelection(lightFocused, cells, {}, M, 7)
    local lightAwayLens = capsule.slidingSelection(lightAway, cells, {}, M, 7)
    check("dark focused lens fill", darkLens and darkLens.fill, "foreground/0.12")
    check("dark focused lens rim", darkLens and darkLens.border, "foreground/0.16")
    check("dark active symbol", glass.sidebarActiveSymbol(ctx), "accent")
    check("dark away lens fill", darkAwayLens and darkAwayLens.fill, "foreground/0.06")
    check("dark away lens rim", darkAwayLens and darkAwayLens.border, "foreground/0.07")
    check("light focused lens fill", lightLens and lightLens.fill, "foreground/0.09")
    check("light focused lens rim", lightLens and lightLens.border, "foreground/0.14")
    check("light active symbol", glass.sidebarActiveSymbol(lightFocused), "accent")
    check("light away lens fill", lightAwayLens and lightAwayLens.fill, "foreground/0.07")
    check("light away lens rim", lightAwayLens and lightAwayLens.border, "foreground/0.08")
    -- Scratchpads and scratchpad count share the same lens and active symbol tokens.
    local activeWs = workspace("1", true)
    for _, mode in
        {
            {
                name = "dark",
                appearance = "dark",
                fill = "foreground/0.12",
                rim = "foreground/0.16",
                awayFill = "foreground/0.06",
                awayRim = "foreground/0.07",
            },
            {
                name = "light",
                appearance = "light",
                fill = "foreground/0.09",
                rim = "foreground/0.14",
                awayFill = "foreground/0.07",
                awayRim = "foreground/0.08",
            },
        }
    do
        local spFocused = context({ activeWs }, "1")
        spFocused.data.appearance = mode.appearance
        hooks.scratchpadMetrics(spFocused, {}, M)
        local pillNode: { [any]: any } = {}
        hooks.scratchpadPill(pillNode, { revealed = true, focused = true }, { vertical = true }, M)
        check(mode.name .. " scratchpad focused fill", pillNode.fill, mode.fill)
        check(mode.name .. " scratchpad focused rim", pillNode.border, mode.rim)
        local countNode = hooks.scratchpadCount("2", { revealed = true, focused = true }, { vertical = true }, M)
        check(mode.name .. " scratchpad count color", countNode[2][2].color, "accent")
        hooks.scratchpadGroup(spFocused, {}, { vertical = true }, M)

        local spAway = context({ activeWs }, "9")
        spAway.data.appearance = mode.appearance
        hooks.scratchpadMetrics(spAway, {}, M)
        local awayNode: { [any]: any } = {}
        hooks.scratchpadPill(awayNode, { revealed = true, focused = true }, { vertical = true }, M)
        check(mode.name .. " scratchpad away fill", awayNode.fill, mode.awayFill)
        check(mode.name .. " scratchpad away rim", awayNode.border, mode.awayRim)
        local awayCount = hooks.scratchpadCount("2", { revealed = true, focused = true }, { vertical = true }, M)
        check(mode.name .. " scratchpad away count color", awayCount[2][2].color, "foreground")
        hooks.scratchpadGroup(spAway, {}, { vertical = true }, M)
    end
    -- An unmeasured group: no slide, the active pill paints itself.
    local pills = { {}, {}, {} }
    local unmeasured = { cells[1], { workspace = cells[2].workspace }, cells[3] }
    check("unmeasured: no lens", capsule.slidingSelection(ctx, unmeasured, pills, M, 7), nil)
    check("unmeasured: pill painted", pills[2].fill, glass.sidebarSelectionFill(ctx, false))
    check("unmeasured: others bare", pills[1].fill, nil)
end

-- ---- duoWorkspaceGroup ----
do
    local active = workspace("1", true, { window("a") })
    local quiet = workspace("2", false, { window("b", "3"), window("c") })
    local empty = workspace("3")
    local ctx = context({ active, quiet, empty }, "1")
    local function pill(id: string)
        return {
            key = "ws-" .. id,
            onClick = "switch " .. id,
            target = "workspace " .. id,
            { h = 4 },
            { _kind = "stack", h = 16, help = "Workspace " .. id },
        }
    end
    local pills = { pill("1"), pill("2"), pill("3") }
    local cells = {
        { workspace = active, occupied = true, length = 80 },
        { workspace = quiet, occupied = true, length = 80 },
        { workspace = empty, occupied = false, length = 30 },
    }
    local group = duo.group(ctx, pills, cells, M)
    check("duo: on the panel", group._kind, "column")
    local lens = find(group, "selection")
    check("duo: lens", lens ~= nil, true)
    -- The active workspace keeps its pill, top padded by 2 pt and bottom by 3 pt.
    check("duo: active pill kept", find(group, "ws-1"), pills[1])
    check("duo: active padded", pills[1][2].h, 19)
    check("duo: lens over the padded active", lens and lens.h, 85)
    -- An inactive occupied workspace: a tile keeping the pill's click, with
    -- its apps in the help and its unread badge as a dot.
    local tile = find(group, "ws-2")
    check("duo: tile", tile and tile._kind, "stack")
    check("duo: tile click", tile and tile.onClick, "switch 2")
    check("duo: tile help", tile and tile.help, "Workspace 2 · App b, App c")
    check("duo: mark help moved", pills[2][2].help, nil)
    local dot = tile and tile[#tile]
    check("duo: unread dot", dot and dot.align, "topTrailing")
    -- An empty one recedes.
    local emptyTile = find(group, "ws-3")
    check("duo: empty tile", emptyTile and emptyTile.opacity, 0.62)
    check("duo: empty tile height", emptyTile and emptyTile.h, math.max(22, math.round(glass.inner(M) * 0.72)))
    -- A pill without a cell keeps the strip as it came.
    local strip = { pill("1"), pill("2") }
    local kept = duo.group(ctx, strip, { cells[1] }, M)
    check("duo: mismatch keeps pills", find(kept, "ws-2"), strip[2])
end

-- ---- OmniWM's "Hide icons on inactive workspaces" ----
-- The tile keeps its click, app names and unread dot; only the icons go.
do
    local quiet = workspace("2", false, { window("b", "3"), window("c") })
    local ctx = context({ quiet }, "9")
    local pill = {
        key = "ws-2",
        onClick = "switch 2",
        target = "workspace 2",
        { h = 4 },
        { _kind = "stack", h = 16, help = "Workspace 2" },
    }
    local m: { [string]: any } = table.clone(M)
    m.hideInactiveIcons = true
    local group = duo.group(ctx, { pill }, { { workspace = quiet, occupied = true, length = 30 } }, m)
    local tile = find(group, "ws-2")
    check("hidden icons: no icon", find(group, "preview-b"), nil)
    check("hidden icons: compact tile", tile and tile.h, math.max(22, math.round(glass.inner(M) * 0.72)))
    check("hidden icons: not faded", tile and tile.opacity, 1)
    check("hidden icons: click", tile and tile.onClick, "switch 2")
    check("hidden icons: help", tile and tile.help, "Workspace 2 · App b, App c")
    local dot = tile and tile[#tile]
    check("hidden icons: unread dot", dot and dot.align, "topTrailing")
end

-- ---- duo's "more" cell ----
-- An inactive workspace with five apps or more shows three icons and an
-- ellipsis for the rest; with exactly four, four icons.
do
    local function cluster(count: number)
        local windows = {}
        for index = 1, count do
            windows[index] = window("w" .. index)
        end
        local active = workspace("1", true, { window("a") })
        local quiet = workspace("2", false, windows)
        local ctx = context({ active, quiet }, "1")
        local function pill(id: string)
            return {
                key = "ws-" .. id,
                onClick = "switch " .. id,
                { h = 4 },
                { _kind = "stack", h = 16, help = "Workspace " .. id },
            }
        end
        local cells = {
            { workspace = active, occupied = true, length = 80 },
            { workspace = quiet, occupied = true, length = 80 },
        }
        return duo.group(ctx, { pill("1"), pill("2") }, cells, M)
    end
    local five = cluster(5)
    local more = find(five, "mini-more")
    check("duo: five apps, a more cell", more ~= nil, true)
    check("duo: it holds an ellipsis", more and more[1].name, "ellipsis")
    check("duo: no fourth icon", find(five, "preview-w4"), nil)
    check("duo: third icon kept", find(five, "preview-w3") ~= nil, true)
    local four = cluster(4)
    check("duo: four apps, no more cell", find(four, "mini-more"), nil)
    check("duo: four apps, four icons", find(four, "preview-w4") ~= nil, true)
end

-- ---- overflow viewport ----
do
    -- Eight 40 pt groups, 7 pt apart: 341 pt of groups, in 200 pt of room.
    local workspaces, cells, nodes = {}, {}, {}
    for index = 1, 8 do
        local id = tostring(index)
        local windows = if index == 8 then { window("x", "1") } else {}
        workspaces[index] = workspace(id, index == 1, windows)
        cells[index] = { workspace = workspaces[index], occupied = true, length = 40 }
        nodes[index] = { key = "ws-" .. id }
    end
    local ctx = context(workspaces, "1", 200)
    local wrapped = overflow.wrap(ctx, cells, nodes, M, false)
    local lead, trail = find(wrapped, "ws-overflow-lead"), find(wrapped, "ws-overflow-trail")
    check("overflow: no lead cue at the top", lead, nil)
    check("overflow: trail cue", trail ~= nil, true)
    check("overflow: first shown", find(wrapped, "ws-1") ~= nil, true)
    check("overflow: last hidden", find(wrapped, "ws-8"), nil)
    local button = find(wrapped, "ws-overflow-trail-btn")
    local help = button and button.help or ""
    check("overflow: help counts", string.match(help, "^%d+ workspaces below") ~= nil, true)
    check("overflow: help names unread", string.find(help, "Unread in 8", 1, true) ~= nil, true)
    local glyph = find(wrapped, "ws-overflow-trail-glyph")
    check("overflow: unread tint", glyph and glyph.color, "badge")
    -- A step moves the window down, and back.
    button.onClick(ctx)
    check("overflow: stepped", ctx.state.workspaceViewFirst, 2)
    local stepped = overflow.wrap(ctx, cells, nodes, M, false)
    check("overflow: lead cue after a step", find(stepped, "ws-overflow-lead") ~= nil, true)
    check("overflow: first hidden after a step", find(stepped, "ws-1"), nil)
    local leadButton = find(stepped, "ws-overflow-lead-btn")
    check("overflow: lead help", leadButton and leadButton.help, "1 workspace above")
    -- With room for all, no cues, and the viewport's state goes.
    local roomy = context(workspaces, "1", 1000)
    roomy.state.workspaceViewFirst = 3
    local whole = overflow.wrap(roomy, cells, nodes, M, false)
    check("roomy: no cue", find(whole, "ws-overflow-trail"), nil)
    check("roomy: all shown", find(whole, "ws-8") ~= nil, true)
    check("roomy: state cleared", roomy.state.workspaceViewFirst, nil)
    local function scrollHook(node)
        if type(node) ~= "table" then
            return nil
        end
        if node.onScroll then
            return node.onScroll
        end
        for _, child in ipairs(node) do
            local found = scrollHook(child)
            if found then
                return found
            end
        end
        return nil
    end
    -- No scroll hook of Mullion's own, with or without the selection lens:
    -- OmniWM switches workspace on the wheel only where a widget has none.
    check("roomy: lens built", find(whole, "selection") ~= nil, true)
    check("roomy: lens, no scroll hook", scrollHook(whole), nil)
    check("roomy: capsule has no scrollWorkspaces", (capsule :: any).scrollWorkspaces, nil)
    local unmeasured = {}
    for index, cell in cells do
        unmeasured[index] = { workspace = cell.workspace, occupied = cell.occupied }
    end
    local lensless = overflow.wrap(roomy, unmeasured, nodes, M, false)
    check("roomy: no lens without lengths", find(lensless, "selection"), nil)
    check("roomy: lensless, all shown", find(lensless, "ws-8") ~= nil, true)
    check("roomy: lensless, no scroll hook", scrollHook(lensless), nil)
    -- The overflow viewport still browses: a scroll moves the window.
    ctx.state.workspaceViewFirst = nil
    local viewport = overflow.wrap(ctx, cells, nodes, M, false)
    local onScroll = scrollHook(viewport)
    check("overflow: viewport scrolls", onScroll ~= nil, true)
    onScroll(ctx, { dy = -1 })
    check("overflow: scroll moves the window", ctx.state.workspaceViewFirst, 2)
    local scrolled = overflow.wrap(ctx, cells, nodes, M, false)
    check("overflow: scrolled range", find(scrolled, "ws-1"), nil)
end

-- ---- render state: the hooks OmniWM calls without a ctx ----
do
    local active = workspace("1", true, { window("a") })
    local ctx = context({ active }, "9", nil, false)
    ctx.data.bar.workspaces[1].windows = {
        { id = "t1", column = 1, activeTab = true },
        { id = "t2", column = 1, activeTab = false },
        { id = "s1", column = 2 },
    }
    hooks.workspaceMetrics(ctx, {}, M)
    check("metrics: render ctx", render.ctx, ctx)
    check("metrics: display away", render.displayFocused, false)
    check("metrics: background tab", render.backgroundTab.t2, true)
    check("metrics: active tab", render.backgroundTab.t1, nil)
    check("metrics: untabbed", render.backgroundTab.s1, nil)
    -- A horizontal bar's count badge lifts 2 pt, from the render's ctx.
    local badge = hooks.countBadge("3", M)
    check("count badge: horizontal lift", badge.dy, -2)
    local icon: { [any]: any }, glyph: { [any]: any } = {}, {}
    hooks.windowIcon(icon, glyph, { id = "t2", focused = true }, { vertical = false }, M)
    check("window icon: background tab recedes", icon.opacity, 0.72)
    check("window icon: away dot", icon[1] and icon[1].fill, "foreground/0.40")
    hooks.workspaceGroup(ctx, {}, {}, {}, { item = 44, icon = 24.75, slot = 29.25, vertical = false })
    check("group: ctx dropped", render.ctx, nil)
    check("group: focus kept", render.displayFocused, false)
    -- Scratchpads begin their own render: focus worked out afresh.
    local spm = hooks.scratchpadMetrics(context({ active }, "1"), {}, { icon = M.icon })
    check("scratchpads: focused", render.displayFocused, true)
    -- OmniWM fills m.slot after the hook: the slot is the workspaces' one.
    check("scratchpads: workspace slot", spm.slot, M.slot)
    hooks.scratchpadGroup(ctx, {}, { vertical = true }, M)
    check("scratchpads: ctx dropped", render.ctx, nil)
end

-- ---- autoHide over-window contrast tier ----
do
    local active = workspace("1", true, { window("a") })
    local quiet = workspace("2", false, { window("b") })
    local empty = workspace("3")
    local function pill(id: string)
        return {
            key = "ws-" .. id,
            onClick = "switch " .. id,
            target = "workspace " .. id,
            { h = 4 },
            { _kind = "stack", h = 16, help = "Workspace " .. id },
        }
    end
    local cells = {
        { workspace = active, occupied = true, length = 80 },
        { workspace = quiet, occupied = true, length = 60 },
        { workspace = empty, occupied = false, length = 30 },
    }

    local darkAuto = context({ active, quiet, empty }, "1")
    darkAuto.data.bar.style.autoHide = true
    check("autoHide dark: overWindow", glass.overWindow(darkAuto), true)
    check("autoHide dark: separator", glass.separatorFor(darkAuto), "foreground/0.26")
    check("autoHide dark: empty opacity", glass.emptyWorkspaceOpacity(darkAuto), 0.70)
    local darkGroup = duo.group(darkAuto, { pill("1"), pill("2"), pill("3") }, cells, M)
    check("autoHide dark: ultraThick material", darkGroup.material, "ultraThick")
    check("autoHide dark: backdrop blur", darkGroup.blurRadius, 24)
    check("autoHide dark: denser column tint", darkGroup.fill, "#16161AF5")
    check("autoHide dark: capsule rim", darkGroup.border, "#FFFFFF2B")
    check("autoHide dark: elevation shadow", darkGroup.shadow, "shadow/0.65")
    check("autoHide dark: shadow radius", darkGroup.shadowRadius, 12)
    local darkLens = find(darkGroup, "selection")
    check("autoHide dark: stronger lens fill", darkLens and darkLens.fill, "foreground/0.19")
    check("autoHide dark: stronger lens rim", darkLens and darkLens.border, "foreground/0.26")
    local darkEmpty = find(darkGroup, "ws-3")
    check("autoHide dark: empty tile firmer", darkEmpty and darkEmpty.opacity, 0.70)

    local lightAuto = context({ active, quiet, empty }, "1")
    lightAuto.data.appearance = "light"
    lightAuto.data.bar.style.autoHide = true
    local lightGroup = duo.group(lightAuto, { pill("1"), pill("2"), pill("3") }, cells, M)
    check("autoHide light: ultraThick material", lightGroup.material, "ultraThick")
    check("autoHide light: denser column tint", lightGroup.fill, "#F5F5F7F5")
    check("autoHide light: capsule rim", lightGroup.border, "#00000026")
    check("autoHide light: elevation shadow", lightGroup.shadow, "shadow/0.25")
    check("autoHide light: shadow radius", lightGroup.shadowRadius, 10)
    local lightLens = find(lightGroup, "selection")
    check("autoHide light: stronger lens fill", lightLens and lightLens.fill, "foreground/0.15")
    check("autoHide light: stronger lens rim", lightLens and lightLens.border, "foreground/0.22")

    local awayAuto = context({ active, quiet, empty }, "9")
    awayAuto.data.bar.style.autoHide = true
    local awayLens = capsule.slidingSelection(awayAuto, cells, {}, M, 7)
    check("autoHide away: softer lens fill", awayLens and awayLens.fill, "foreground/0.10")
    check("autoHide away: softer lens rim", awayLens and awayLens.border, "foreground/0.12")

    -- Opaque bar keeps its own capsule fill and skips over-window shadow/tint.
    local opaqueAuto = context({ active, quiet, empty }, "1")
    opaqueAuto.data.bar.style.autoHide = true
    opaqueAuto.data.bar.style.transparent = false
    check("autoHide opaque: not overWindow", glass.overWindow(opaqueAuto), false)
    local opaqueGroup = duo.group(opaqueAuto, { pill("1"), pill("2"), pill("3") }, cells, M)
    check("autoHide opaque: no shadow", opaqueGroup.shadow, nil)
end

-- ---- glass tint over a bright wallpaper (visual review 2026-12-18) ----
do
    -- Over a bright wallpaper the glass adds almost nothing, so a capsule's
    -- colour is its tint composited over the wallpaper. White glyphs must keep
    -- 4.5:1 over a white wallpaper (#F4F4F2).
    local function channel(v: number): number
        local c = v / 255
        return if c <= 0.03928 then c / 12.92 else ((c + 0.055) / 1.055) ^ 2.4
    end
    local function over(fill: string, wall: number): number
        local r, a = tonumber(fill:sub(2, 3), 16) :: number, (tonumber(fill:sub(8, 9), 16) :: number) / 255
        return r * a + wall * (1 - a)
    end
    local function whiteContrast(grey: number): number
        return 1.05 / (channel(grey) + 0.05)
    end
    local dark = context({ workspace("1") }, "1")
    local capsuleFill = glass.props({}, dark).fill
    local column = duo.group(dark, {}, {}, M).fill
    for name, fill in { capsule = capsuleFill, column = column } do
        check("bright wallpaper: " .. name .. " keeps 4.5:1", whiteContrast(over(fill, 244)) >= 4.5, true)
    end
    local alpha = function(fill: string): number
        return tonumber(fill:sub(8, 9), 16) :: number
    end
    check("column at least as dense as capsule", alpha(column) >= alpha(capsuleFill), true)
end

-- ---- top capsule spacing and marks (visual review 2026-12-18) ----
do
    -- A hidden separator next to the lens still takes the group step, so
    -- the step stays small: 2 pt, the hairline, 2 pt.
    check("group step", capsule.GROUP_STEP, 5)
    -- A one-app inactive tile ends 3 pt under its icon, not 5.
    local active = workspace("1", true, { window("a") })
    local single = workspace("2", false, { window("b") })
    local ctx = context({ active, single }, "1")
    local function pill(id: string)
        return {
            key = "ws-" .. id,
            onClick = "switch " .. id,
            target = "workspace " .. id,
            { h = 4 },
            { _kind = "stack", h = 16, help = "Workspace " .. id },
        }
    end
    local group = duo.group(ctx, { pill("1"), pill("2") }, {
        { workspace = active, occupied = true, length = 80 },
        { workspace = single, occupied = true, length = 80 },
    }, M)
    local tile = find(group, "ws-2")
    check("single-app tile height", tile and tile.h, 5 + 16 + 2 + 20 + 3)

    -- A lone workspace gets no lens, and its pill paints no fill either.
    local lonePill: { [any]: any } = {}
    local lone = { { workspace = workspace("1", true), length = 60 } }
    check("lone workspace: no lens", capsule.slidingSelection(context({}, "9"), lone, { lonePill }, M, 5), nil)
    check("lone workspace: no fill", lonePill.fill, nil)

    -- The focus dot sits mid-gutter between the lens rim and the visible
    -- squircle (80% of the icon canvas), after OmniWM's 1.1x focus scale.
    render.begin(ctx)
    local icon: { [any]: any } = {}
    hooks.windowIcon(icon, {}, { id = "a", focused = true }, { vertical = true, position = "left" }, M)
    local dot = icon[1]
    local cross = glass.inner(M)
    local center = cross / 2 - (cross / 2 - ((dot and dot.dx or 0) + 1.5)) * 1.1
    check("focus dot mid-gutter", math.abs(center - (cross - M.icon * 0.8) / 4) < 0.01, true)
    render.finish()

    -- Inactive occupied headers: 60% of the icon (15 pt on a 48 pt bar).
    local function colors(node: any, out: { string })
        if type(node) == "table" then
            if type(node.color) == "string" then
                out[#out + 1] = node.color
            end
            for _, child in ipairs(node) do
                colors(child, out)
            end
        end
        return out
    end
    local style = { vertical = true, position = "left" }
    local quietMark = marks.workspaceMarker(ctx, single, style, M, true)
    check("quiet header size", quietMark and quietMark[1] and quietMark[1].size, 15)
    -- The active header's accent is lightened in Dark Mode (foreground under
    -- the accent at 72%) and drawn once in Light Mode.
    local darkMark = table.concat(colors(marks.workspaceMarker(ctx, active, style, M, true), {}), ",")
    check("dark active header layers", string.find(darkMark, "foreground,accent/0.72", 1, true) ~= nil, true)
    local light = context({ active, single }, "1")
    light.data.appearance = "light"
    local lightMark = table.concat(colors(marks.workspaceMarker(light, active, style, M, true), {}), ",")
    check("light active header", string.find(lightMark, "accent/", 1, true), nil)
    check("light active header accent", string.find(lightMark, "accent", 1, true) ~= nil, true)
end

test.done("workspace-hooks")
