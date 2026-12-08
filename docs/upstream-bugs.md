# OmniWM bugs to report

Bugs in OmniWM itself that Mullion works around or runs into, drafted as issues for [OmniNull/OmniWM](https://github.com/OmniNull/OmniWM/issues). None is reported yet. Once one is filed, link it here and in [Known issues](known-issues.md).

## Microphone privacy state stays on after Chrome ends a call

- **Seen with:** OmniWM 0.9.0 (build 1e6894dba), Chrome, Google Meet.
- **What happens:** after a Meet call ends, even once the tab is closed, `ctx.data.privacy.microphone` stays true. Nothing is recording: macOS shows no orange dot, and Core Audio reports no process using an input.
- **Expected:** the value turns false when the last input user goes away.
- **Likely cause:** `PrivacyMonitor` updates the value only when Core Audio notifies a change, and seems to miss the notice when Chrome ends its audio process while it is still recording. Re-reading the state on a timer, or when a process that was recording exits, would catch it.
- **Workaround:** restart OmniWM.
- **Effect on Mullion:** the microphone capsule stays orange after the call.

## A style's component goes missing after its folder is replaced

- **Seen with:** OmniWM 0.9.0, a style installed in `~/.config/omniwm/shell/<style>/` with bar components (`widgets/<name>/component.luau`).
- **What happens:** when the style folder is moved away and a new copy is put in its place (as an install script does), OmniShell now and then reports `No component named mic is installed`. The bar then shows a warning sign that opens the component's source.
- **Expected:** OmniShell rescans the folder and finds the component, as it does for ordinary widgets.
- **Workaround:** select another profile and then the style again (`omniwmctl shell profile default`, then `omniwmctl shell profile <style>`). Touching the files or selecting the same profile again does not help.
- **Effect on Mullion:** `make install` updates files in place instead of replacing the folder, and `tools/heal.sh` switches profiles when the error shows up anyway.
