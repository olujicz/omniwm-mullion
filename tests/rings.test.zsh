#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# One meaning per ring: a ring shows how much is left or done (battery, the
# meeting countdown, track progress), never a numeral. Lists every ring the
# style draws, as "file: function: builder", and compares the list with
# RINGS below; a new ring fails here until it is one of the three. Also
# fails when a ring can hold text again, or is drawn some other way.
# Run: zsh tests/rings.test.zsh

source ${0:A:h}/lib.zsh

# Every call of a ring builder outside gauges.luau, with the function it
# is called from.
found=$(cd $STYLE && for f in lib/**/*.luau widgets/**/*.luau; do
    [[ $f == lib/mullion/gauges.luau ]] && continue
    awk -v file=$f '
        /^[[:space:]]*--/ { next }
        match($0, /^[[:space:]]*(local[[:space:]]+)?function[[:space:]]+[A-Za-z_.:]+/) {
            fn = substr($0, RSTART, RLENGTH); sub(/^.*function[[:space:]]+/, "", fn)
        }
        {
            line = $0
            while (match(line, /gauges\.(closed|open|perimeterRing|valueRing|ringStack)\(/)) {
                call = substr(line, RSTART + 7, RLENGTH - 8)
                print file ": " fn ": " call
                line = substr(line, RSTART + RLENGTH)
            }
        }' $f
done | sort)

RINGS=(
    # Battery: how much charge is left.
    'lib/mullion/batteries-panel.luau: ring: closed'
    'widgets/mullion-controls/init.luau: batteryGaugeTile: closed'
    # The meeting countdown: how much time is left before it starts.
    'widgets/mullion-live/init.luau: addAlerts: closed'
    # Track progress around the Now Playing artwork.
    'widgets/mullion-live/init.luau: addMedia: perimeterRing'
)
check "ring call sites" "$found" "$(print -rl -- $RINGS | sort)"

# Only those tiles draw rings: each ring tile is called from its one place.
tiles=$(cd $STYLE && for f in lib/**/*.luau widgets/**/*.luau; do
    awk -v file=$f '
        /^[[:space:]]*--/ { next }
        match($0, /^[[:space:]]*(local[[:space:]]+)?function[[:space:]]+[A-Za-z_.:]+/) {
            fn = substr($0, RSTART, RLENGTH); sub(/^.*function[[:space:]]+/, "", fn); next
        }
        match($0, /batteryGaugeTile\(/) {
            print file ": " fn ": " substr($0, RSTART, RLENGTH - 1)
        }' $f
done | sort -u)
TILES=(
    'widgets/mullion-controls/init.luau: batteryTile: batteryGaugeTile'
)
check "ring tile callers" "$tiles" "$(print -rl -- $TILES | sort)"

# No ring is drawn another way: the gauges module goes by one name, its
# builders are only called, and its geometry stays inside it.
check "other ring drawing" "$(cd $STYLE && grep -rn -E 'gauges\.(ringStack|closedArc|perimeterArc|CLOSED_TRACK|PERIMETER_TRACK)|gauges\.(closed|perimeterRing)([^(]|$)|require\("[^"]*gauges"\)' --include='*.luau' lib widgets \
    | grep -v -E '^lib/mullion/gauges\.luau:|:[[:space:]]*local gauges = require\("[^"]*/gauges"\)$')" ""

# No ring holds text: the numeral and badge builders are gone, the gauges
# draw no text of their own, a ring's centre is a glyph (the meeting ring's
# may be its minutes, built by the caller), the ring tiles make no text,
# and the track-progress ring has no centre.
check "numeral builders" "$(cd $STYLE && grep -rn -E 'valueLabel|valueRing|badgeSymbol' --include='*.luau' lib widgets)" ""
check "text in gauges" "$(grep -n -E 'ui\.text|look\.text' $STYLE/lib/mullion/gauges.luau)" ""
body() { # file function: the function's lines, to its closing "end"
    awk -v fn=$2 '
        $0 ~ "function[[:space:]]+" fn "\\(" { on = 1 }
        on { print }
        on && /^end/ { exit }' $STYLE/$1
}
check "battery ring text" "$(body widgets/mullion-controls/init.luau batteryGaugeTile | grep -n -E 'ui\.text|look\.text|tostring|format|center = [^l]')" ""
ring() { # file function builder: the builder's call in the function, to its "})"
    body $1 $2 | awk -v call="gauges.$3(" 'index($0, call) { on = 1 } on { print } on && /}\)/ { exit }'
}
check "meeting ring text" "$(ring widgets/mullion-live/init.luau addAlerts closed | grep -n -E 'ui\.text|look\.text|tostring|format')" ""
check "battery ring centre" "$(body widgets/mullion-controls/init.luau batteryGaugeTile | grep -c 'center = look.barGlyph(')" 1
check "meeting ring centre" "$(ring widgets/mullion-live/init.luau addAlerts closed | grep -c 'center = center,')" 1
check "progress ring centre" "$(body widgets/mullion-live/init.luau addMedia | awk '/gauges\.perimeterRing\(/ { on = 1 } on { print } on && /}\)/ { exit }' | grep -c center)" 0

finish rings
