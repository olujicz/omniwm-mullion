# OmniWM bugs to report

Bugs in OmniWM itself that Mullion works around or runs into, drafted as issues for [OmniNull/OmniWM](https://github.com/OmniNull/OmniWM/issues). Once one is filed, link it here and in [Known issues](known-issues.md).

## Microphone privacy state stays on after Chrome ends a call

- **Seen with:** OmniWM 0.9.0 (build 1e6894dba), Chrome, Google Meet.
- **What happens:** after a Meet call ends, even once the tab is closed, `ctx.data.privacy.microphone` stays true. Nothing is recording: macOS shows no orange dot, and Core Audio reports no process using an input.
- **Expected:** the value turns false when the last input user goes away.
- **Likely cause:** `PrivacyMonitor` updates the value only when Core Audio notifies a change. It seems to miss the notice when Chrome ends its audio process while it is still recording. Re-reading the state on a timer, or when a process that was recording exits, would catch it.
- **Workaround:** restart OmniWM.
- **Effect on Mullion:** the microphone capsule stays orange after the call.
- **Reported:** [#1485](https://github.com/OmniNull/OmniWM/issues/1485) on 2026-12-11, with the fix in pull request [#1486](https://github.com/OmniNull/OmniWM/pull/1486). It rereads the processes still marked as recording whenever the process list changes.

## A style's component goes missing after its folder is replaced

- **Seen with:** OmniWM 0.9.0, a style installed in `~/.config/omniwm/shell/<style>/` with bar components (`widgets/<name>/component.luau`).
- **What happens:** an install script may move the style folder away and put a new copy in its place. OmniShell then now and then reports `No component named mic is installed`. The bar then shows a warning sign that opens the component's source.
- **Expected:** OmniShell rescans the folder and finds the component, as it does for ordinary widgets.
- **Workaround:** select another profile and then the style again (`omniwmctl shell profile default`, then `omniwmctl shell profile <style>`). Touching the files or selecting the same profile again does not help.
- **Effect on Mullion:** `make install` updates files in place instead of replacing the folder, and `tools/heal.sh` switches profiles when the error shows up anyway.

## `shell toggle` from a click ignores where the click was

- **Seen with:** OmniWM 0.9.0 (build 1e6894dba), a bar widget whose button runs `onClick = "shell toggle <other widget>"`.
- **What happens:** the other widget's panel opens at that widget's own place in the bar, not next to the button clicked. With the other widget hidden (a 1 pt slot, as Mullion's controls pill uses), the panel appears away from the button.
- **Expected:** a toggle started by a click opens the panel next to the element clicked, as `onClick = ui.popout` does.
- **Likely cause:** `ShellWidgetHost.run(_:origin:for:)` handles `.toggle(widget)` with `toggle(widget, on: origin.monitor)`. It drops `origin.anchor`, which `runCommand` fills from the click. `togglePopout(of:on:anchor:)` already takes an explicit anchor, so passing `origin.anchor` through `toggle(_:on:)` would fix it.
- **Workaround:** open the panel as the clicking widget's own popout (`popout = true` with an `onClick` that names the panel in `ctx.state`).
- **Effect on Mullion:** the controls pill shows the batteries, volume and media panels as its own popout. System Stats still opens from its hidden slot above the pill, since its panel is OmniWM's own widget.

## A shown tooltip keeps its old text after the widget renders again

- **Seen with:** OmniWM 0.9.0 (build e264a7037), a bar element whose `help` reports a live value, such as Mullion's volume.
- **What happens:** hover the volume until its tooltip shows "Volume 40%", then scroll to change the volume. The icon updates, but the tooltip keeps saying 40% until the pointer leaves the element.
- **Expected:** the tooltip follows the element's `help`, as the icon does.
- **Likely cause:** `ShellWidgetSurface.updateTooltip(at:)` reads the help text once, when the pointer reaches the element, and only runs again when the pointer moves to another element. `apply` never looks at the tooltip after a render.
- **Fix (not filed yet):** local branch `fix/tooltip-follows-help` in the OmniWM checkout, uncommitted. It reads the text when the tooltip appears and, after each render, shows the new text if the element's help changed. The test `testAShownTooltipFollowsItsHelpAcrossRenders` covers it.
- **Effect on Mullion:** the volume tooltip shows a stale percentage while scrolling.
