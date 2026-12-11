-- SPDX-License-Identifier: GPL-2.0-only
-- Copyright (C) 2026 olujicz
--
-- AirPods Listening Mode and Conversation Awareness in Mullion's sound
-- panel. The panel can't reach the Mullion helper, which reads the AirPods
-- with pods-control, so its rows run these commands instead. While this
-- recipe is on, noise control sits in the sound panel instead of on the bar.
--
-- Shell values (Mullion's lib/mullion/noise-control.luau reads them):
--   mullion.airpodsCommands  {"version": 2, "at": seconds}, every minute,
--                            so the panel drops the rows within three
--                            minutes of the recipe turning off
--   mullion.airpodsSet       {<field>: value, "at": seconds}, after a
--                            change, so the tick moves before the helper's
--                            next reading

-- pods-control from Homebrew, on Apple silicon or Intel.
local PODS = { "/bin/sh", "-c", 'PATH="/opt/homebrew/bin:/usr/local/bin:$PATH" exec pods-control "$@"',
    "pods-control" }

local function announce(field: string, value: string)
    omniwm.dispatch("shell", "set", "mullion.airpodsSet",
        string.format('{"%s":"%s","at":%d}', field, value, os.time()))
end

-- Runs pods-control with args, then announces value when it succeeded.
local function run(args: { string }, field: string, value: string)
    local argv = table.clone(PODS)
    table.move(args, 1, #args, #argv + 1, argv)
    omniwm.launch(argv, function(result)
        if result.status == "exited" and result.code == 0 then
            announce(field, value)
        end
    end)
end

for _, mode in { "off", "transparency", "adaptive", "noise-cancellation" } do
    omniwm.command("mullion-airpods-" .. mode, function()
        run({ "listening-mode", "set", mode }, "mode", mode)
    end, { fromWidgets = true })
end
for _, state in { "on", "off" } do
    omniwm.command("mullion-airpods-ca-" .. state, function()
        run({ "conversation-awareness", "set", state }, "conversationAwareness", state)
    end, { fromWidgets = true })
end

local function publish()
    omniwm.dispatch("shell", "set", "mullion.airpodsCommands",
        string.format('{"version":2,"at":%d}', os.time()))
end
omniwm.timer({ afterSeconds = 1 }, publish)
omniwm.timer({ everySeconds = 60 }, publish)
