# Set up with an AI agent

An AI agent that can edit files and run commands on your Mac can set up Mullion for you. Paste this prompt, with your own wishes at the end:

```text
Help me configure Mullion, a bar style for OmniWM. First read
https://raw.githubusercontent.com/olujicz/omniwm-mullion/main/docs/ai-setup.md
and follow it. Show me each change before you save it.

I want: the bar on the right, and symbols for my workspaces.
```

The rest of this page is for the agent.

## Before you change anything

1. Run `omniwmctl version`. Mullion needs OmniWM 0.9.7 or later.
2. Check that `~/.config/omniwm/shell/mullion/` exists. If it doesn't, ask the user to follow the [install steps](../README.md#install) in OmniWM first.
3. Read `~/.config/omniwm/shell/shell.luau`. Its `profile` names the profile in use, usually `mullion`.
4. Copy each file you will edit to a backup outside `~/.config/omniwm/`, and tell the user where it is.

## Which file to edit

| To change | Edit |
| --- | --- |
| Widgets, their options, the bar's edge, size and auto-hide | `~/.config/omniwm/shell/shell.luau` |
| Workspace symbols and shortcut hints | `~/.config/omniwm/shell/lib/mullion/workspaces.luau` (create it if it's missing) |
| Shortcuts for built-in actions, workspaces and app rules | `~/.config/omniwm/settings.luau` |
| Shortcuts that run a command or your own code | `~/.config/omniwm/init.luau` |

Don't edit `~/.config/omniwm/shell/mullion/` or `~/.config/omniwm/shell/default/`. Updates replace them.

Add to the tables already in a file, and keep everything else in it. In `shell.luau`, a `leading`, `center` or `trailing` list replaces Mullion's own list, so leave these out unless the user wants to choose the widgets. If you set `center`, keep `mullion-helper` in it, after `mullion-live`.

This puts the bar on the right and hides the date under the clock:

```lua
return {
    profile = "mullion",
    profiles = {
        mullion = {
            workspaceBar = { position = "right" },
            widgets = {
                clock = { date = false },
            },
        },
    },
}
```

## Where to look things up

Use only the keys these pages list, and don't guess others:

- [Options](options.md): every widget's options, workspace labels, the bar's edge and auto-hide
- [Bar size per display](bar-size.md)
- [Commands for shortcuts](shortcuts.md): commands that open panels, join a meeting or mute the microphone
- [Optional dependencies](optional-dependencies.md): batteries, AirPods, shortcut hints and monitor brightness
- [Known issues](known-issues.md): check here before you try to fix something

OmniWM's own settings are typed in `~/.config/omniwm/omniwm-config.d.luau`.

## Shortcuts

- Before you add a shortcut, look for its keys in both `settings.luau` and `init.luau`. If they are taken, ask the user which action keeps them.
- `settings.luau` can say `Hyper+C`. In `init.luau`, write out the modifiers from `hyperKeyModifiers` in `settings.luau`, such as `Control+Option+Command+C`.
- Mullion finds a scratchpad's hint only in `settings.luau`. For a shortcut in `init.luau`, add the hint yourself; see [Workspace labels](options.md#workspace-labels).

## Check your work

OmniWM loads a file as soon as you save it, so edit and check a copy first. A mistake in `settings.luau` makes OmniWM reject the whole file. It keeps the last good settings while it runs, but a restart then resets them to the defaults. Never restart OmniWM with a broken file.

1. Copy the whole folder, so the check finds the files it needs, and make your changes in the copy:

   ```sh
   check=$(mktemp -d) && cp -R ~/.config/omniwm "$check/" && echo "$check/omniwm"
   ```

2. If `luau-lsp` is installed, check a changed `settings.luau` or `init.luau` from the copied folder:

   ```sh
   luau-lsp analyze --flag:LuauSolverV2=true --definitions=omniwm-config.d.luau settings.luau
   ```

   It finds syntax errors and values of the wrong type, but can miss a misspelled option. In `shell.luau` and `workspaces.luau`, it finds only syntax errors. Compare the options with the pages above.

   Ignore `Unknown require` for a `./` path in `init.luau` if the file exists. `luau-lsp` looks one folder too high there, but OmniWM finds the file. Don't change the path to `@self/`: OmniWM rejects it in `init.luau`.
3. Copy only the files you changed back to `~/.config/omniwm/`. Wait a few seconds and look for errors:

   ```sh
   /usr/bin/log show --last 2m --style compact --predicate 'subsystem == "com.barut.OmniWM" AND (category == "config" OR category == "shell")'
   ```

4. Ask the user whether the bar looks right, or take a screenshot if they allow it. No errors in the log doesn't prove that the change shows.

If something broke, put the backup back.

## Leave to the user

Tell the user what to click for these, and don't work around them:

- Approving **Mullion helper** under **Settings > Permissions > Programs that come with widgets** (**Settings > Network & Permissions > Programs** in OmniWM 0.9.7). Never write an approval into `shellPermissions` in `settings.luau`.
- macOS permissions, such as Calendar, Full Disk Access and Input Monitoring.
- Installing Homebrew tools or apps, unless they agree to it first.
- Restarting OmniWM, which can move their windows.
