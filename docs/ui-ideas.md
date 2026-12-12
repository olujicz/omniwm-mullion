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
- [ ] **Circular gauge for optional Weather widget** *(Brightness circular gauge done)*
  - **Where**: `styles/mullion/lib/mullion/pills.luau` (`weatherBar`).
  - **Idea**: Weather gets a watchOS-style open low→high temperature arc with current temperature centered. *(Brightness now uses a fixed 36×36 open/closed watchOS circular gauge on vertical bars.)*

### iPhone Duo & iOS 27 Limited-Width Live Activities

- [x] **Now Playing orb: radial progress ring** (*HIG › Live Activities › Limited width*)
  - **Where**: `styles/mullion/widgets/live/init.luau` (`addMedia`).
  - **Idea**: Add a thin 1.6 pt radial track-progress ring around the circular artwork. *(Tried an animated 3-bar waveform in the corner badge, reverted to the static `play.fill`/`pause.fill` glyph since continuous motion on the bar is distracting.)*
- [x] **Meeting countdown orb: draining ring & direct join affordance**
  - **Where**: `styles/mullion/widgets/live/init.luau` (`addAlerts` › `nextMeeting`).
  - **Idea**: Add a draining circular ring from `meetingMinutes` down to 0, switch the glyph to `video.fill` (green/accent) when a call link is joinable, and allow right-click to join directly.
- [x] **Status-tinted Live Activity keylines** (*HIG › Live Activities › Choosing colors*)
  - **Where**: `styles/mullion/widgets/mic/component.luau`, `styles/mullion/widgets/live/init.luau`.
  - **Idea**: Add a crisp 1 pt status-tinted outer keyline on dark glass (green for camera, orange for mic, red for critical alerts) to sharpen separation from dark wallpapers.
- [x] **Trailing capsule consolidation / overflow when macOS menu bar auto-hides** (*HIG › Toolbars › Item groupings*, *Designing for iPhone Duo › Vertical controls*)
  - **Where**: `styles/mullion/shell.luau`, `styles/mullion/lib/mullion/pills.luau`.
  - **Idea**: HIG recommends aiming for at most 3 control groups and moving secondary items into an overflow menu (`ellipsis`). When the macOS menu bar hides, `trailing` can spawn 5–6 separate glass capsules (`tray`, `control-center`, `notifications`, `helper`, `controls`, `clock`, `power`). Consolidating menu-bar-fallback utilities into one calm utility capsule (or an overflow pill on shorter displays) preserves the bar's negative space.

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

- [ ] **Verify & tighten Light Mode contrast on the active workspace lens** (*HIG › Liquid Glass › Color on glass*)
  - **Where**: `styles/mullion/lib/mullion/glass.luau` (`SIDEBAR_TINT`, `SIDEBAR_ACTIVE_SYMBOL`).
  - **Issue**: In Light Mode, `accent` symbol over `accent/0.18` tinted glass can lose contrast over colorful/bright wallpapers.
  - **Change**: Test against bright and warm wallpapers; consider `foreground` symbol on an accent-rimmed lens or a deeper accent tone in Light Mode.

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
- [ ] **Control Center `overviewDetail` persistence** (`styles/mullion/lib/mullion/control-center.luau`)
  - Closing Control Center while drilled into Wi-Fi or Bluetooth leaves `overviewDetail` set on the next open (clicking Overview tab or Back clears it). Note whether to keep as-is or reset when desired.

### Solid — Keep

- **watchOS circular gauges** for Battery, Bluetooth headphones, Live Activity alerts, and Meetings (`gauges.luau`, `controls/init.luau`, `live/init.luau`).
- **Calm System capsule chrome** — monochrome Bluetooth rune + macOS keycap outline on the main keyboard layout (`pills.luau`, `controls/init.luau`).
- **Unified 2×2 inactive workspace hit targets** (`workspace-hooks.luau`).
- **Control Center sliding tab lens & inline Wi-Fi / Bluetooth detail views** (`control-center.luau`, `network-panels.luau`).
- **Weather Today current-temp dot & temperature color scale** (`weather-panel.luau`, once `RANGE_SLICES` is bumped).
- **Now Playing static play/pause badge + radial progress ring** (`live/init.luau`, keeping the alerts-off tick note in mind).
- **Workspace overflow viewport & unread badge cues** (`workspace-nav.luau`, `workspace-hooks.luau`, once the bottom gap tweak is made).
