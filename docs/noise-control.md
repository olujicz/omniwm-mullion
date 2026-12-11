# AirPods noise control in the sound panel

By default, AirPods noise control is an orb on the bar, above the controls capsule. It can sit in the sound panel instead, the way the macOS Sound menu shows it: click the AirPods row while they are the output, and **Listening Mode** and **Conversation Awareness** open under it.

It needs [pods-control](optional-dependencies.md#airpods-noise-control-pods-control) and an OmniWM build after 0.9.0.

## Set it up

Install the OmniFlex recipe **Mullion AirPods** from **Community** and choose **Turn On**. The panel can't reach the helper, which runs pods-control, so its rows run the recipe's commands instead. While the recipe is on, noise control sits in the sound panel. Turn it off, and noise control is back on the bar within three minutes.

Without Community, copy [`flex/mullion-airpods/init.luau`](../flex/mullion-airpods/init.luau) into `~/.config/omniwm/init.luau`, inside a `do … end` block. The recipe and a copy can't both be on, since they declare the same commands.

It isn't an option of the helper, because OmniWM gives a widget like the helper, placed on the bar, only its default options.

### A shortcut

The recipe takes no shortcut, so it never clashes with yours. To switch between Noise Cancellation and Transparency with Hyper+Y, add this to `init.luau`:

```lua
omniwm.keymap.set("Control+Option+Command+Y", function()
    omniwm.launch({ "/bin/sh", "-c", 'PATH="/opt/homebrew/bin:/usr/local/bin:$PATH" exec pods-control "$@"',
        "pods-control", "listening-mode", "cycle", "--modes", "noise-cancellation,transparency", "--json" },
        function(result)
            local mode = string.match(result.stdout, '"listeningMode"%s*:%s*"([%w%-]+)"')
            if result.status == "exited" and result.code == 0 and mode then
                -- Moves the panel's tick at once.
                omniwm.dispatch("shell", "set", "mullion.airpodsSet",
                    string.format('{"mode":"%s","at":%d}', mode, os.time()))
            end
        end)
end, { label = "AirPods Noise Control" })
```

## How it works

- The helper reads the AirPods mode every 10 seconds and shares it as the shell value `mullion.airpods`.
- The recipe announces its commands every minute as `mullion.airpodsCommands`; the panel shows the rows while that is under three minutes old.
- A row runs `mullion-airpods-<mode>` or `mullion-airpods-ca-<on|off>`, which sets it with pods-control and shares it as `mullion.airpodsSet`, so the tick moves at once.
- While AirPods are the output, clicking their row opens or closes the band, and a chevron shows which. While they aren't, the click switches to them, as before. The band starts closed and stays as you left it until OmniWM restarts.
