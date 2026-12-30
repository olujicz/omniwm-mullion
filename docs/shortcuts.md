# Commands for shortcuts

Each command below does what a click on the bar does. Bind them to keys in OmniWM, or run them from a script.

```sh
omniwmctl shell trigger mullion-live join          # join the current meeting
omniwmctl shell trigger mullion-live media         # open or close Now Playing
omniwmctl shell trigger mullion-controls mic-mute  # mute or unmute the microphone
omniwmctl shell trigger mullion-controls more      # show or hide the tiles behind More
omniwmctl shell trigger mullion-controls volume    # open or close Sound
omniwmctl shell trigger mullion-controls wifi      # open or close Wi-Fi
omniwmctl shell trigger mullion-controls bluetooth # open or close Bluetooth
omniwmctl shell trigger mullion-controls batteries # open or close Batteries
omniwmctl shell trigger mullion-controls extras    # open or close Extras
omniwmctl shell toggle system-stats                # open or close System Stats
```

A panel's command opens it even while its tile is behind **More**.

`join` opens the same call link as the calendar's **Join** button, so it needs the [Mullion helper](optional-dependencies.md). A style opens links by itself only after you allow it (**Settings > Permissions > Opening links**, or **Settings > Network & Permissions > Opening Links** in OmniWM 0.9.7). It pauses only what plays in Now Playing, not music behind a video or call; see [Players](players.md).
