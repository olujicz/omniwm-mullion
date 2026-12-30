#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Draws the installed style's widgets and their panels to PNGs with
# omniwmctl shell render, without the bar or a screenshot (CONTRIBUTING.md,
# Pictures of the widgets). Exits 1 when a widget reports a mistake or fails
# to draw; one with nothing to show is only listed.
# usage: tools/render.sh [out-dir]
set -eu
tool=render
# shellcheck source=tools/lib.sh
. "$(dirname "$0")/lib.sh"

out=${1:-${TMPDIR:-/tmp}/mullion-widgets}
command -v omniwmctl >/dev/null || die "needs omniwmctl"
profile=$(active_profile) || die "OmniWM did not answer"
[ "$profile" = mullion ] || die "OmniWM is not running or shows another style; run omniwmctl shell profile mullion"
mkdir -p "$out"
out=$(cd "$out" && pwd)

failed=0 drawn=0 empty=

# draw <name> <widget> [--popout]: one picture, $out/<name>.png. The old one
# goes first, so what cannot be drawn now leaves no outdated picture behind.
draw() {
    name=$1 file=$out/$1.png widget=$2
    shift 2
    rm -f "$file"
    status=0
    said=$(ctl shell render "$widget" "$file" "$@" 2>&1) || status=$?
    if [ "$status" -eq 0 ]; then
        drawn=$((drawn + 1))
        # The size, then a line for each mistake or log line.
        said=$(printf '%s\n' "$said" | sed 1d)
        [ -n "$said" ] || return 0
    else
        case $said in
        *'draws nothing with the sample values.'*) empty="$empty $name" && return 0 ;;
        *'has no popout.'*) return 0 ;;
        esac
        [ "$status" -ne 124 ] || said="OmniWM did not answer in time"
    fi
    failed=1
    printf '%s\n' "$said" | sed "s/^/$name: /" >&2
}

# Mullion's own widgets, and OmniWM's that it puts on the bar in its look.
here=$(cd "$(dirname "$0")/.." && pwd)
for widget in $(ls "$here/styles/mullion/widgets") notifications scratchpads workspaces; do
    draw "$widget" "$widget"
    draw "$widget-panel" "$widget" --popout
done

echo "Drew $drawn pictures in $out"
[ -z "$empty" ] || echo "Nothing to show with sample data:$empty"
exit "$failed"
