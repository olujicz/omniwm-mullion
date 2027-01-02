-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- A fake OmniShell host, so tests can load a whole widget (render, popout,
-- trigger) instead of only the pure libs. Every module the widget requires
-- from styles/mullion is loaded for real, all in one environment that holds
-- the fakes: `ui` and `look` return plain tables with their props, `omniwm`
-- records what it is asked to do, `json.decode` reads values made with
-- host.encode, os.time() returns host.now and os.clock() host.clock. Modules from OmniWM's own
-- default style (lib/media, lib/look's dependencies) are stubbed.
--
--   local host = require("./host")
--   local live = host.widget("mullion-live")
--   local ctx = host.ctx({ vars = { ["mullion.alert"] = host.encode({...}) } })
--   local tree = live.render(ctx)
--   host.find(tree, "meeting")      -- the node keyed "meeting", or nil
--   host.calls                      -- { {"run", "media pause"}, {"open", url}, {"copy", text}, {"flex", name} }
--   host.http[1]({ ok = true, json = ... })  -- answers the first omniwm.http request

local host = {}

local STYLE = "styles/mullion/"

host.now = 1796652000
-- os.clock() reads this; util.once guards a shortcut by it, so a test that
-- fires one twice advances it (host.clock += 1).
host.clock = 0
host.calls = {} :: { { any } }
-- omniwm.http's callbacks, in the order the requests were made, for a test
-- to answer one: host.http[1]({ ok = true, status = 200, json = {...} }).
host.http = {} :: { (any) -> () }
-- The requests themselves, in the same order, for their headers.
host.requests = {} :: { any }
host.store = {} :: { [string]: any }
-- omniwm.after's timers, oldest first; host.fire() runs them.
host.timers = {} :: { { callback: () -> (), cancelled: boolean, due: number } }
-- omniwm.provider.send's callbacks, in order: host.sent[1]({ ok = true }).
host.sent = {} :: { (any) -> () }
-- How many more times omniwm.invokeFlexCommand works before it raises, as
-- OmniWM's does outside a mouse click and on a click's second command; nil
-- for no limit.
host.flexLeft = nil :: number?
-- The error omniwm.after and omniwm.store.set refuse with, as OmniWM's do
-- past its job limit or on a failed save; nil while they work.
host.refuse = {} :: { after: string?, store: string? }

-- Decoded values by their token; vars.read caches by text, so each token
-- is new.
local decoded: { [string]: any } = {}
local tokens = 0
function host.encode(value: any): string
    tokens += 1
    local token = "json#" .. tokens
    decoded[token] = value
    return token
end

local function record(...)
    table.insert(host.calls, { ... })
end

-- Clears what the last test recorded and stored.
function host.reset()
    table.clear(host.calls)
    table.clear(host.store)
    table.clear(host.http)
    table.clear(host.requests)
    table.clear(host.timers)
    table.clear(host.sent)
    host.flexLeft = nil
    table.clear(host.refuse)
end

-- Runs the timers waiting now, and those they start, in the order they are
-- due, with host.clock at that time. With `within`, only those due in that
-- many seconds, and the clock moves on by as much.
function host.fire(within: number?)
    local stop = if within then host.clock + within else math.huge
    while #host.timers > 0 do
        local first = 1
        for index, timer in host.timers do
            if timer.due < host.timers[first].due then
                first = index
            end
        end
        if host.timers[first].due > stop then
            break
        end
        local timer = table.remove(host.timers, first) :: any
        if not timer.cancelled then
            host.clock = math.max(host.clock, timer.due)
            timer.callback()
        end
    end
    if within then
        host.clock = stop
    end
end

-- A callable that returns its props table tagged with `kind`.
local function node(kind: string)
    -- selene: allow(unused_variable)
    return function(props: any, ...)
        local n = if type(props) == "table" then props else { value = props }
        n.kind = kind
        return n
    end
end

local ui = setmetatable({ popout = "ui.popout" }, {
    __index = function(_, name)
        return node("ui." .. name)
    end,
})

-- look: OmniWM's default skin is not here, so the fields widgets read as
-- values get fixed ones, the queries plain answers, and every other call
-- gives back a node.
-- A look call: its arguments other than ctx, under `kind`.
local function lookNode(kind: string)
    return function(...)
        local n: { [any]: any } = { kind = kind }
        for _, arg in { ... } do
            if not (type(arg) == "table" and type(arg.select) == "function") then
                table.insert(n, arg)
            end
        end
        return n
    end
end

local look = setmetatable({
    controlGlyph = 16,
    captionlessGlyph = 16,
    CAPTION_SIZE = 10,
    idleSymbol = function()
        return "foreground"
    end,
    controlHover = "foreground/0.1",
    gentle = { spring = "gentle" },
    spring = { spring = "default" },
    hover = "foreground/0.1",
    volumeGlyph = 1,
    layoutChip = { base = 32, h = 15, text = 9 },
    width = 280,
    panelWidth = function()
        return 320
    end,
    scale = function()
        return 1
    end,
    pillWidth = function()
        return 32
    end,
    barTextSize = function()
        return 13
    end,
    isVertical = function(ctx)
        return ctx.select("bar", "style", "vertical") ~= false
    end,
    -- As lib/look.luau's: Light Mode draws a warning as a wash with amber ink.
    statusFill = function(color, kind, ctx)
        if ctx ~= nil and ctx.data.appearance == "light" then
            return color .. (if color == "warning" then "/0.20" else "/0.92")
        end
        return color .. (if kind == "privacy" then "/0.16" elseif kind == "muted" then "/0.18" else "/0.14")
    end,
    statusInk = function(color, ctx)
        if ctx ~= nil and ctx.data.appearance == "light" then
            return if color == "warning" then "#8F2500" else "accentForeground"
        end
        return color
    end,
    statusHover = function(color, kind, ctx)
        if ctx ~= nil and ctx.data.appearance == "light" then
            return color .. (if color == "warning" then "/0.28" else "/0.80")
        end
        return color .. (if kind == "privacy" then "/0.24" elseif kind == "muted" then "/0.26" else "/0.22")
    end,
    statusPress = function(color, kind, ctx)
        if ctx ~= nil and ctx.data.appearance == "light" then
            return color .. (if color == "warning" then "/0.36" else "/0.70")
        end
        return color .. (if kind == "privacy" then "/0.30" elseif kind == "muted" then "/0.32" else "/0.28")
    end,
    modeChip = function()
        return nil
    end,
    presence = function(props)
        return props
    end,
    pressable = function(props)
        return props
    end,
    pill = function(items)
        -- pills.pill keys the capsule from items.capsuleKey (lib/mullion/pills).
        items.key = items.capsuleKey
        items.capsuleKey = nil
        items.kind = "look.pill"
        return items
    end,
}, {
    __index = function(_, name)
        return lookNode("look." .. name)
    end,
})
function look.statusProps(props, color, kind, ctx)
    props.fill = look.statusFill(color, kind, ctx)
    props.hover = look.statusHover(color, kind, ctx)
    props.pressFill = look.statusPress(color, kind, ctx)
    return props
end

-- OmniWM's default-style modules: lib/media reads ctx.data.mediaState;
-- lib/notification-presentation is a function that builds the notification
-- look, whose scale is 1.
local presentation = {
    scale = function()
        return 1
    end,
}
-- What Mullion passes in, over `base`; any other call gives back a node.
local function filled(kind: string, hooks: any, base: any?): any
    return setmetatable({}, {
        __index = function(_, name)
            local value = if base and base[name] ~= nil then base[name] else hooks[name]
            return if value ~= nil then value else lookNode(kind .. "." .. name)
        end,
    })
end
local stubs: { [string]: any } = {
    -- OmniWM's lib/battery.state (ShellDefault/lib/battery.luau): the Mac's
    -- own battery, nil without one.
    battery = setmetatable({
        state = function(ctx)
            local level = ctx.data.battery
            if not level then
                return nil
            end
            local charging = ctx.data.charging == true
            return { level = level, charging = charging, symbol = "battery", percent = ctx.format.percent(level / 100) }
        end,
    }, {
        __index = function()
            return function() end
        end,
    }),
    -- lib/audio.state: the default output's volume and mute.
    audio = setmetatable({
        state = function(ctx)
            local volume = ctx.data.volume
            return {
                volume = volume,
                muted = ctx.data.muted == true,
                percent = volume and ctx.format.percent(volume / 100),
            }
        end,
    }, {
        __index = function()
            return function() end
        end,
    }),
    ["notification-presentation"] = function(hooks)
        return filled("presentation", hooks, presentation)
    end,
    -- OmniWM's skin builder: host.lib("look") is Mullion's real look on it.
    skin = function(hooks)
        return filled("look", hooks)
    end,
    -- Controls' Wi-Fi panel, which Live's Wi-Fi tile opens.
    wifi = setmetatable({
        popout = function()
            return ui.box { key = "fake-wifi-panel" }
        end,
        -- Controls' Wi-Fi tile: shown while ctx.data.wifi is set.
        state = function(ctx)
            local data = ctx.data.wifi
            -- OmniWM's help is the SSID while it has one (lib/wifi.luau).
            return data
                and {
                    help = data.ssid or "Wi-Fi",
                    ssid = data.ssid,
                    power = data.power,
                    connected = data.connected,
                    level = 3,
                }
        end,
    }, {
        __index = function()
            return function() end
        end,
    }),
    media = {
        state = function(ctx)
            return ctx.data.mediaState
        end,
        model = function(ctx)
            return ctx.data.mediaState or {}
        end,
    },
}
local function stub(name: string)
    if stubs[name] then
        return stubs[name]
    end
    -- Any other: its functions return nothing; called itself (a module
    -- that returns a function), it gives back another stub.
    local any
    any = setmetatable({}, {
        __index = function()
            return function() end
        end,
        __call = function()
            return any
        end,
    })
    return any
end

local omniwm = {
    run = function(command)
        record("run", command)
    end,
    open = function(url)
        record("open", url)
    end,
    log = function(text)
        record("log", text)
    end,
    clipboard = {
        copy = function(text, callback)
            record("copy", text)
            if callback then
                callback({ ok = true })
            end
        end,
    },
    after = function(delay, callback)
        if host.refuse.after then
            return nil, host.refuse.after
        end
        local timer = { callback = callback, cancelled = false, due = host.clock + delay }
        table.insert(host.timers, timer)
        return {
            cancel = function()
                timer.cancelled = true
            end,
        }
    end,
    http = function(request, callback)
        record("http", request.method or "GET", request.url, request.body)
        table.insert(host.http, callback)
        table.insert(host.requests, request)
        return { cancel = function() end }
    end,
    provider = {
        send = function(name, args, _options, callback)
            record("send", name, args.mode)
            table.insert(host.sent, callback)
            return {}
        end,
    },
    invokeFlexCommand = function(name)
        if host.flexLeft then
            if host.flexLeft == 0 then
                error("omniwm.invokeFlexCommand requires a mouse click")
            end
            host.flexLeft -= 1
        end
        record("flex", name)
    end,
    lock = function()
        return true
    end,
    store = {
        get = function(key)
            return host.store[key]
        end,
        set = function(key, value)
            if host.refuse.store then
                return nil, host.refuse.store
            end
            host.store[key] = value
            return true
        end,
    },
}

-- selene: allow(global_usage) -- the stubbed environment falls back to the real globals
local env = setmetatable({
    ui = ui,
    omniwm = omniwm,
    json = {
        decode = function(text)
            local value = decoded[text]
            if value == nil then
                error("malformed JSON: " .. tostring(text))
            end
            return value
        end,
    },
    os = setmetatable({
        time = function(date: any?)
            return if date then os.time(date) else host.now
        end,
        clock = function()
            return host.clock
        end,
    }, { __index = os }),
}, { __index = _G })

local loaded: { [string]: any } = {}

-- The style's sources by path without ".luau" (tests/sources.zsh writes
-- them: the luau CLI cannot read files).
local ok, sources = pcall(require, "./.sources")
if not ok then
    error("tests/.sources.luau is missing: run zsh tests/sources.zsh (just test does)")
end

local function read(path: string): string?
    return sources[(string.gsub(path, "%.luau$", ""))]
end

-- "a/b/../c" → "a/c".
local function normalize(path: string): string
    local parts = {}
    for part in string.gmatch(path, "[^/]+") do
        if part == ".." then
            table.remove(parts)
        elseif part ~= "." then
            table.insert(parts, part)
        end
    end
    return table.concat(parts, "/")
end

local load: (string) -> any

-- The require each module sees: paths relative to its own folder.
local function requirer(folder: string)
    return function(path: string)
        local target = normalize(folder .. "/" .. path)
        if target == normalize(STYLE .. "lib/look") then
            return look
        end
        return load(target)
    end
end

function load(target: string): any
    if loaded[target] ~= nil then
        return loaded[target]
    end
    -- An init.luau stands for its folder: its requires are relative to the
    -- folder's parent, as for any other module in that parent.
    local source = read(target .. ".luau") or read(target .. "/init.luau")
    if not source then
        local value = stub(string.match(target, "([^/]+)$") or target)
        loaded[target] = value
        return value
    end
    local folder = string.match(target, "^(.*)/[^/]*$") or "."
    local moduleEnv = setmetatable({ require = requirer(folder) }, { __index = env, __newindex = env })
    local chunk = assert(loadstring(source, "@" .. target))
    setfenv(chunk, moduleEnv)
    local value = chunk()
    if target == normalize(STYLE .. "lib/mullion/glass") then
        -- The parts lib/look.luau requires reach it through glass.look.
        value.bindLook(look)
    end
    loaded[target] = if value == nil then true else value
    return value
end

-- A widget's hooks (render, popout, trigger), loaded once with its own
-- globals so two widgets don't share them. A component (component.luau:
-- mullion-privacy, mullion-helper) has only render, its bar view.
function host.widget(name: string): { [string]: any }
    local folder = STYLE .. "widgets/" .. name
    local path = folder .. (if read(folder .. "/init.luau") then "/init.luau" else "/component.luau")
    local source = assert(read(path), "no widget " .. name)
    -- Requires are relative to widgets/, as in OmniShell.
    local globals: { [string]: any } = setmetatable({ require = requirer(STYLE .. "widgets") }, { __index = env }) :: any
    local chunk = assert(loadstring(source, "@" .. path))
    setfenv(chunk, globals)
    local component = chunk()
    if component then
        -- A component returns its views; the bar's is its render.
        globals.render = component.views.bar
    end
    return globals
end

-- A component's manifest (component.manifest.luau), as a table.
function host.manifest(name: string): any
    return load(STYLE .. "widgets/" .. name .. "/component.manifest")
end

-- A lib of the style by its path under lib/ ("mullion/meetings"), loaded
-- with the fake host.
-- The fake look, which libs reach through glass.look.
host.look = look

function host.lib(path: string): any
    return load(STYLE .. "lib/" .. path)
end

-- Mullion's shared components are the real ones (as lib/look.luau's hooks), so
-- a test sees the labels and clicks a panel hands them.
for file, names in
    {
        parts = {
            "panelTitle",
            "headline",
            "sectionLabel",
            "note",
            "warning",
            "chevron",
            "headerButton",
            "pushButton",
            "listRow",
            "promptRow",
        },
        glass = { "panelOuter" },
        ["controls-ui"] = { "sliderRow", "leadGlyph" },
    } :: { [string]: { string } }
do
    for _, name in names do
        look[name] = function(...)
            return host.lib("mullion/" .. file)[name](...)
        end
    end
end

-- The names of every widget, sorted.
function host.widgets(): { string }
    local list = {}
    for path in sources do
        local name, file = string.match(path, "^" .. STYLE .. "widgets/([^/]+)/([^/]+)$")
        if name and (file == "init" or file == "component") then
            table.insert(list, name)
        end
    end
    table.sort(list)
    return list
end

-- A Context over `data` (ctx.data). select walks the path; format gives
-- plain strings; state is the widget's own table.
function host.ctx(data: { [string]: any }?): any
    local d = data or {}
    -- What OmniWM always provides, even before any provider reports.
    if d.clock == nil then
        d.clock = "09:41"
    end
    if d.bar == nil then
        d.bar = { style = {} }
    end
    local ctx = {
        data = d,
        state = {},
        instance = "test",
        select = function(...)
            local value: any = d
            for _, key in { ... } do
                if type(value) ~= "table" then
                    return nil
                end
                value = value[key]
            end
            return value
        end,
        format = setmetatable({
            date = function(t)
                return os.date("!%H:%M", t)
            end,
            -- About SF Pro's average advance: 0.55 of the size a character.
            measure = function(text: string, style: any?)
                local size = (style and style.size) or 13
                return (utf8.len(text) or #text) * size * 0.55, size * 1.2
            end,
            -- OmniWM's in English: a whole percentage, "42%".
            percent = function(fraction: number)
                return string.format("%d%%", math.round(fraction * 100))
            end,
        }, {
            __index = function()
                return function(v)
                    return tostring(v)
                end
            end,
        }),
    }
    return ctx
end

-- The first node keyed `key` in `tree`, depth first.
function host.find(tree: any, key: string): any
    if type(tree) ~= "table" then
        return nil
    end
    if tree.key == key then
        return tree
    end
    for k, child in tree do
        if k ~= "kind" then
            local found = host.find(child, key)
            if found then
                return found
            end
        end
    end
    return nil
end

-- The first node that draws exactly this text.
function host.text(tree: any, text: string): any
    if type(tree) ~= "table" then
        return nil
    elseif tree.text == text then
        return tree
    end
    for _, child in tree do
        local found = host.text(child, text)
        if found then
            return found
        end
    end
    return nil
end

-- The test reporter every test file shares (check.luau).
local test = require("./check")
host.check = test.check
host.done = test.done

return host
