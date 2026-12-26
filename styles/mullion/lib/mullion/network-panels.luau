--!strict
-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- Native macOS 27 Bluetooth and Wi-Fi popovers.

local demo = require("./vars").demo
local glass = require("./glass")
-- The finished look (glass.look): lib/look.luau requires this file, so
-- it cannot be required back.
local L = glass.look
local footer = require("./footer")
local gauges = require("./gauges")
local power = require("./power")
local parts = require("./parts")
local pills = require("./pills")
local service = require("./service")
local wifiSummary = pills.wifiSummary

local panels = {}

-- Room a device's battery reading and pill take from its name.
local BATTERY_ROOM = 72
local function batteryPill(ctx, level: number, low: boolean)
    local fillW = math.max(2, math.round(20 * math.clamp(level, 0, 100) / 100))
    local fill = if level <= power.CRITICAL then "error" elseif low then "warning" else "foreground/0.55"
    return ui.row {
        gap = 1.5,
        ui.stack {
            w = 20,
            h = 10,
            radius = 3,
            fill = glass.emptyTrack(ctx),
            ui.box { align = "leading", w = fillW, h = 10, radius = 3, fill = fill },
        },
        ui.box { w = 1.5, h = 4, radius = 0.75, fill = "foreground/0.35" },
    }
end

-- Permission prompts sit in their own separated section above the settings
-- footer (matching audio.luau and batteries-panel.luau), while plain settings
-- links become footer rows that look.panel sets apart with a hairline.
local function addActions(ctx: Context, rows: { [any]: any }, list: { any }, width: number)
    local hasPrompt = false
    for _, action in list do
        if action.prompt then
            if not hasPrompt then
                -- Nothing above it: Control Center's pinned header has a hairline.
                if #rows > 0 then
                    rows[#rows + 1] = glass.divider(ctx, width)
                end
                hasPrompt = true
            end
            -- OmniWM's Wi-Fi model writes "Location Access"; the other prompts
            -- say "access".
            local text = string.gsub(action.text, "Location Access", "Location access")
            rows[#rows + 1] = L.promptRow(text, action.command, width, action.symbol)
        end
    end
    for _, action in list do
        if not action.prompt then
            rows[#rows + 1] = footer.row(action.text, action.command, width, action.wrap)
        end
    end
end

-- A detail view's title in Control Center, after a Back button running
-- `backAction` (also Control Center's Sound, Displays and Now Playing). The
-- whole row goes back, title included, but only the round button lights up,
-- as look.headerButton does: a highlight across the row looked like a
-- selected list row. It deepens and shrinks while the row is held. Control
-- Center clears ccBackHover and ccBackPress when the row leaves.
local function backHeader(
    ctx: Context,
    key: string,
    backAction: (any) -> (),
    title: string,
    width: number,
    status: string?
)
    local state = ctx.state :: any
    local lit, pressed = glass.raise(glass.FILL.control)
    local held = state.ccBackPress == key
    return ui.row(glass.pressable({
        w = width,
        h = glass.HEADER_H,
        gap = 8,
        onHover = function(owner: any, event: any)
            if event.phase == "began" then
                owner.state.ccBackHover = key
            elseif event.phase == "ended" and owner.state.ccBackHover == key then
                owner.state.ccBackHover = nil
            end
        end,
        onPress = function(owner: any, event: any)
            owner.state.ccBackPress = if event.phase == "down" then key else nil
        end,
        onClick = backAction :: any,
        help = "Back",
        ui.stack(glass.circle(glass.HEADER_H, {
            key = key,
            fill = if held then pressed elseif state.ccBackHover == key then lit else glass.FILL.control,
            scale = if held then glass.PRESS else 1,
            animate = glass.SPRING,
            L.glyph { name = "chevron.left", size = 10, weight = "medium" },
        })),
        L.panelTitle(title, width - glass.HEADER_H - 8, status),
    }, 1))
end

-- The settings row of a panel that has nothing else to show.
local function settingsRow(action: { read text: string, read command: string }, width: number)
    return footer.row(action.text, action.command, width)
end

-- Native macOS 27 Bluetooth rows (shared by the standalone Bluetooth popover
-- and Control Center's inline Bluetooth detail view). With `backAction` the
-- title comes back apart, as the Back header Control Center pins over the
-- rows, and the hairline under it is left out; wifiRows does the same.
function panels.bluetoothRows(ctx: Context, m: any, width: number, backAction: ((any) -> ())?): (any, any?)
    -- Like Wi-Fi's, the header names the state only when it is not On.
    local status = if m and not m.power then m.status else nil
    local rows: { [any]: any } = { w = glass.panelOuter(width), gap = glass.PANEL_GAP }
    local header: any = nil
    if backAction then
        header = backHeader(ctx, "cc-bt-back", backAction, "Bluetooth", width, status)
    else
        rows[1] = L.panelTitle("Bluetooth", width, status)
    end
    local function rule()
        if not header then
            rows[#rows + 1] = glass.divider(ctx, width)
        end
    end
    if not m then
        rule()
        rows[#rows + 1] = L.note("Unavailable", width)
        rows[#rows + 1] = settingsRow(parts.ACTIONS.bluetoothSettings, width)
        return rows, header
    end
    local hasPrompt = false
    for _, action in m.actions do
        if action.prompt then
            hasPrompt = true
            break
        end
    end
    -- Every paired device, the connected ones first, as in macOS's menu. A
    -- click connects or disconnects it (OmniWM 0.9.6's bluetooth connect and
    -- disconnect, which run only from a click's own command string).
    local devices = {}
    for _, entry in m.devices do
        if entry.connected then
            devices[#devices + 1] = entry
        end
    end
    for _, entry in m.devices do
        if not entry.connected then
            devices[#devices + 1] = entry
        end
    end
    if m.power and #devices > 0 then
        rule()
        local list = { w = width, gap = glass.ROWS_GAP, center = false }
        for _, entry in devices do
            local verb = if entry.connected then "disconnect" else "connect"
            local name = demo.device(ctx, entry.name)
            list[#list + 1] = L.listRow(ctx, {
                w = width,
                onClick = if entry.id then "bluetooth " .. verb .. " " .. entry.id else nil,
                help = if entry.id then (if entry.connected then "Disconnect " else "Connect ") .. name else nil,
                badge = L.badge(
                    ctx,
                    if entry.kind ~= nil then power.deviceSymbol(entry.name, entry.kind) else entry.symbol,
                    entry.connected
                ),
                title = name,
                selected = entry.connected,
                trailing = if entry.battery
                    then {
                        ui.row {
                            gap = 5,
                            L.text { text = entry.batteryText, size = 12, color = "secondaryForeground" },
                            batteryPill(ctx, entry.battery, entry.lowBattery == true),
                        },
                    }
                    else nil,
                reserve = if entry.battery then BATTERY_ROOM else nil,
            })
        end
        rows[#rows + 1] = ui.column(list)
    elseif m.power and not hasPrompt then
        rule()
        rows[#rows + 1] = L.note("No Devices", width)
    end
    addActions(ctx, rows, m.actions, width)
    return rows, header
end

-- Native macOS 27 Bluetooth popover: single smoky Liquid Glass sheet with
-- hairline dividers, 26×26 blue/neutral circular device badges, clean
-- single-line device names, pill battery indicator, and Settings footer.
function panels.bluetoothPanel(ctx, m, width: number)
    return L.panel(ctx, (panels.bluetoothRows(ctx, m, width)))
end

-- Networks the standalone popover shows before it scrolls, and its list's
-- height then (Control Center's Wi-Fi detail scrolls as a whole).
local SCROLL_AFTER = 7
local LIST_HEIGHT = 300
-- A section label's height, a one-line row's (26 pt badge and its padding),
-- and the gap between them, to end the scrolling list on a whole row.
local LABEL_H, ROW_H, LIST_GAP = glass.HEADER_H, 32, glass.ROWS_GAP
-- The space before Other Networks when Known Networks comes first.
local SECTION_GAP = 6
-- A row with one line under its name, and with two.
local NOTE_H, NOTE_H2 = 40, 54
-- How long the rows ignore clicks after Other Networks folds or unfolds.
local FOLD_WAIT = 1

-- What a row says under its name: it is joining, or why joining failed.
local function networkNote(entry: WiFiNetwork, data: WiFiNetworks): (string?, boolean)
    if data.joining == entry.id then
        return "Joining…", false
    elseif data.failure and data.failure.id == entry.id then
        return data.failure.message, true
    end
    return nil, false
end

-- What a row leaves for the lock at its end.
local function lockRoom(entry: WiFiNetwork): number
    return if entry.secured then 19 else 0
end

local function networkHeight(ctx: Context, entry: WiFiNetwork, data: WiFiNetworks, width: number): number
    local note = networkNote(entry, data)
    if not note then
        return ROW_H
    end
    local room = width - parts.BADGE_ROOM - lockRoom(entry)
    return if glass.textWidth(ctx, note, 11, "regular") > room then NOTE_H2 else NOTE_H
end

-- One network to join: a grey badge with its signal, its name, a lock when
-- it needs a password, and a line while it joins or when joining failed.
-- One the click hands to Wi-Fi Settings says so in its tooltip, not on a
-- line of its own under every name. While one joins, the others dim, as
-- their clicks wait.
local function networkRow(ctx: Context, entry: WiFiNetwork, data: WiFiNetworks, width: number)
    local note, failed = networkNote(entry, data)
    return L.listRow(ctx, {
        key = "wifi-network-" .. entry.id,
        w = width,
        badge = glass.badge(false, gauges.wifiFan(pills.wifiBars(entry.rssi), 15, "foreground", "foreground/0.25")),
        title = entry.ssid,
        subtitle = note,
        subtitleLines = 2,
        subtitleColor = if failed then glass.statusText(ctx, "error") else nil,
        help = if entry.opensSettings then entry.ssid .. ": opens Wi-Fi Settings" else nil,
        trailing = if entry.secured
            then { L.glyph { name = "lock.fill", w = 11, h = 11, color = "secondaryForeground" } }
            else nil,
        reserve = lockRoom(entry),
        opacity = if data.joining and data.joining ~= entry.id then 0.5 else nil,
        onClick = if data.joining or ctx.state.wifiFolding then nil else "wifi join " .. entry.id,
    })
end

-- Known Networks and Other Networks under the connected one, as in macOS
-- 27's Wi-Fi menu, after OmniWM's Default (wifi.networkSections). Reading
-- ctx.data.wifiNetworks scans every 10 s, so only popouts may call this,
-- and it stays empty until Location access is allowed.
local function addNetworks(ctx: Context, rows: { [any]: any }, width: number, scrolls: boolean)
    local status = ctx.data.wifi
    if not status or not status.power or status.location ~= "authorized" then
        return
    end
    -- Nearby network names are private too.
    local data = ctx.data.wifiNetworks
    if not data or demo.on(ctx) then
        return
    end
    local current = if status.connected then status.ssid else nil
    local list: { [any]: any } = { w = width, gap = glass.ROWS_GAP, center = false }
    local count = 0
    -- The connected network shows above, so a section leaves it out.
    local function others(entries: { WiFiNetwork }): { WiFiNetwork }
        local kept = {}
        for _, entry in entries do
            if entry.ssid ~= current then
                kept[#kept + 1] = entry
            end
        end
        return kept
    end
    -- Heights of the list's items, in order, for the scrolling list's height.
    local heights = {}
    local function section(label: string, entries: { WiFiNetwork }, trailing: any?, folded: boolean?)
        local head: { [any]: any } = { w = width, h = LABEL_H, gap = 6, L.sectionLabel(label, nil, 1) }
        head[#head + 1] = trailing
        list[#list + 1] = ui.row(head)
        heights[#heights + 1] = LABEL_H
        if folded then
            return
        end
        for _, entry in entries do
            list[#list + 1] = networkRow(ctx, entry, data, width)
            heights[#heights + 1] = networkHeight(ctx, entry, data, width)
            count += 1
        end
    end
    local known, other = others(data.known), others(data.other)
    if #known > 0 then
        section("Known Networks", known)
    end
    -- While a network joins, a scan waits like the rows do.
    local refresh
    if data.scanning then
        refresh = L.caption { text = "Scanning…" }
    else
        refresh = L.headerButton("arrow.clockwise", if data.joining then nil else "wifi scan", {
            key = "wifi-scan",
            help = "Scan for Networks",
        })
    end
    if #known > 0 then
        list[#list + 1] = ui.box { w = width, h = SECTION_GAP, decorative = true }
        heights[#heights + 1] = SECTION_GAP
    end
    -- As in macOS, Other Networks folds away once a known network is at hand
    -- (ctx.state.wifiOthers remembers a click); it shows while there is none.
    local opened = ctx.state.wifiOthers
    if opened == nil then
        opened = #known == 0 and current == nil
    end
    local fold = L.headerButton(if opened then "chevron.down" else "chevron.right", function(next: any)
        next.state.wifiOthers = not opened
        -- The panel stays centred on its tile, so this chevron moves away and
        -- a network can land under the pointer: a second click must not join it.
        local state = next.state
        service.rearm(state, "wifiFolding", FOLD_WAIT, function()
            state.wifiFoldedAt = os.clock()
        end)
    end, { key = "wifi-others", help = if opened then "Hide Other Networks" else "Show Other Networks" })
    section("Other Networks", other, ui.row { gap = 2, refresh, fold }, not opened)
    if opened and #other == 0 and not data.scanning then
        local text = if #known > 0 or current then "No Other Networks" else "No Networks Found"
        list[#list + 1] = L.note(text, width)
    end
    rows[#rows + 1] = glass.divider(ctx, width)
    if scrolls and count > SCROLL_AFTER then
        -- Ends on the last whole row that fits, never through one. The
        -- scrolling column clips, so it is as wide as the rows' reach.
        local height = 0
        for index, h in heights do
            local next = height + (if index > 1 then LIST_GAP else 0) + h
            if next > LIST_HEIGHT then
                break
            end
            height = next
        end
        local bleed = glass.ROW_BLEED
        local wide: { [any]: any } = {
            w = width + 2 * bleed,
            h = height,
            scroll = true,
            gap = LIST_GAP,
            center = false,
            align = "leading",
            dx = -bleed,
        }
        for index, item in ipairs(list) do
            wide[index] =
                ui.stack { w = width + 2 * bleed, h = heights[index], ui.stack { w = width, align = "center", item } }
        end
        rows[#rows + 1] = ui.stack { w = width, h = height, ui.column(wide) }
    else
        rows[#rows + 1] = ui.column(list)
    end
end

-- Native macOS 27 Wi-Fi rows (shared by the standalone Wi-Fi popover and
-- Control Center's inline Wi-Fi detail view).
function panels.wifiRows(ctx: Context, m: any, width: number, backAction: ((any) -> ())?): (any, any?)
    if m and m.connected and m.name then
        m = table.clone(m)
        m.name = demo.network(ctx, m.name)
    end
    local rows: { [any]: any } = { w = glass.panelOuter(width), gap = glass.PANEL_GAP }
    local header: any = nil
    -- A title over what follows; the first is the pinned header in Control Center.
    local function title(label: string, status: string?, ruled: boolean)
        if backAction and not header then
            header = backHeader(ctx, "cc-wifi-back", backAction, label, width, status)
            return
        end
        rows[#rows + 1] = L.panelTitle(label, width, status)
        if ruled then
            rows[#rows + 1] = glass.divider(ctx, width)
        end
    end
    if not m or (not m.wired and not m.available) then
        title("Wi-Fi", nil, true)
        rows[#rows + 1] = L.note("Unavailable", width)
        rows[#rows + 1] = settingsRow(parts.ACTIONS.wifiSettings, width)
        return rows, header
    end
    if m.wired then
        title("Network", nil, true)
        rows[#rows + 1] = L.listRow(ctx, {
            w = width,
            badge = L.badge(ctx, "network", true),
            title = "Ethernet",
            selected = true,
            subtitle = "Connected",
        })
        if m.available then
            rows[#rows + 1] = glass.divider(ctx, width)
        end
    end
    if m.available then
        -- "On" would sit where macOS puts the switch and do nothing; only
        -- "Off" says something the panel doesn't show.
        title("Wi-Fi", if m.power then nil else m.status, m.power == true)
        if m.power then
            if m.connected then
                local summary = wifiSummary(ctx.data.wifi)
                if not summary then
                    local summaryParts = {}
                    for _, entry in m.details do
                        summaryParts[#summaryParts + 1] = entry.value
                    end
                    summary = if #summaryParts > 0 then table.concat(summaryParts, " · ") else nil
                end
                rows[#rows + 1] = L.listRow(ctx, {
                    w = width,
                    badge = glass.badge(true, gauges.wifiFan(m.level, 15, "accentForeground", "accentForeground/0.32")),
                    title = m.name,
                    selected = true,
                    subtitle = summary,
                    subtitleLines = 2,
                })
            else
                rows[#rows + 1] = L.note("Not Connected", width)
            end
            addNetworks(ctx, rows, width, backAction == nil)
        end
    end
    addActions(ctx, rows, m.actions, width)
    return rows, header
end

-- Native macOS 27 Wi-Fi popover: single smoky Liquid Glass sheet with hairline
-- dividers, 26×26 solid blue circle + white Wi-Fi signal fan, compact network
-- details, and Settings footer.
function panels.wifiPanel(ctx, m, width: number)
    return L.panel(ctx, (panels.wifiRows(ctx, m, width)))
end

panels.backHeader = backHeader

return table.freeze(panels)
