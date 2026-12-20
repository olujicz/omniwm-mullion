-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- The vertical bar's workspace capsule after iPhone Duo's adaptive
-- compression (workspace-hooks.luau): the active workspace expands with full
-- macOS 27 Dock icons; inactive occupied workspaces compress to compact
-- mini-icons (single 16 pt icon or 2x2 folder cluster) inside the same glass
-- capsule, which workspace-overflow.luau then lays out.

local glass = require("./glass")
local capsule = require("./workspace-capsule")
local overflow = require("./workspace-overflow")

local duo = {}

local inner = glass.inner

-- A workspace tile keeping OmniWM's click, menu and drag-and-drop target
-- from the original workspace pill; `tile` gives its size and look.
local PILL_KEYS = { "key", "onClick", "target", "menu", "drop", "border", "borderWidth" }

local function pillTile(pill, tile: { [any]: any }, pressScale: number)
    for _, name in PILL_KEYS do
        tile[name] = pill[name]
    end
    tile.hoverOpacity = 1
    glass.pressable(tile, pressScale)
    return tile
end

-- The unread dot at a workspace tile's top-right corner.
local function unreadDot(ctx)
    return glass.badgeDot(4.5, { align = "topTrailing", dx = -5.5, dy = 6.5, decorative = true }, ctx)
end

-- Deduplicated apps on a workspace for Duo's compact inactive preview (so
-- multiple windows of one app under barWindowLayout show one mini icon).
local function uniqueApps(windows)
    local seen: { [string]: boolean } = {}
    local apps = {}
    for _, item in windows do
        local key = if item.bundle ~= "" then item.bundle else item.id
        if not seen[key] then
            seen[key] = true
            apps[#apps + 1] = item
        end
    end
    return apps
end

local function miniIcon(item, size: number, hitW: number, hitH: number)
    local hidden = item.count > 0 and item.hidden == item.count
    local iconProps: { [any]: any } = {
        key = "mini-" .. item.id,
        w = hitW,
        h = hitH,
        radius = math.max(4, math.round(size * 0.3)),
        hoverScale = 1.08,
        hoverAnimate = "smooth",
        animate = 0.14,
        target = "window " .. item.id,
        menu = true,
        preview = true,
        drag = true,
        help = item.name,
        ui.icon {
            window = item.id,
            w = size,
            h = size,
            radius = math.max(3, math.round(size * 0.24)),
            opacity = if hidden then 0.45 else nil,
            placeholder = "app.dashed",
        },
    }
    if item.count > 1 then
        iconProps.onClick = function(nextCtx)
            nextCtx.state.picker = item.id
        end
        iconProps.popout = true
    else
        iconProps.onClick = "window focus " .. item.id
    end
    glass.pressable(iconProps)
    return ui.stack(iconProps)
end

-- Non-interactive mini app preview for multi-app inactive workspace clusters:
-- decorative so clicks pass through to the parent workspace tile (keeping hit
-- targets >= 20×20 pt per HIG › Foundations › Controls instead of ~14 pt cells).
local function previewIcon(item, size: number)
    local hidden = item.count > 0 and item.hidden == item.count
    return ui.icon {
        key = "preview-" .. item.id,
        window = item.id,
        w = size,
        h = size,
        radius = math.max(3, math.round(size * 0.25)),
        opacity = if hidden then 0.45 else nil,
        placeholder = "app.dashed",
        decorative = true,
    }
end

-- Compact mini-icon preview for an inactive occupied workspace (iPhone Duo
-- vertical compression): one 18 pt interactive icon for a single app (24×20 pt
-- hit target), or a unified folder-style preview (horizontal pair for 2 apps,
-- 2x2 grid for 3+ apps, its last cell an ellipsis past 4) where clicking anywhere on the
-- workspace tile switches cleanly to that workspace and expands its full icons.
local function duoMiniCluster(apps, w: number, m, opacity: number)
    local count = #apps
    if count == 1 then
        local size = math.round(m.icon * 0.72)
        local hitH = math.max(20, size + 2)
        return ui.stack { w = w, h = hitH, opacity = opacity, miniIcon(apps[1], size, math.max(20, size + 6), hitH) },
            hitH
    end
    local gap = 2
    local size = math.max(9, math.floor((w - 8 - gap) / 2))
    local row1 = ui.row {
        gap = gap,
        center = true,
        decorative = true,
        previewIcon(apps[1], size),
        previewIcon(apps[2], size),
    }
    if count == 2 then
        return ui.stack { w = w, h = size, opacity = opacity, decorative = true, row1 }, size
    end
    local second
    if count == 3 then
        second = ui.row { gap = gap, center = true, decorative = true, previewIcon(apps[3], size) }
    elseif count == 4 then
        second = ui.row {
            gap = gap,
            center = true,
            decorative = true,
            previewIcon(apps[3], size),
            previewIcon(apps[4], size),
        }
    else
        -- The fourth cell stands for the rest: an ellipsis, not a "+N" that
        -- in a cell this small would sit under the 10 pt text floor.
        local more = ui.stack {
            key = "mini-more",
            w = size,
            h = size,
            radius = math.max(3, math.round(size * 0.25)),
            fill = "foreground/0.14",
            decorative = true,
            ui.symbol {
                name = "ellipsis",
                size = math.max(6, math.round(size * 0.7)),
                weight = "semibold",
                color = "foreground/0.7",
                decorative = true,
            },
        }
        second = ui.row { gap = gap, center = true, decorative = true, previewIcon(apps[3], size), more }
    end
    local totalH = size * 2 + gap
    return ui.column {
        w = w,
        h = totalH,
        gap = gap,
        center = true,
        opacity = opacity,
        decorative = true,
        row1,
        second,
    },
        totalH
end

-- Extra top and bottom clearance inside an occupied active capsule so both the
-- workspace symbol and the bottom-most squircle app icon sit balanced inside
-- the 18 pt capsule curves.
local ACTIVE_TOP_PAD, ACTIVE_BOTTOM_PAD = 2, 3

local function padActiveEnds(pill, cell)
    if not (cell.occupied and cell.workspace.focused) then
        return cell
    end
    local added = 0
    local head = pill[1]
    if type(head) == "table" and type(head.h) == "number" then
        head.h += ACTIVE_TOP_PAD
        added += ACTIVE_TOP_PAD
    end
    local tail = pill[#pill]
    if type(tail) == "table" and type(tail.h) == "number" then
        tail.h += ACTIVE_BOTTOM_PAD
        added += ACTIVE_BOTTOM_PAD
    end
    if added > 0 and type(cell.length) == "number" then
        local updated = table.clone(cell)
        updated.length = cell.length + added
        return updated
    end
    return cell
end

-- The vertical bar's workspace group: the active workspace's pill as it
-- is, every other workspace a compressed tile, all on the capsule
-- (overflow.wrap).
function duo.group(ctx, pills, cells, m)
    local w = inner(m)
    local tileRadius = glass.tileRadiusFor(ctx)
    local emptyH = math.max(22, math.round(w * 0.72))
    local emptyOpacity = glass.emptyWorkspaceOpacity(ctx)
    local clusterOpacity = if glass.overWindow(ctx) then 0.95 else 0.88

    -- OmniWM's strip gives each pill one cell with its workspace. Anything
    -- else keeps the strip as it came, so cells and pills never fall out of
    -- step (the selection lens and separators follow the cells).
    for index in ipairs(pills) do
        local cell = cells[index]
        if not (cell and cell.workspace) then
            return overflow.wrap(ctx, cells, pills, m, false)
        end
    end

    local duoPills = {}
    local duoCells = {}

    for index, pill in ipairs(pills) do
        local cell = cells[index]
        local workspace = cell.workspace
        local focused = workspace.focused
        local occupied = cell.occupied

        if focused then
            duoPills[#duoPills + 1] = pill
            duoCells[#duoCells + 1] = padActiveEnds(pill, cell)
        else
            local mark = pill[2]
            local help = if type(mark) == "table" then mark.help else nil
            local apps = uniqueApps(workspace.windows)
            if #apps > 0 and type(help) == "string" then
                local names = {}
                for _, item in apps do
                    names[#names + 1] = item.name
                end
                help ..= " · " .. table.concat(names, ", ")
                mark.help = nil
            end

            local tileH: number
            local content
            -- OmniWM's "Hide icons on inactive workspaces": the label alone,
            -- its apps still in the help.
            if #apps > 0 and not m.hideInactiveIcons then
                local markH = if type(mark) == "table" and type(mark.h) == "number"
                    then mark.h
                    else math.round(m.icon * 0.68)
                local cluster, clusterH = duoMiniCluster(apps, w, m, clusterOpacity)
                local innerGap = if #apps == 1 then 2 else 3
                local padTop = 5
                -- A single app's tile ends closer to its icon: the icon's own
                -- transparent margin and the group step already space it.
                local padBottom = if #apps == 1 then 3 else 7
                tileH = padTop + markH + innerGap + clusterH + padBottom
                local body: { [any]: any } = {
                    w = w,
                    gap = innerGap,
                    center = true,
                    dy = if padBottom ~= padTop then (padTop - padBottom) / 2 else nil,
                }
                if mark ~= nil then
                    body[#body + 1] = mark
                end
                body[#body + 1] = cluster
                content = ui.column(body)
            else
                tileH = emptyH
                content = mark
            end

            local tile = pillTile(pill, {
                w = w,
                h = tileH,
                radius = math.min(tileRadius, tileH / 2),
                opacity = if occupied then 1 else emptyOpacity,
                hover = glass.HOVER,
                help = help,
            }, glass.PRESS_BUTTON)
            if content ~= nil then
                tile[#tile + 1] = content
            end
            -- iPhone Duo priority rule: unread badges survive compression.
            if capsule.hasUnreadBadge(ctx, workspace) then
                tile[#tile + 1] = unreadDot(ctx)
            end

            duoPills[#duoPills + 1] = ui.stack(tile)
            duoCells[#duoCells + 1] = { workspace = workspace, occupied = occupied, length = tileH }
        end
    end

    return overflow.wrap(ctx, duoCells, duoPills, m, false)
end

return table.freeze(duo)
