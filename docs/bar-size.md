# Bar size per display

The bar is 44 pt wide, and everything on it scales with that width. That suits Retina displays such as a MacBook's; on a non-Retina display such as a 1080p monitor, 48 pt reads better. For a slimmer bar on Retina, 40 pt still fits. Set the width per display in `~/.config/omniwm/shell/shell.luau`. The `id` must be a UUID, or OmniWM ignores the entry:

```lua
profiles = { mullion = { monitorBarOverrides = {
    -- id: uuidgen; monitorName and monitorDisplayUUID: omniwmctl query displays
    { id = "6C3A0A5B-0FF9-498E-8B84-CD94D52225F7", monitorName = "DELL S2723HC (1)",
      monitorDisplayUUID = "51875B87-0007-4258-BA55-20D445818FB2", height = 48 },
} } },
```

Mullion can't choose this width itself. OmniWM sets the bar's size from the settings before the style draws, and it doesn't tell styles a display's pixel density or Retina scale: the bar context has only the monitor's name and ID, and `system.displays` only its size and refresh rate. Automatic sizing would need OmniWM to pass the display's scale to styles, or to let a style set the bar width per display.

A bar 48 pt or wider also draws panel separators (action dividers and Power menu dividers) 1 pt tall instead of 0.5 pt. On a 1x display 0.5 pt is half a pixel, which blurs into a faint, broken line; on Retina it is one pixel, so narrower bars keep the finer hairline.
