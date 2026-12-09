# Bar size per display

The bar is 48 pt wide by default (42 pt glass capsules with 36 × 36 pt inner circles), and everything on it scales with that width. That suits Retina displays. On a non-Retina display such as a 1080p monitor, use 50 pt. For a slimmer bar on Retina, 44 pt (or 40 pt minimum) still fits. Set the width per display in `~/.config/omniwm/shell/shell.luau`. The `id` must be a UUID, or OmniWM ignores the entry:

```lua
profiles = { mullion = { monitorBarOverrides = {
    -- id: uuidgen; monitorName and monitorDisplayUUID: omniwmctl query displays
    { id = "6C3A0A5B-0FF9-498E-8B84-CD94D52225F7", monitorName = "DELL S2723HC (1)",
      monitorDisplayUUID = "51875B87-0007-4258-BA55-20D445818FB2", height = 50 },
} } },
```

Mullion can't choose this width itself. OmniWM sets the bar's size from the settings before the style draws, and it doesn't tell styles a display's pixel density or Retina scale: the bar context has only the monitor's name and ID, and `system.displays` only its size and refresh rate. Automatic sizing would need OmniWM to pass the display's scale to styles, or to let a style set the bar width per display.

A bar 50 pt or wider draws its hairlines (panel separators, capsule and selection rims, slider and toggle borders) 1 pt wide; a narrower one, the 48 pt default included, draws them 0.5 pt. On a 1x display 0.5 pt is half a pixel, which blurs into a faint, broken line; on Retina it is one pixel. So set a bar on a 1x display to 50 pt or wider.
