# Bar size per display

The bar is 48 pt wide by default, with 42 pt glass capsules and 36 × 36 pt inner circles. Everything on it scales with that width. The default suits Retina and non-Retina (1x) displays. For a slimmer bar, 44 pt (or 40 pt minimum) still fits.

Set the width per display in `~/.config/omniwm/shell/shell.luau`. The `id` must be a UUID, or OmniWM ignores the entry:

```lua
profiles = { mullion = { monitorBarOverrides = {
    -- id: uuidgen; monitorName and monitorDisplayUUID: omniwmctl query displays
    { id = "00000000-0000-4000-8000-000000000001", monitorName = "Example Display",
      monitorDisplayUUID = "00000000-0000-4000-8000-000000000002", height = 50 },
} } },
```

Hairlines (panel separators, capsule and selection rims, slider and toggle borders) are one pixel wide on every display, whatever the bar's width: 1 pt on a 1x display such as a 1080p monitor, 0.5 pt on Retina. Mullion reads the display's scale from OmniWM, which needs a build newer than 0.9.6.
