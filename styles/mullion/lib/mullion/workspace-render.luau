-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Display focus for the workspace and scratchpad hooks
-- (workspace-hooks.luau), and what the hooks OmniWM calls without a ctx
-- need from the render they run in.
--
-- Hook order. OmniWM passes no ctx to workspacePill, windowIcon,
-- countBadge, hiddenIndicator, scratchpadPill, scratchpadLabel and
-- scratchpadCount, and nothing in the API says in which order it calls the
-- hooks. This module relies on the order OmniWM's own widgets use (its
-- widgets/workspaces and widgets/scratchpads): within one render the metrics
-- hook runs first (workspaceMetrics, scratchpadMetrics), then the per-item
-- hooks, then the group hook (workspaceGroup, scratchpadGroup) last. The
-- metrics hook calls render.begin(ctx) and the group hook render.finish(),
-- so between them render.ctx, render.displayFocused and render.backgroundTab
-- are this render's. This is the only place that relies on it: every hook
-- that gets a ctx uses its own, and every function given one takes it as an
-- argument. Each widget (workspaces, scratchpads) runs its own copy of the
-- modules, so the two never share this state.

local render = {}

-- The render's ctx, between begin and finish; nil otherwise, so a ctx is
-- never kept past its render.
render.ctx = nil :: any
-- Whether this bar's display has keyboard focus (see barDisplayFocused).
-- Kept after finish: a hook that runs late gets the last render's.
render.displayFocused = true
-- Background tabs: windows of a tabbed column other than its active tab, by
-- window ID. A column is tabbed when one of its windows is the active tab.
-- Filled by findBackgroundTabs (workspaceMetrics) for windowIcon. Column
-- members are only listed apart while a widget reads barWindowLayout
-- (widgets/mullion-columns); otherwise this stays empty.
render.backgroundTab = {} :: { [string]: boolean }

-- Whether a workspace's display has keyboard focus. The bar marks each
-- display's active workspace focused; ctx.data.workspaces marks only the one
-- that has keyboard focus. Worked out afresh wherever it is needed (both
-- callers get ctx), so it is never stale: OmniWM calls workspaceMarker only
-- for some workspaces (labels on, or no window icons), so state handed over
-- from it went stale with labels off.
function render.displayHasFocus(ctx, workspace): boolean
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

-- Whether this bar's display has keyboard focus (true when it shows no
-- active workspace).
function render.barDisplayFocused(ctx): boolean
    local bar = ctx.data.bar
    for _, workspace in (bar and bar.workspaces) or {} do
        if workspace.focused then
            return render.displayHasFocus(ctx, workspace)
        end
    end
    return true
end

-- Rebuilds render.backgroundTab from the bar's workspaces.
function render.findBackgroundTabs(ctx)
    local backgroundTab = render.backgroundTab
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

-- A render starts (the metrics hook): keeps its ctx and works out the
-- display's focus.
function render.begin(ctx)
    render.ctx = ctx
    render.displayFocused = render.barDisplayFocused(ctx)
end

-- A render's items are all drawn (the group hook): drops its ctx.
function render.finish()
    render.ctx = nil
end

return render
