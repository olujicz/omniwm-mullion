# OmniWM bugs to report

Bugs in OmniWM itself that Mullion works around or runs into, drafted as issues for [OmniNull/OmniWM](https://github.com/OmniNull/OmniWM/issues). Once one is filed, link it here and in [Known issues](known-issues.md).

Last checked on 30 December 2026 by reading the source of OmniWM `main` (3579748ba). Each entry's **Status** says whether it is filed or fixed.

## A style's component goes missing after its folder is replaced

- **Status:** not filed, and may be obsolete. Not seen since `just install` stopped replacing the folder. OmniWM 0.9.6 changed how it watches and loads style folders ([#1594](https://github.com/OmniNull/OmniWM/pull/1594) and follow-ups), but replacing the folder has not been retried since. Retest on a current build, then file it or drop it with `tools/heal.sh`.
- **Seen with:** OmniWM 0.9.0, a style installed in `~/.config/omniwm/shell/<style>/` with bar components (`widgets/<name>/component.luau`).
- **What happens:** an install script may move the style folder away and put a new copy in its place. OmniShell then now and then reports `No component named mic is installed`. The bar then shows a warning sign that opens the component's source.
- **Expected:** OmniShell rescans the folder and finds the component, as it does for ordinary widgets.
- **Workaround:** select another profile and then the style again (`omniwmctl shell profile default`, then `omniwmctl shell profile <style>`). Touching the files or selecting the same profile again does not help.
- **Effect on Mullion:** `just install` updates files in place instead of replacing the folder, and `tools/heal.sh` switches profiles when the error shows up anyway.

## A panel toggled while the bar is auto-hidden opens at the top right

- **Severity:** minor. Clicks aren't affected, since the bar has to show before a widget can be clicked. It takes a shortcut, a script or the command line to open a panel while the bar is hidden.
- **Status:** not filed. Still in 0.9.7 and on `main`: `togglePopout` falls back to `edgeAnchor(on:)` when the bar is hidden. #1592 does not cover it, since it only changes clicked toggles: `togglePopout` now tries the explicit anchor, the click's anchor and the widget's slot before the edge.
- **Seen with:** OmniWM 0.9.5 and canaries 20261214-0416 (6809f789b) and 20261216-0412 (6dcadf1ec), a bar on the left with `autoHide = true`, and `omniwmctl shell toggle clock` while the bar is hidden.
- **What happens:** the clock's panel opens in the top-right corner of the screen, away from the bar. Shown by the pointer first, the bar opens the same panel next to the clock, as it should.
- **Expected:** the panel opens next to the widget, where the bar shows. Either the bar shows for as long as the panel is open (it already stays up while a panel opened from it is open), or the panel opens at the bar's edge.
- **Likely cause:** `ShellWidgetHost.togglePopout(of:on:anchor:drawer:)` takes the widget's `surface.screenAnchor`, which is nil while the bar's window is hidden (`window.isVisible` is false). It then falls back to `edgeAnchor(on:)`, the top-right corner of the visible frame, whatever the bar's position.
- **Workaround:** none in a style. Show the bar first (pointer at the edge, or the reveal modifier), then press the shortcut.
- **Effect on Mullion:** with auto-hide on and the bar hidden, panel shortcuts (`shell toggle <widget>`) open their panels at the top right. Panels opened by a click are fine.

## Hover sticks to the old layout after a bar widget grows

- **Status:** not filed. Still on `main`: `apply` re-runs hover from the stored `pointer`.
- **Seen with:** OmniWM canary 20261216, a widget at the bar's far end that grows towards its start (Mullion's More chevron on a left bar).
- **What happens:** click a control that adds tiles before it. The widget's surface moves so the control stays under the pointer, but the tile that took the control's old place in the layout lights up as hovered, and the control's `onHover` ends, until the mouse moves.
- **Expected:** hover follows the real pointer after a render that moves or resizes the surface.
- **Likely cause:** `ShellWidgetSurface.pointer` is in surface coordinates and only changes on mouse events. After a render, `updateHover(into:reapply:)` and `reconcileInput()` hit-test that stale point against the new layout.
- **Proposed fix (not filed yet):** before `updateHover` and `reconcileInput` in `apply`, take the pointer again from the window (`mouseLocationOutsideOfEventStream` converted to the view) while it is inside.
- **Workaround:** the controls widget tracks the stale hover itself (`moreHeld` in `widgets/mullion-controls/init.luau`). After a click on More, the chevron ignores the stale end of its hover, and the other tiles go without hover until the pointer has left it. It goes once OmniWM hit-tests the real pointer.
- **Effect on Mullion:** right after a click on More, the other tiles don't light up until the pointer has left the chevron.

## Notification cards stack their buttons and repeat the sender

- **Status:** not filed. Still on `main` (`widgets/notifications/init.luau`).
- **Seen with:** OmniWM canary 20261211-0448 (e264a7037), the default style's notifications widget (`widgets/notifications/init.luau`), WhatsApp notifications.
- **What happens:** a card whose text is long enough to collapse shows "Show More" on one line and "Reply" on the next, each left-aligned. WhatsApp cards also show the sender twice: once in small grey text and again as the bold title.
- **Expected:** the buttons share one row, as in macOS Notification Center, and the sender shows once.
- **Likely cause:** `notification()` appends each button as its own row of the card. The sender is skipped only when it equals the title or subtitle exactly (the `seen` table), so a sender that differs by invisible characters, such as direction marks, shows again.
- **Workaround:** none in Mullion; the widget is OmniWM's own.
- **Effect on Mullion:** the notifications panel uses this widget, so its cards show both problems.

## Notifications can't be dismissed when macOS isn't in English

- **Status:** filed by another user as [#1641](https://github.com/OmniNull/OmniWM/issues/1641) (26 December 2026) and fixed on `main` ([#1643](https://github.com/OmniNull/OmniWM/pull/1643), with the maintainer's follow-up 49dd48d0), in canary 20261228-0414. Still in 0.9.7. Not reproduced here.
- **Seen with:** OmniWM 0.9.7 on macOS 27.3.1 in Norwegian, as reported there.
- **What happens:** the close button on a notification, and Clear All, do nothing. Notification Center opens and closes for a moment and the notification stays.
- **Expected:** the notification goes away in any language.
- **Cause:** OmniWM looks for Notification Center's actions by their English names (`Name:Close`, `Name:Clear All`, `Name:Show Details`), which macOS translates.
- **Workaround:** none in Mullion; the widget is OmniWM's own. Clear them in Notification Center.
- **Effect on Mullion:** the notifications panel uses this widget, so its close and clear buttons fail the same way.

## A style cannot tell that Increase Contrast is on

- **Status:** not filed. Still on `main`: only the tab rail, the top tab bar (new in 0.9.7), hover cards and the settings preview read the setting.
- **Seen with:** OmniWM 0.9.5 (build ecc0cf6de), macOS Accessibility > Display > Increase Contrast.
- **What happens:** OmniWM's own tab rail and hover cards draw stronger borders and fills when Increase Contrast is on (`TabRailGeometry.swift`, `TabRailHoverCard.swift`). A style has no way to read the setting: neither `ctx.data` nor `ctx.select` carries it, so a style's hairlines and translucent fills stay as faint as ever.
- **Expected:** the setting in `ctx.data` (for example `ctx.data.accessibility.increaseContrast`), redrawing widgets when it changes, as OmniWM already does for Reduce Motion and Reduce Transparency on its own side.
- **Workaround:** none.
- **Effect on Mullion:** the 16% separators (`glass.SEPARATOR`), inset hairlines and grey secondary symbols keep their low contrast for people who asked for more.

## A paused app still counts as playing in the volume mixer

- **Status:** not filed. Still on `main` (`AppVolumeMixer.swift` reads `kAudioProcessPropertyIsRunningOutput`).
- **Seen with:** OmniWM 0.9.5 (build ecc0cf6de), Spotifast paused from its own controls, in Mullion's Sound panel (`ctx.data.audioApps`).
- **What happens:** the paused app stays `playing = true`. At 100% volume it should drop out of the mixer, and Mullion would dim its icon and name; it stays listed at full strength instead.
- **Expected:** `playing` turns false while the app is paused.
- **Likely cause:** `AppAudioProcess.all()` (`AppVolumeMixer.swift`) reads `playing` from `kAudioProcessPropertyIsRunningOutput`. Players that keep their audio output open while paused stay "running". Now Playing already knows the app is paused (`ctx.data.media.playing`), so OmniWM could take that for the app whose bundle matches `media.bundle`.
- **Workaround:** `audio.model` (`lib/audio.luau`) dims the app Now Playing reports as paused (`media.bundle`). It keeps the row, since a browser with a paused video may still play sound from another tab. Other paused apps, which Now Playing does not show, still count as playing.
- **Effect on Mullion:** a paused app at 100% stays in the Sound panel's list (dimmed, if Now Playing shows it) instead of leaving it.

## Now Playing shows only one player, with no way to switch

- **Status:** not filed; a feature request. Still on `main`: the adapter reads only the player macOS picked.
- **Seen with:** OmniWM 0.9.5, macOS 27, Spotify and Spotifast open at the same time.
- **What happens:** `ctx.data.media` carries only the player macOS picked (the one that last played). With two or more players open, the Now Playing panel and the Live Activity tile cannot show or control the others.
- **Expected:** a list of open players in `ctx.data.media` and a command to pick the one the shell shows and controls, as Control Center shows one card per player.
- **What MediaRemote offers (tested on macOS 27, from a dylib loaded by `/usr/bin/perl` as OmniWM's adapter does):**
  - `MRMediaRemoteGetNowPlayingClients` lists every player (bundle id and pid through `MRNowPlayingClientGetBundleIdentifier` and `MRNowPlayingClientGetProcessIdentifier`).
  - `MRNowPlayingPlayerPathCreate(origin, client, nil)`, with `MRMediaRemoteGetLocalOrigin()`, gives a player path. `MRMediaRemoteGetNowPlayingInfoForPlayer` crashed on it; `MRNowPlayingRequest`'s `initWithPlayerPath:`, `requestNowPlayingInfoOnQueue:completion:` and `requestPlaybackStateOnQueue:completion:` read each player's info and state.
  - `MRMediaRemoteSendCommandToPlayer(command, options, playerPath, 0, queue, completion)` sends play and pause to that player only (completion error 0).
- **Proposed change:**
  - The adapter (`OmniWMNowPlaying.m`) lists the players and reports the chosen one's info, following macOS's pick until one is chosen.
  - `ctx.data.media.players` (app, bundle, title, playing) and a `media select <bundle>` command; play, pause, seek and the other `media` commands then go to the chosen player.
  - Mullion: a row of app icons above the cover in the Now Playing panel when more than one player is open; the Live Activity tile follows the choice.
- **Workaround:** in part. The recipe `mullion-players` reads Spotifast, Spotify and Music by name and lists those besides Now Playing in the panel, with pause and play ([Music behind a video or call](players.md)). Other players, and a choice of which one Now Playing shows, still need this change.
- **Effect on Mullion:** with two players open, the panel and tile show whichever macOS picked; switching means playing the other one in its own app.
- **Note:** Spotifast plays through the Spotify account, so Spotify and Spotifast mirror each other (same track, playing and pausing together). Separate players such as Music and a browser would switch independently.

## No way to change a shell program's approval except by rewriting settings.luau

- **Status:** not filed; a feature request. `main` has no approve command.
- **Seen with:** OmniWM 0.9.5, Mullion's `just install --approve` (`tools/approve.sh`), which carries an existing approval of the helper's `provider.zsh` forward to a changed copy.
- **What happens:** OmniWM offers no command to update an approval, so the script rewrites `settings.luau` itself: it reads the file, writes a copy with the one `sha256` replaced, and renames that over the original. It checks the file's inode and SHA-256 right before the rename and again right after it, but a decision OmniWM saves between that last check and the rename (a denial, say) is overwritten and lost. A shell script cannot close that window.
- **Expected:** a conditional write through OmniWM's own settings writer, for example `omniwmctl shell approve <folder> <program> --sha256 <new> --if-sha256 <old>`, which refuses when the entry is denied, missing or no longer holds `<old>`, and serializes with the Settings window's own saves.
- **Workaround:** the checks above, which leave only a window of a few milliseconds; a save just after the rename is detected and reported instead of overwritten.
- **Effect on Mullion:** a denial saved in OmniWM's Settings at the very moment `just install --approve` approves can be lost, and the helper then runs the new script.

## A bar widget cannot save its own options

- **Status:** not filed; a feature request, since the guards are deliberate. Unchanged on `main`.
- **Seen with:** OmniWM 0.9.5, canary 20261216 (6dcadf1ec) and `main` at a2ed53fe, read in the source.
- **What happens:** `omniwm.config.set` works only for the island's root widget, and only on its own options. A bar widget's call fails, so a style cannot offer its own settings page in place of OmniWM's.
- **Expected:** a widget can save the options it declares in its own `settings.luau` or `component.manifest.luau`, checked against that schema.
- **Cause:** deliberate guards, not a fault. `ShellWidgetPackage.swift` enables the API only when `source.isIslandRoot`, and `ShellWidgetHost+Configuration.swift` then requires `state.name == config.island?.root` ("Island configuration is not available"). OmniWM's settings window already saves any widget's options through `ShellConfigurationCoordinator.setWidgetValues`.
- **Workaround:** none for the options themselves. `omniwm.store` keeps a widget's own data across restarts, but those values would not show in OmniWM's settings or `shell.luau`, and each widget has its own store.
- **Effect on Mullion:** no settings page in Control Center; options are changed in OmniWM's settings or in `shell.luau`.

## A widget cannot tell that its popover is open

- **Status:** not filed; a feature request. `main` has no open state in `ctx` and no trigger.
- **Seen with:** OmniWM 0.9.5, a bar widget whose click is `ui.popout`, such as Mullion's Control Center.
- **What happens:** OmniWM tells a widget neither that its popover opened nor that it closed. A panel that should open on its first page, not where it was closed, has no event to reset on.
- **Expected:** the open state in `ctx` (for example `ctx.popoutOpen`), or a trigger when the popover opens and closes.
- **Workaround:** while the panel draws, it schedules a short timer to mark itself as drawn recently (`keepAlive` in `lib/mullion/control-center.luau`). A press on the bar button resets the page only when the panel hasn't drawn for longer than that. OmniShell's docs say drawing must not start service work such as timers, so this bends that rule.
- **Effect on Mullion:** Control Center runs one timer a second while it is open. The workaround goes once OmniWM reports the open state.

## A tooltip peeks out from behind a window preview

- **Status:** fix proposed in [#1682](https://github.com/OmniNull/OmniWM/pull/1682) (30 December 2026), open. Still on `main`: the tooltip and the hover preview are shown independently.
- **Seen with:** OmniWM canary a24175c17, Mullion's workspace bar with `hoverPreviewsEnabled = true`, hovering an app icon (18 December 2026).
- **What happens:** the window preview opens beside the bar, and the icon's tooltip (the app name) opens at the pointer as well. The preview covers most of it, so one or two letters ("G", "Re", "Ch") poke out from behind the card's left edge.
- **Expected:** no tooltip while the element shows a preview, since the preview already names the window.
- **Likely cause:** `ShellWidgetSurface.updateTooltip(at:)` (`Core/Shell/ShellWidgetSurface+Tooltip.swift`) shows the element's `help` whatever else is shown, and `WorkspaceBarManager.shellPreviewChanged` (`UI/WorkspaceBar/WorkspaceBarManager+HoverPreview.swift`) opens the preview without hiding it. The default workspaces widget puts `preview = true` and `help` on the same slot (`ShellDefault/widgets/workspaces/init.luau`, `windowIcon`).
- **Proposed fix (first idea; see #1682 for the actual change):** in `updateTooltip(at:)`, skip the tooltip when the element under the pointer has `preview` set and previews are enabled, so it never flashes up. Hiding it in `shellPreviewChanged` would also work, but only after it appears.
- **Workaround:** none in a style. `windowIcon`'s hook gets only the inner icon, not the slot that carries `help` and `preview`. Dropping `help` from Mullion's own mini icons let the workspace tile's "Focus workspace" tooltip show through instead. `hoverPreviewsEnabled = false` removes the clash by removing the previews.
- **Effect on Mullion:** hovering any app icon in the workspace bar shows a clipped tooltip fragment beside the preview.

## Edit Bar ignores a component's title, and a widget cannot set its icon or the order of its options

- **Status:** not filed. In canary 20261230-0413 (be2b84bb6) and on `main` (3579748ba).
- **Seen with:** the source of that canary, which added **Edit Bar**.
- **What happens:**
  - A widget's name comes from its folder's name, also for a component whose manifest has a `title`: without its `label`, Mullion's `mullion-privacy` reads "Mullion Privacy", not "Privacy Indicators".
  - A widget that is not a component gets a puzzle piece as its icon, unless OmniWM knows its folder's name. `settings.luau` allows only `options` and `capabilities`, so it cannot name one.
  - Options are listed by key in alphabetical order, so the Live Activity's CPU and disk levels come before the switch that turns the alerts on.
- **Expected:** the manifest's title, a `title` and `icon` in `settings.luau`, and a way to set the order of the options.
- **Cause:** `displayTitle(for:)` (`UI/ShellDesktopEditor+Edits.swift`) falls back to `ShellBarLayout.title(of:)` without looking at the descriptor, `BarEditor.icon(of:)` finds icons only for its own list and for components, and `BarWidgetPage` sorts `options.keys`.
- **Workaround:** for the names only: `displayTitle` uses a widget's `label` setting first, so Mullion's `shell.luau` sets one for each widget. Renaming option keys would put them in order, but lose what people saved under the old ones.
- **Effect on Mullion:** Live Activities, Wi-Fi, Battery & Sound, Hidden Icons, Power Menu and Column Map show a puzzle piece, and their options are in alphabetical order of their keys.

## Tooltips show behind panels when the bar's window level is Popup

- **Status:** fixed on `main` by [#1642](https://github.com/OmniNull/OmniWM/pull/1642) (1c1d0c04, with the maintainer's follow-up dcef6b37), in canary 20261228-0414. Still in 0.9.6 and 0.9.7.
- **Seen with:** OmniWM 0.9.6 (2c3d6eee6), `workspaceBar.windowLevel = "popup"`, hovering a row with `help` in an open panel, such as a device in Mullion's Bluetooth panel (20 December 2026).
- **What happens:** the tooltip opens behind the panel, so only its edge, or nothing, shows.
- **Expected:** a tooltip draws above the window it belongs to.
- **Likely cause:** `ShellTooltip` always uses `.popUpMenu` (`Core/Shell/ShellTooltip.swift:29`), while a popout opens one level above its anchor, at least `.popUpMenu` (`ShellPopout.level(above:)`, `Core/Shell/ShellPopout.swift:438`). With the bar at Popup, every panel is at `.popUpMenu + 1`, above every tooltip.
- **Fix (#1642):** the tooltip opens in front of the window that asked for it, at the same level and never below `.popUpMenu`. It also hides when its element opens a menu or its panel starts to close.
- **Workaround:** none needed on a build with the fix, which Mullion now requires. Mullion 0.13.1 and earlier set **Window Level** to **Status Bar** (`windowLevel = "status"`). That puts panels at `.popUpMenu`, level with the tooltip, which then draws on top (checked on 0.9.6). It lets the revealed macOS menu bar cover the bar's top edge while it shows.
- **Effect on Mullion:** every `help` tooltip inside a Mullion panel is hidden on OmniWM 0.9.6 and 0.9.7 when the bar is at Popup.

## A tile shown during a config reload can overlap its neighbour or stay blank

- **Status:** not filed. The likely cause of the overlap is still in the source of `main` (3579748ba). Not tried again on a build after 0.9.7.
- **Seen with:** OmniWM 0.9.7 (b55dc8779), a bar on the left, and a style reload in which hidden widgets (a 0 x 0 box) become visible. It is intermittent. The same tiles hidden and shown 30 times without a reload were always drawn correctly.
- **What happens:** one of two things, for one or more tiles.
  - The tile is drawn too high by its own height (45 pt), over the tile before it. It stayed there through three more reloads.
  - The tile's slot is there but nothing is drawn in it.
- **Expected:** the tile is drawn in its slot.
- **Likely cause of the overlap (from the source, not proven with a test):** `ShellWidgetSurface.apply` calls `resizeBar`, which moves the drawing by the size change, and `placeBarContent()` moves it back only while `isResizingBar` is set. A widget that was hidden has no slot, so its view enters the window at that moment, and `viewWillMove(toWindow:)` calls `endBarResize()`, which clears the flag without placing the content. Added in 52bd16da0.
- **Cause of the blank slot:** not known. It also happens when the tile's root has no `animate`, so it is not the same offset.
- **Workaround:** none in the style. Taking `animate` off the tile's root left blank slots in 3 of 17 reloads, against 1 of 9 without the change. Hiding and showing the tile again cleared the overlap.
- **Effect on Mullion:** after an install or a style reload, a tile that appears in that same reload can overlap its neighbour or be missing.

## Fixed upstream

- **A style could not tell a Retina display from a 1x one.** The bar context had no display scale, so Mullion guessed the hairline width from the bar's width. Reported in [#1606](https://github.com/OmniNull/OmniWM/issues/1606) and added as `bar.scale` in [#1612](https://github.com/OmniNull/OmniWM/pull/1612) (f8a2b437), in OmniWM 0.9.7. `glass.hairlineFor` reads it, and the width rule is gone.
- **A resizing bar slot drew its widget a frame late.** When a widget's capsule grew or shrank, the slot moved first and the widget drew a frame later, so its trailing end jumped. Reported in [#1600](https://github.com/OmniNull/OmniWM/pull/1600) and fixed by the maintainer in 52bd16da0, which anchors the widget in its own slot and routes clicks to where buttons are drawn during the animation. In OmniWM 0.9.6, so Mullion dropped the controls capsule's `holdStill` workaround.
- **`shell toggle` from a click ignored where the click was.** The panel opened at the target widget's own slot, not beside the element clicked. Fixed in [#1592](https://github.com/OmniNull/OmniWM/pull/1592) (44c9dbae, with the maintainer's follow-up 76df8d56), in OmniWM 0.9.6. The Live Activity's alerts now run `shell toggle system-stats`, so System Stats opens beside them. The controls pill still opens its panels as its own popout, since one widget holds them all.
- **`shell toggle` on a widget without a panel broke the widget.** It marked the widget as failed ("the widget does not define a popout function") until the profile was switched. Fixed in OmniWM a24175c1 ("Reject shell toggles before rendering a missing popout"): the toggle now fails and the widget keeps working. The fix came out of #1592 and is in OmniWM 0.9.6.
- **A shown tooltip kept its old text after the widget rendered again.** Hovering the volume and scrolling left the tooltip at the old percentage. Fixed in [#1595](https://github.com/OmniNull/OmniWM/pull/1595) (3adb73d2, with the maintainer's follow-up 7d43d29e): `refreshTooltip` shows the new `help` after each render. In OmniWM 0.9.6.
