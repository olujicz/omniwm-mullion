#!/bin/sh
# shellcheck shell=sh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Takes the README and docs screenshots of the installed style
# (CONTRIBUTING.md, Screenshots).
# usage: tools/screenshots.sh [out-dir]
set -eu
tool=screenshots
# shellcheck source=tools/lib.sh
. "$(dirname "$0")/lib.sh"

out=${1:-${TMPDIR:-/tmp}/mullion-screenshots}
mkdir -p "$out"
here=$(cd "$(dirname "$0")" && pwd)
config=$(realpath "$HOME/.config/omniwm/shell/shell.luau")
# Every Community preview is W x H points, 2:1: the gallery fits each into a
# strip 160 points high, so a tall shot of the bar shrinks to a sliver.
W=800
H=400
APPS="com.apple.calculator" # only: Chess titles its window with your name, Font Book lists your languages
# The first two of these that are not running go on an inactive workspace,
# where only their icons show; a running one would switch to its own.
INACTIVE_APPS="com.apple.iCal com.apple.Maps com.apple.weather com.apple.Stickies"


grep -Eq '^[^-]*meetingCard *= *true' "$config" ||
    die "turn on 'Open the meeting card before calls' in the Live Activities options first"
command -v jq >/dev/null || die "needs jq"
command -v magick >/dev/null || die "needs ImageMagick (brew install imagemagick)"
ioreg -n Root -d1 -a | grep -A1 CGSSessionScreenIsLocked | grep -q true &&
    die "the screen is locked; unlock it first"
ctl ping >/dev/null || die "OmniWM doesn't answer omniwmctl"

displays=$(ctl query displays --format json)
main=$(printf '%s' "$displays" | jq -c '.result.payload.displays[] | select(.isMain)')
[ -n "$main" ] || die "no main display"
bar=$(printf '%s' "$main" | jq -c '.barFrames[0] // empty')
[ -n "$bar" ] || die "no Mullion bar on the main display"
screen_h=$(printf '%s' "$main" | jq '.frame.height')
bar_x=$(printf '%s' "$bar" | jq '.x - 0')
bar_w=$(printf '%s' "$bar" | jq '.width')
bar_h=$(printf '%s' "$bar" | jq '.height')
bar_top=$(printf '%s' "$bar" | jq --argjson sh "$screen_h" '$sh - .y - .height')
back_ws=$(printf '%s' "$main" | jq -r '.activeWorkspace.number')
display_id=$(printf '%s' "$main" | jq -r '.id')
empties=$(ctl query workspaces --format json | jq -r --arg d "$display_id" \
    '[.result.payload.workspaces[] | select(.display.id == $d and .counts.total == 0 and (.isVisible | not)) | .number] | .[0:2] | join(" ")')
empty_ws=${empties%% *}
inactive_ws=${empties#* }
[ -n "$empty_ws" ] && [ "$inactive_ws" != "$empties" ] || die "needs two empty workspaces on the main display"

was_dark=$(osascript -e 'tell application "System Events" to tell appearance preferences to get dark mode')
hide_widgets=$(defaults read com.apple.WindowManager StandardHideWidgets 2>/dev/null || echo unset)
create_desktop=$(defaults read com.apple.finder CreateDesktop 2>/dev/null || echo unset)
running=""
for app in $APPS; do
    [ "$(osascript -e "application id \"$app\" is running")" = true ] && running="$running $app"
done
inactive=""
count=0
for app in $INACTIVE_APPS; do
    [ "$count" -lt 2 ] || break
    [ "$(osascript -e "application id \"$app\" is running")" = true ] && continue
    inactive="$inactive $app"
    count=$((count + 1))
done
[ "$count" -eq 2 ] || die "needs two of these apps not running: $INACTIVE_APPS"
APPS="$APPS$inactive" # restore quits them: they were not running
video=${VIDEO:-}
if [ -n "$video" ]; then
    [ -f "$video" ] || die "VIDEO: no such file: $video"
    [ "$(osascript -e 'application id "com.apple.QuickTimePlayerX" is running')" = true ] &&
        die "VIDEO: quit QuickTime Player first"
    APPS="$APPS com.apple.QuickTimePlayerX"
fi
backup=$(mktemp -d) # private (0700): restore reads only from here
cp "$config" "$backup/shell.luau"

set_dark() {
    osascript -e "tell application \"System Events\" to tell appearance preferences to set dark mode to $1" >/dev/null
}

restore_default() { # domain key value-or-unset
    if [ "$3" = unset ]; then
        defaults delete "$1" "$2" 2>/dev/null || true
    else
        # defaults read prints a boolean as 1 or 0, which -bool refuses.
        case "$3" in 1) set -- "$1" "$2" true ;; 0) set -- "$1" "$2" false ;; esac
        defaults write "$1" "$2" -bool "$3"
    fi
}

restore() {
    set +e
    sh "$here/scenario.sh" clear >/dev/null 2>&1
    ctl shell unset mullion.demo >/dev/null 2>&1
    # Written over, not moved: a linked shell.luau stays a link.
    cat "$backup/shell.luau" >"$config" && rm -rf "$backup"
    restore_default com.apple.finder CreateDesktop "$create_desktop"
    restore_default com.apple.WindowManager StandardHideWidgets "$hide_widgets"
    killall Finder 2>/dev/null
    for app in $APPS; do
        case " $running " in *" $app "*) ;; *) osascript -e "quit app id \"$app\"" 2>/dev/null ;; esac
    done
    set_dark "$was_dark"
    ctl command switch-workspace "$back_ws" >/dev/null
    echo "Desktop restored."
}
trap restore EXIT
trap 'exit 130' INT TERM HUP

# Stage the neutral desktop.
defaults write com.apple.finder CreateDesktop -bool false
defaults write com.apple.WindowManager StandardHideWidgets -bool true
killall Finder 2>/dev/null || true
ctl command switch-workspace "$inactive_ws" >/dev/null
for app in $inactive; do
    open -b "$app"
done
if [ -n "$video" ]; then
    open -a "QuickTime Player" "$video"
    sleep 3
    osascript -e 'tell application "QuickTime Player" to tell document 1 to set muted to true' \
        -e 'tell application "QuickTime Player" to tell document 1 to play' >/dev/null
fi
sleep 3
ctl command switch-workspace "$empty_ws" >/dev/null
open -b com.apple.calculator
ctl shell set mullion.demo '{}' >/dev/null
sleep 3

# Windows on every workspace (OmniWM's Community window, say) would show in
# the previews beside the bar.
in_view=$(osascript -l JavaScript -e "ObjC.import('CoreGraphics');
    const all = ObjC.castRefToObject(\$.CGWindowListCopyWindowInfo(\$.kCGWindowListOptionOnScreenOnly | \$.kCGWindowListExcludeDesktopElements, 0));
    const names = [];
    for (let i = 0; i < all.count; i++) {
        const w = ObjC.deepUnwrap(all.objectAtIndex(i)), b = w.kCGWindowBounds;
        if (w.kCGWindowLayer === 0 && w.kCGWindowOwnerName !== 'Calculator'
            && b.X < $bar_x + $W && b.X + b.Width > $bar_x + $bar_w && b.Y < $bar_top + $bar_h && b.Y + b.Height > $bar_top)
            names.push(w.kCGWindowOwnerName + (w.kCGWindowName ? ' (' + w.kCGWindowName + ')' : ''));
    }
    names.join(', ')")
[ -z "$in_view" ] || die "close or move these windows, which would show beside the bar: $in_view"

# Each is cropped from a strip of the screen as tall as the bar, W points wide.
strips=$(mktemp -d)
strip() { # name
    screencapture -x -R"$bar_x,$bar_top,$W,$bar_h" "$strips/$1.png"
}
crop() { # name strip top [width height], in points
    px=$(magick identify -format %w "$strips/$2.png")
    s=$((px / W))
    magick "$strips/$2.png" -crop "$((${4:-$W} * s))x$((${5:-$H} * s))+0+$(($3 * s))" +repage "$out/$1.png"
}
# A panel open beside the bar, PW x PH points from `top` points below the
# bar's top, in Dark (true) or Light (false): name widget dark top. A widget
# of mullion-controls:<panel> opens that panel of the capsule's (mullion-controls/init.luau).
PH=660
PW=$((PH * 2 / 3)) # three side by side make 2:1
open_panel() { # widget: opens it, or closes it when open
    case $1 in
    mullion-controls:*) ctl shell trigger mullion-controls "${1#mullion-controls:}" >/dev/null ;;
    *) ctl shell toggle "$1" >/dev/null ;;
    esac
}
panel() {
    set_dark "$3"
    sleep 2
    open_panel "$2"
    sleep 2
    strip "panel-$1"
    open_panel "$2"
    crop "$1" "panel-$1" "$4" "$PW" "$PH"
    sleep 1
}

set_dark true
sleep 2
strip docked-dark
crop workspaces docked-dark 0 $((W * 3 / 4)) $((H * 3 / 4)) # closer: the top has little beside it
echo "$out/workspaces.png"
set_dark false
sleep 2
strip docked-light
set_dark true
sleep 2

TITLE="Team sync" sh "$here/scenario.sh" alert >/dev/null
sleep 2
strip meeting
crop meeting-card meeting $(((bar_h - H) / 2))
echo "$out/meeting-card.png"
sh "$here/scenario.sh" clear >/dev/null
ctl shell toggle mullion-live >/dev/null 2>&1 || true
sleep 1

# Control Center and System Stats in Dark, the calendar in Light, side by
# side; the calendar alone for docs/options.md too.
panel control-center control-center true $((bar_h - PH))
panel system-stats system-stats true $((bar_h - PH - 167))
panel calendar clock false $((bar_h - PH))
mv "$out/control-center.png" "$out/system-stats.png" "$strips/"
magick "$strips/control-center.png" "$strips/system-stats.png" "$out/calendar.png" +append "$out/panels.png"
echo "$out/panels.png"
echo "$out/calendar.png"

# The Batteries panel (docs/batteries.md) in Dark and Light side by side,
# with the battery's ring in the capsule beside it: only a Mac with a
# battery shows its own. The panel is short: each half of a W x H shot.
if pmset -g batt | grep -q InternalBattery; then
    PH_FULL=$PH
    PH=$H PW=$((W / 2))
    panel batteries-dark mullion-controls:batteries true $((bar_h - PH))
    panel batteries-light mullion-controls:batteries false $((bar_h - PH))
    PH=$PH_FULL PW=$((PH * 2 / 3))
    mv "$out/batteries-dark.png" "$out/batteries-light.png" "$strips/"
    magick "$strips/batteries-dark.png" "$strips/batteries-light.png" +append "$out/batteries.png"
    echo "$out/batteries.png"
else
    echo "No battery in this Mac: skipped batteries.png" >&2
fi
set_dark true
sleep 2

# Auto-hide, the bar's other mode (docs/options.md, Auto-hide), revealed by
# holding the pointer at the screen's edge in the bar's empty middle. The
# user's shell.luau runs inside the staged one, which adds the three settings
# to the table it returns; restore puts the original back.
{
    echo 'local config = (function()'
    cat "$backup/shell.luau"
    cat <<'LUAU'

end)()
config.profiles = config.profiles or {}
config.profiles.mullion = config.profiles.mullion or {}
local bar = config.profiles.mullion.workspaceBar or {}
config.profiles.mullion.workspaceBar = bar
bar.autoHide = true
bar.transparentBackground = false
bar.backgroundOpacity = 0.05
return config
LUAU
} >"$config"
sleep 2
osascript -l JavaScript -e "ObjC.import('CoreGraphics'); \$.CGEventPost(\$.kCGHIDEventTap,
    \$.CGEventCreateMouseEvent(null, \$.kCGEventMouseMoved, { x: $bar_x + 1, y: $bar_top + $bar_h / 2 }, 0))" >/dev/null
sleep 2
strip autohide-dark
set_dark false
sleep 2
strip autohide-light

# The bar's bottom in all four looks, side by side: docked and auto-hide, in
# Dark and Light.
for look in docked-dark docked-light autohide-dark autohide-light; do
    crop "bottom-$look" "$look" $((bar_h - H)) $((W / 4))
    mv "$out/bottom-$look.png" "$strips/"
done
magick "$strips/bottom-docked-dark.png" "$strips/bottom-docked-light.png" \
    "$strips/bottom-autohide-dark.png" "$strips/bottom-autohide-light.png" +append "$out/appearances.png"
echo "$out/appearances.png"
rm -rf "$strips"
