# AirPods noise control in the sound panel

By default, AirPods noise control is an orb on the bar, above the controls capsule. It can sit in the sound panel instead, the way the macOS Sound menu shows it: click the AirPods row while they are the output, and **Listening Mode** and **Conversation Awareness** open under it.

It needs [pods-control](optional-dependencies.md#airpods-noise-control-pods-control) and an OmniWM build after 0.9.0.

## Set it up

Add the commands below to `~/.config/omniwm/init.luau`. The panel can't reach the helper, which runs pods-control, so its rows run these commands instead. Once they load, noise control moves from the bar to the sound panel. Remove them, and it's back on the bar after OmniWM restarts.

It isn't an option of the helper, because OmniWM gives a widget like the helper, placed on the bar, only its default options.

```lua
-- Mullion: AirPods listening modes and Conversation Awareness in the sound
-- panel. Hyper+Y switches between Noise Cancellation and Transparency.
do
    local PODS = "/opt/homebrew/bin/pods-control"

    -- Tells the panel what changed at once; the helper reads it within 10 s.
    local function announce(field: string, value: string)
        omniwm.dispatch("shell", "set", "mullion.airpodsSet",
            string.format('{"%s":"%s","at":%d}', field, value, os.time()))
    end

    -- Runs pods-control, then announces value when it succeeded.
    local function run(argv: { string }, field: string, value: string)
        omniwm.launch(argv, function(result)
            if result.status == "exited" and result.code == 0 then
                announce(field, value)
            end
        end)
    end

    for _, mode in { "off", "transparency", "adaptive", "noise-cancellation" } do
        omniwm.command("mullion-airpods-" .. mode, function()
            run({ PODS, "listening-mode", "set", mode }, "mode", mode)
        end, { fromWidgets = true })
    end
    for _, state in { "on", "off" } do
        omniwm.command("mullion-airpods-ca-" .. state, function()
            run({ PODS, "conversation-awareness", "set", state }, "conversationAwareness", state)
        end, { fromWidgets = true })
    end

    omniwm.keymap.set("Control+Option+Command+Y", function()
        omniwm.launch({ PODS, "listening-mode", "cycle", "--modes", "noise-cancellation,transparency", "--json" },
            function(result)
                local mode = string.match(result.stdout, '"listeningMode"%s*:%s*"([%w%-]+)"')
                if result.status == "exited" and result.code == 0 and mode then
                    announce("mode", mode)
                end
            end)
    end, { label = "AirPods Noise Control" })

    -- Lets the panel know which commands are here.
    omniwm.timer({ afterSeconds = 1 }, function()
        omniwm.dispatch("shell", "set", "mullion.airpodsCommands", '{"version":2}')
    end)
end
```

Drop the `keymap.set` block if you don't want the shortcut, or change its keys.

## How it works

- The helper reads the AirPods mode every 10 seconds and shares it as the shell value `mullion.airpods`.
- A row runs `mullion-airpods-<mode>` or `mullion-airpods-ca-<on|off>`, which sets it with pods-control and shares it as `mullion.airpodsSet`, so the tick moves at once.
- While AirPods are the output, clicking their row opens or closes the band, and a chevron shows which. While they aren't, the click switches to them, as before. The band starts closed and stays as you left it until OmniWM restarts.
