# Known issues

These come from OmniWM itself, and are still there in 0.9.7. [OmniWM bugs to report](upstream-bugs.md) has the details.

- **Panels opened by a shortcut while the bar is auto-hidden** appear at the top right of the screen. Show the bar first, then press the shortcut.
- **Tooltips inside panels** open behind the panel when the bar's **Level** (**Window Level** in OmniWM 0.9.7) is **Popup**. Mullion sets **Status Bar**, so you see this only if your own settings say Popup. Fixed in OmniWM after 0.9.7 ([#1642](https://github.com/OmniNull/OmniWM/pull/1642)).
- **Notifications can't be dismissed or cleared** from the panel when macOS isn't in English ([OmniWM #1641](https://github.com/OmniNull/OmniWM/issues/1641)). Clear them in Notification Center. Fixed in OmniWM after 0.9.7.
- **Increase Contrast** has no effect on Mullion's separators, hairlines and grey symbols.
- **A paused app at 100% volume** can stay in the Sound panel's list.
- **Now Playing** shows only the player macOS picked. The recipe [Mullion Players](players.md) adds pause and play for Spotifast, Spotify and Music.
