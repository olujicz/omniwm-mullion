# UI Ideas & Apple Cross-Platform Polish

Design backlog for Mullion's vertical bar and popovers (recorded 2026-12-11), drawing on **iPhone Duo**, **watchOS**, **iOS/iPadOS 27**, **visionOS**, and **macOS 27 Golden Gate** Human Interface Guidelines.

## Baseline (already in Mullion)

- **iPhone Duo**: vertical floating Liquid Glass capsules (`styles/mullion/shell.luau`), center-lane Live Activity zone hidden at rest (`widgets/live`, `widgets/mic`), and inactive workspace vertical compression with surviving unread badges (`lib/mullion/workspace-hooks.luau`).
- **macOS 27 Golden Gate & UI Kit**: Over-glass sliders with morphing Liquid Glass drag lens (`lib/mullion/controls-ui.luau`), capsule switches, 24 pt menus with solid accent hover (`lib/mullion/glass.luau`), floating modular Control Center (`lib/mullion/control-center.luau`), hairline-divided popovers, and Dock focus dot.
- **watchOS / iOS Widgets**: circular battery rings in `lib/mullion/batteries-panel.luau`, rolling odometer clock digits in `lib/mullion/pills.luau`.

---

## 1. Apple Device UI Elements for the 36 pt Vertical Column

### watchOS Circular Complications & Gauges

- [x] **Closed circular battery gauge on the bar** (*HIG › Complications › Visual design*, *HIG › Gauges*)
  - **Where**: `styles/mullion/widgets/controls/init.luau` (`addBatteries`, `addVolume` for Bluetooth headphones).
  - **Idea**: Replace the stacked horizontal battery symbol + caption with a 28–30 pt closed circular ring (`ui.path` arc over `glass.emptyTrack`) carrying the percentage (SF Rounded) or `bolt.fill` inside. Matches the rings already in `batteries-panel.luau`, keeps the tile a compact 36×36 circle, and lets Bluetooth headphones wrap their icon inside a thin concentric battery ring without a stacked text caption.
- [x] **Open 270° circular gauges for Live Activity alerts** (*HIG › Complications › Circular*)
  - **Where**: `styles/mullion/widgets/live/init.luau` (`addAlerts` — CPU, thermal, disk, memory pressure).
  - **Idea**: Use an open circular gauge with the SF Symbol tucked into the bottom gap and the value centered inside the arc. Fits a single 36×36 orb and conveys proximity to 100% peripherally without reading 9–10 pt text.
- [x] **Circular gauge for optional Weather & Brightness widgets**
  - **Where**: `styles/mullion/lib/mullion/pills.luau` (`weatherBar`), `styles/mullion/widgets/brightness/init.luau`.
  - **Idea**: Weather uses a 36×36 watchOS open low→high temperature arc (`gauges.open` + `weather-panel.luau` temperature colors) with current temperature centered and condition symbol tucked into the bottom gap (falling back cleanly to glyph + temp if daily range is unavailable); Brightness uses a fixed 36×36 open/closed watchOS circular gauge on vertical bars.

### iPhone Duo & iOS 27 Limited-Width Live Activities

- [x] **Now Playing orb: radial progress ring** (*HIG › Live Activities › Limited width*)
  - **Where**: `styles/mullion/widgets/live/init.luau` (`addMedia`).
  - **Idea**: Add a thin 1.6 pt radial track-progress ring around the circular artwork. *(Tried an animated 3-bar waveform in the corner badge, reverted to the static `play.fill`/`pause.fill` glyph since continuous motion on the bar is distracting.)*
- [x] **Meeting countdown orb: draining ring & direct join affordance**
  - **Where**: `styles/mullion/widgets/live/init.luau` (`addAlerts` › `nextMeeting`).
  - **Idea**: Add a draining circular ring from `meetingMinutes` down to 0, switch the glyph to `video.fill` (green/accent) when a call link is joinable, and allow right-click to join directly.
- [~] **Status-tinted Live Activity keylines** *(tried and dropped after live screenshot review)*
  - **Where**: `styles/mullion/lib/mullion/glass.luau`, `styles/mullion/widgets/mic/component.luau`, `styles/mullion/widgets/live/init.luau`.
  - **Outcome**: Both outer borders on `NSGlassEffectView` (doubled specular rim) and inner 1 pt colored rings (`glass.statusRim`, which created a harsh concentric double-ring bullseye in Dark Mode) looked busier than the clean translucent tinted disc inside Liquid Glass. Dropped completely.
- [~] **Trailing capsule consolidation (`utilities`) when macOS menu bar auto-hides** *(tried and dropped after live config review)*
  - **Where**: `styles/mullion/shell.luau`, `styles/mullion/lib/mullion/pills.luau`.
  - **Outcome**: Consolidating `tray`, `control-center`, `notifications`, and `power` into a separate `utilities` widget broke custom `shell.luau` `trailing` overrides (hiding `power`, `control-center`, and `notifications` when `"utilities"` isn't listed), silently ignored users' existing `widgets.power`/`notifications`/`tray` settings, duplicated Power menu switches, and broke individual widget add/remove/reorder in Settings. Restored standalone auto-hiding `tray`, `control-center`, `notifications`, and `power` bar buttons.

### iOS/iPadOS Control Center & visionOS

- [x] **Transient scroll-HUD feedback on Volume & Brightness**
  - **Where**: `styles/mullion/widgets/controls/init.luau` (`addVolume`), `styles/mullion/widgets/brightness/init.luau`.
  - **Idea**: Briefly (~1.2 s after scroll, tracked via `ctx.state`) display an in-place perimeter ring fill or numeric percentage when scrolling Volume or Brightness, giving continuous level feedback beyond the speaker's 3 wave thresholds without opening a popover.
- [x] **Gliding selection lens in Control Center's segmented tab switcher**
  - **Where**: `styles/mullion/lib/mullion/control-center.luau` (tab switcher, lines 435–475).
  - **Idea**: Replace the snapping active tab fill with a single sliding `ui.box` lens behind the tabs (matching `slidingSelection` in `lib/mullion/workspace-hooks.luau`) for unified spring motion across bar and popovers.

---

## 2. Specific Improvements to the Current UI

- [x] **Fix sub-minimum hit targets in inactive 2×2 workspace mini-clusters** (*HIG › Foundations › Controls*)
  - **Where**: `styles/mullion/lib/mullion/workspace-hooks.luau` (`duoMiniCluster`, `miniIcon`).
  - **Issue**: In 3–4 app inactive clusters, each `miniIcon` is ~14–15 pt square (below macOS's 20×20 pt minimum hit target) and intercepts clicks meant for the workspace tile.
  - **Change**: Keep 1-app mini-icons interactive (24×20 pt), but treat 2×2 clusters as a single workspace tile (like iOS/iPadOS folder icons) — click switches to the workspace; right-click or a hover preview exposes full-size 24–28 pt window rows.

- [x] **Add scroll-edge / off-screen overflow cues to the workspace capsule** (*HIG › Liquid Glass › Scroll edge effects*, *Designing for iPhone Duo › Vertical controls*)
  - **Where**: `styles/mullion/lib/mullion/workspace-hooks.luau` (`wrapSelection`, when `contentLength + capsulePad > room`).
  - **Issue**: Scrolling turns on silently with no visual indicator that workspaces exist off-screen, hiding off-screen unread badges.
  - **Change**: Show subtle top/bottom fade cues or tiny overflow chevrons (tinted with the badge color when an off-screen workspace has an unread dot).

- [x] **Calm resting chrome in the System & Connectivity capsule** (*HIG › Liquid Glass › Color on glass*, *HIG › Toolbars › Actions*)
  - **Where**: `styles/mullion/lib/mullion/pills.luau` (`bluetoothIcon`), `styles/mullion/widgets/controls/init.luau` (`addConnectivityAndInput`).
  - **Issues**:
    - The solid `accent` blue dot on Bluetooth whenever any peripheral is connected competes with the active workspace lens (accent in chrome should stay reserved for active selection and primary actions).
    - The main keyboard layout chip (`US`) uses a filled oval (`foreground/0.12`) at rest while neighboring Bluetooth/Battery/Volume items are bare borderless glyphs.
  - **Change**: Use a quieter monochrome `foreground/0.85` connected indicator for Bluetooth (or brighter connected vs. dimmer idle rune), and render the main keyboard layout as a hairline keycap outline (like macOS's menu bar Input Source glyph) or bare rounded text, reserving the filled amber pill strictly for non-main (`away`) layouts.

- [x] **Keep Control Center Overview Wi-Fi / Bluetooth tiles inline** (*HIG › Design principles › Agency*)
  - **Where**: `styles/mullion/lib/mullion/control-center.luau` (`heroRow`).
  - **Issue**: Clicking the Wi-Fi or Bluetooth capsule jumps out to macOS System Settings (`"wifi settings"` / `"bluetooth settings"`).
  - **Change**: Stay inline — open the Wi-Fi / Bluetooth detail view (or toggle power on the circular icon disc if OmniWM exposes a toggle command), keeping System Settings on right-click or footer.

- [x] **Temperature-encoded range bars & current-temp dot in Weather popover** (*HIG › Gauges*)
  - **Where**: `styles/mullion/lib/mullion/weather-panel.luau` (daily rows, lines 127–132).
  - **Issue**: Every day's temperature range bar is flat `accent` blue with no current-temperature marker.
  - **Change**: Color range bars by temperature band (cool blue → mild green → warm amber → hot orange) and place a 4 pt white current-temperature dot on Today's bar.

- [x] **Verify & tighten Light Mode contrast on the active workspace lens** (*HIG › Liquid Glass › Color on glass*)
  - **Where**: `styles/mullion/lib/mullion/glass.luau` (`SIDEBAR_TINT`, `SIDEBAR_RIM`, `SIDEBAR_ACTIVE_SYMBOL`).
  - **Outcome**: Confirmed live in Light Mode over warm wallpaper that `accent` blue symbol over `accent/0.18` glass lost contrast compared to the dark charcoal inactive symbols. Switched `SIDEBAR_ACTIVE_SYMBOL.light` to `"foreground"` (matching Dark Mode) and strengthened `SIDEBAR_TINT.light` to `"accent/0.22"` + `SIDEBAR_RIM.light` to `"accent/0.40"`.

---

## Suggested Implementation Order

1. **Now Playing orb upgrade** — mini animated 3-bar waveform badge + optional radial track progress ring.
2. **System capsule cleanup + 2×2 workspace hit targets** — monochrome Bluetooth indicator, lighter main layout chip, unified click target for 2×2 inactive clusters.
3. **watchOS circular gauges** — Battery tile (and Bluetooth headphone ring), then Live Activity alert/meeting rings.
4. **Popover polish** — sliding lens in Control Center tabs, inline Wi-Fi/Bluetooth actions, Weather temperature range colors + Today dot, Light Mode lens contrast check.
5. **Overflow & consolidation** — workspace scroll-edge/unread-offscreen cues and auto-hidden menu bar utility grouping.

---

## 3. Post-Implementation Audit (2026-12-12)

Review of all UI-ideas commits merged to `main` (`1bb35a5`..`6984a2b`).

### Bugs / Issues to Fix

- [x] **Brightness scroll HUD height jitter** (`styles/mullion/widgets/brightness/init.luau`)
  - Upgraded vertical Brightness to a fixed 36×36 watchOS circular gauge (`gauges.open` with percentage + sun when `percent = true`, `gauges.closed` with sun when `percent = false`, swapping smoothly to the numeric ring on scroll with zero height jump; horizontal captioned rows keep steady width).
- [x] **Volume scroll HUD horizontal Bluetooth width jump & muted ambiguity** (`styles/mullion/widgets/controls/init.luau`)
  - Muting immediately clears/skips the HUD to show the muted speaker; horizontal captioned Bluetooth tiles keep their captioned width while displaying live volume percentage during scroll.
- [x] **Now Playing progress ring freezes when all `live` alerts are disabled** (`styles/mullion/widgets/live/init.luau`)
  - Added a playback-only 5 s `omniwm.after` tick (`syncMediaTick`) while a timed track is playing, cancelled immediately when paused or stopped.
- [x] **Restore `"power"` anchor & check `notifications` `native` setting** (`styles/mullion/shell.luau`, `styles/mullion/widgets/power/init.luau`, `styles/mullion/widgets/utilities/`)
  - Made `widgets/power/init.luau` a 1×1 anchor (matching `widgets/batteries`) and restored `"power"` in `shell.luau` so `"shell toggle power"` keeps working; added `nativeNotifications` option to `widgets/utilities/settings.luau`.
- [x] **Remove dead code in `pills.luau`** (`styles/mullion/lib/mullion/pills.luau`)
  - Removed unused `menuBarTile` and `pills.controlCenterBar`.

### Drop or Reconsider

- [x] **Live Activity dark-glass outer keylines** (`styles/mullion/lib/mullion/glass.luau`, `styles/mullion/widgets/mic/component.luau`, `styles/mullion/widgets/live/init.luau`)
  - Dropped outer borders on `NSGlassEffectView` capsules (`glass.statusKeyline` / `pills.pill` keyline param) so specular rims never double; moved a subtle 1 pt inner tile rim (`glass.statusRim`) strictly to privacy (`camera`/`mic`), critical (`error`) alerts, and live joinable calls, leaving `Keep Awake` / `Secure Input` / routine warnings calm.
- [x] **Evaluate `utilities` consolidation vs. per-widget bar editing** (`styles/mullion/widgets/utilities/init.luau`, `styles/mullion/shell.luau`)
  - Kept consolidated `utilities` capsule (cuts 6 auto-hidden trailing capsules down to 3 and saves ~60 pt), with `"power"` anchor restored, `nativeNotifications` option added, and dead code removed.

### Tweaks

- [x] **Tighten workspace overflow viewport height** (`styles/mullion/lib/mullion/workspace-hooks.luau`)
  - Removed fixed `viewport.h` + `ui.box{ grow = 1 }` so the glass capsule hugs visible tiles + cues tightly with `glass.SPRING` and zero dead gap above the bottom chevron.
- [x] **Smooth Weather range bar gradient** (`styles/mullion/lib/mullion/weather-panel.luau`)
  - Increased `RANGE_SLICES` from `5` to `12` for a smooth Apple Weather spectrum gradient.
- [x] **Control Center `overviewDetail` persistence** (`styles/mullion/lib/mullion/control-center.luau`)
  - Kept consistent with OmniWM's own `ctx.state.tab` persistence (clicking the Overview tab or the `<` Back button clears `overviewDetail`).

### Live Screenshot Verification Audit (2026-12-12)

Follow-up after installing to OmniWM and inspecting real Dark Mode, Light Mode, and popover screenshots:

- [x] **Weather popover nil-model crash** (`styles/mullion/lib/mullion/weather-panel.luau`)
  - Opening `weather` when `weather.model(ctx)` returned `nil` crashed at `m.place` and left a warning triangle (`⚠️`) in the bar. Added `if type(m) ~= "table" then return nil end` so `default/lib/weather.luau` falls back cleanly to its "Unavailable" notice.
- [x] **Drop `utilities` consolidation** (`styles/mullion/widgets/utilities/`, `styles/mullion/widgets/power/init.luau`, `styles/mullion/lib/notification-style.luau`, `styles/mullion/lib/mullion/pills.luau`, `styles/mullion/lib/look.luau`, `styles/mullion/shell.luau`)
  - Restored standalone auto-hiding `tray`, `control-center`, `notifications`, and `power` so custom `shell.luau` `trailing` lists and per-widget settings keep working.
- [x] **Drop `glass.statusRim` dark-mode inner ring** (`styles/mullion/lib/mullion/glass.luau`, `styles/mullion/widgets/mic/component.luau`, `styles/mullion/widgets/live/init.luau`)
  - Removed the 1 pt inner colored border on Dark Mode privacy/alert orbs after live comparison showed a concentric double-ring bullseye next to Light Mode's smooth glowing disc.
- [x] **Trim icon-only Battery & Bluetooth headphone rings to 26 pt** (`styles/mullion/lib/mullion/gauges.luau`, `styles/mullion/widgets/controls/init.luau`)
  - Added `gauges.compactRingSize` (26 pt on a 48 pt bar, 2.2 pt stroke) so icon-only closed battery rings align with the 26 pt `US` keycap and neighboring glyphs instead of looking oversized inside the `controls` capsule, while numeric rings (`showPercent = true`, Live Activity open gauges) stay 30 pt.
- [x] **Tighten Light Mode active workspace lens contrast** (`styles/mullion/lib/mullion/glass.luau`)
  - Switched `SIDEBAR_ACTIVE_SYMBOL.light` to `"foreground"` over `accent/0.22` glass + `accent/0.40` rim.
- [x] **Add watchOS circular temperature gauge to vertical Weather tile** (`styles/mullion/lib/mullion/pills.luau`)
  - Renders a 36×36 open temperature-colored arc when `temp`/`low`/`high` are available.
- [x] **Keep `"shell toggle"` working for menu-bar-hidden popout widgets** (`styles/mullion/lib/mullion/pills.luau`, `styles/mullion/lib/notification-style.luau`, `styles/mullion/widgets/power/init.luau`)
  - Return an invisible `1×1` anchor instead of `0×0` when `menubar.shows` hides `control-center`, `notifications`, `power`, or `clock`, so keyboard shortcuts (`shell toggle <name>`) always anchor and open the popover even while the macOS menu bar is visible.
- [x] **Fix `"ABC"` keycap badge truncation in Input Source menu & tighten polish** (`styles/mullion/widgets/controls/init.luau`, `styles/mullion/widgets/brightness/init.luau`, `styles/mullion/lib/mullion/workspace-hooks.luau`, `styles/mullion/lib/mullion/network-panels.luau`)
  - Widened the Input Source menu keycap badge from `24 pt` to `28 pt` (`9.5 pt` bold) so 3-letter codes like `ABC` never clip to `A...`; matched Brightness's icon-only closed ring to `gauges.compactRingSize`; inset `overflowCue`'s hover pill by `6 pt` on the cross axis to sit cleanly inside rounded capsule caps; removed duplicate `unavailable()` helper in `network-panels.luau`.

### Solid — Keep

- **watchOS circular gauges** for Battery, Bluetooth headphones, Live Activity alerts, and Meetings (`gauges.luau`, `controls/init.luau`, `live/init.luau`).
- **Calm System capsule chrome** — monochrome Bluetooth rune + macOS keycap outline on the main keyboard layout (`pills.luau`, `controls/init.luau`).
- **Unified 2×2 inactive workspace hit targets** (`workspace-hooks.luau`).
- **Control Center sliding tab lens & inline Wi-Fi / Bluetooth detail views** (`control-center.luau`, `network-panels.luau`).
- **Weather Today current-temp dot & temperature color scale** (`weather-panel.luau`, once `RANGE_SLICES` is bumped).
- **Now Playing static play/pause badge + radial progress ring** (`live/init.luau`, keeping the alerts-off tick note in mind).
- **Workspace overflow viewport & unread badge cues** (`workspace-nav.luau`, `workspace-hooks.luau`, once the bottom gap tweak is made).

---

## 4. Round 2 Ideas (2026-12-12)

Fresh audit of Mullion's popovers, sliders, Calendar, Media, Sound, System Stats, Columns, and Badges against macOS 27 Golden Gate / iPhone Duo / iOS 27 / watchOS HIG.

### Popovers & Controls

- [ ] **1. Control Center Overview: inline Battery drill-down & Now Playing mini-progress** (`styles/mullion/lib/mullion/control-center.luau`)
  - Drill inline from the Overview Battery capsule into Mullion's Batteries view (with `< Back`, keeping Settings on right-click) to match Wi-Fi and Bluetooth.
  - Add a slim 2.5 pt track-progress hairline inside the Overview Now Playing squircle (when duration is known) and make clicking the title/subtitle jump to the Media tab (or open the player).

- [x] **2. Live `%` readout while dragging Sound/Display sliders + scrub & glass thumb polish** (`styles/mullion/lib/mullion/controls-ui.luau`, `control-center.luau`, `media-panel.luau`)
  - While actively dragging a Sound or Display slider (`dragging == true`), swap the trailing max glyph (`speaker.wave.3.fill` / `sun.max`) in place for a tabular mono percentage (`"64%"`), crossfading back on release.
  - Brighten Now Playing's elapsed/remaining timestamps while scrubbing, and remove the manual `border` on the dragged `material = "glass"` thumb lens so it never doubles `NSGlassEffectView`'s specular rim.

- [x] **3. Calendar popover: live running-meeting progress & agenda `Join` buttons** (`styles/mullion/lib/calendar.luau`)
  - When `upcomingCard` is currently running (`"Now"`), show remaining time (`"Now · 18m left"`) and a slim elapsed-progress bar along the bottom of the card.
  - Surface a compact `video.fill` Join quick-action on an `agendaRow` that resolves `event.join`, from 30 minutes before it starts (same rule as the card).

- [ ] **4. Now Playing popover: Apple Music lyrics hierarchy & clickable title** (`styles/mullion/lib/mullion/media-panel.luau`)
  - Step the active synced lyric line to `13 pt` semibold `foreground`, recede already-sung past lines (`secondaryForeground/0.45`), and keep upcoming lines at `secondaryForeground/0.78`.
  - Make the title/subtitle block clickable to open the playing app.

- [ ] **5. Sound popover: collapsed AirPods mode subtitle & sharper app mixer** (`styles/mullion/lib/audio.luau`, `noise-control.luau`)
  - Show the active listening mode (`"Noise Cancellation"`, `"Transparency"`, etc.) as the AirPods row's `subtitle` while the drawer is collapsed.
  - Dim paused app names in the Applications mixer alongside their icons and show live `%` while dragging an app slider.

### Bar & Workspace Craft

- [ ] **6. Niri Column Map: focused-window segment highlight & scroll-to-cycle** (`styles/mullion/widgets/columns/init.luau`)
  - Accent only the focused window pane inside a stacked column (`"accent"`) and soften sibling panes (`"accent/0.35"`).
  - Add `onScroll` on the Column Map tile to cycle column focus without targeting 4–6 pt vertical bars.

- [x] **7. Semantic color fix on hidden-window (`Cmd+H`) badge** (`styles/mullion/lib/mullion/workspace-hooks.luau`)
  - Replace the red `"badge"` fill on `hiddenIndicator` when all windows of an app are hidden with a calm neutral disc (`"background/0.85"` + `"foreground"` `eye.slash.fill`), reserving red strictly for unread notifications (*HIG › Foundations › Color*).

### Data Clarity & Visual Consistency

- [x] **8. System Stats: Network sparkline peak label & Memory pressure bar tint** (`styles/mullion/lib/mullion/system-stats.luau`, `styles/mullion/widgets/system-stats/init.luau`)
  - Show a quiet `10 pt` tabular peak scale caption on the Network sparkline (`"1.4 MB/s"`) so low-traffic ripples aren't visually indistinguishable from peak spikes.
  - Tint the Memory progress bar from macOS `memory.pressure` (`warning` → amber, `critical` → red) instead of only raw `>= 90%`, matching the Live Activity memory alert orb.

- [ ] **9. Unify Batteries & Bluetooth device rings on `gauges.closed`** (`styles/mullion/lib/mullion/batteries-panel.luau`, `network-panels.luau`)
  - Switch `batteries-panel.luau` from OmniWM's default `stats.gauge` to Mullion's `gauges.closed` (rounded caps + Light-Mode-aware `glass.emptyTrack`) and match Bluetooth popover's battery indicator to the same circular gauge language.
