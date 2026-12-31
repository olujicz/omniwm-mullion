# AirPods noise control

AirPods noise control sits in the sound panel, the way the macOS Sound menu shows it. Open the panel from the volume tile and click the AirPods row while they are the output. **Listening Mode** and **Conversation Awareness** open under it.

![The AirPods row open in the sound panel, with Listening Mode and Conversation Awareness](../flex/mullion-airpods/previews/sound-panel.png)

The sound panel needs the recipe **Mullion AirPods** (below). Without it, noise control is an orb in the middle of the bar instead, after the Live Activity, while AirPods are the output. Click the orb to switch the mode.

It needs [pods-control](optional-dependencies.md#airpods-noise-control-pods-control).

## Set it up

In **Community**, open the OmniFlex recipe **Mullion AirPods** and click **Add Mullion AirPods…**. It starts turned off: click **Turn On…** and check what it sets up. In OmniWM 0.9.7, click **Install**, then **Turn On**.

The panel can't reach the helper, which runs pods-control, so its rows run the recipe's commands instead. While the recipe is on, noise control sits in the sound panel. Turn it off, and noise control is back on the bar within three minutes.

From a checkout of this repository, `just install` installs the recipe where Community would. After the first install and each change, choose **Review…** once in **Community** on `mullion-airpods` (your copy, not the catalog's **Mullion AirPods**). Don't also keep a copy of it in `~/.config/omniwm/init.luau`: the recipe and a copy can't both be on, since they declare the same commands.

### A shortcut

The recipe takes no shortcut, so it never clashes with yours. To switch between Noise Cancellation and Transparency with Hyper+Y (Mullion's Hyper is Control, Option, Command and Shift), add this to `init.luau`:

```lua
omniwm.keymap.set("Control+Option+Command+Shift+Y", function()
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

- The helper reads the AirPods mode every 10 seconds while AirPods are connected and shares it as the shell value `mullion.airpods`.
- The recipe announces its commands every minute as `mullion.airpodsCommands`; the panel shows the rows while that is under three minutes old.
- A row runs `mullion-airpods-<mode>` or `mullion-airpods-ca-<on|off>`, which sets it with pods-control and shares it as `mullion.airpodsSet`, so the tick moves at once. It targets the pair the helper last read, which the helper keeps in `~/Library/Caches/mullion/airpods-device`, so with two pairs connected the right one switches. The rows show only while that reading is of the pair that is the sound output. After you switch outputs, they come back once the helper has read the new pair, which it does at once.
- While AirPods are the output, clicking their row opens or closes the band, and a chevron shows which. While they aren't, the click switches to them, as before. The band starts closed and stays as you left it until you switch to another output or OmniWM restarts.
