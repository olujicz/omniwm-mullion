# Known issues

These come from OmniWM itself, seen with OmniWM 0.9.5 and 0.9.6. [OmniWM bugs to report](upstream-bugs.md) has the details.

- **Panels opened by a shortcut while the bar is auto-hidden** appear at the top right of the screen. Show the bar first, then press the shortcut.
- **Tooltips inside panels** open behind the panel when the bar's **Window Level** is **Popup**. Mullion sets **Status Bar**, so you see this only if your own settings say Popup.
- **Increase Contrast** has no effect on Mullion's separators, hairlines and grey symbols.
- **A paused app at 100% volume** can stay in the Sound panel's list.
- **Now Playing** shows only the player macOS picked. The recipe [Mullion Players](players.md) adds pause and play for Spotifast, Spotify and Music.
- **Rims and separators look blurry on a 1x (1080p) monitor** at the default bar width. Set that display's bar to 50 pt ([Bar size per display](bar-size.md)); [#1606](https://github.com/OmniNull/OmniWM/issues/1606) asks OmniWM for the display scale so this happens by itself.
