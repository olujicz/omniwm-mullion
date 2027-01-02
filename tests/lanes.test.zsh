#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# The hidden System Stats anchor is 1x1, so the bar gives it a lane gap on
# each side: between two tiles it leaves a 17 pt hole. It sits last in the
# centre lane, where nothing follows it. On a crowded bar Control Center
# outlasts the tiles that only repeat the menu bar, and the bar sits at the
# Popup level, where the macOS menu bar does not cover it. Every widget whose
# folder name says little has a name for Edit Bar.
# Run: zsh tests/lanes.test.zsh

source ${0:A:h}/lib.zsh
SHELL_LUAU=${0:A:h:h}/styles/mullion/shell.luau

lane() {
    awk -v lane=$1 '
        $0 ~ "^    " lane " = [{]" { inside = 1; next }
        inside && /^    [}]/ { exit }
        inside && match($0, /^        "[^"]+"/) { print substr($0, RSTART + 9, RLENGTH - 10) }
    ' $SHELL_LUAU
}

check "anchor last in centre" "$(lane center | tail -1)" "system-stats"
check "anchor not trailing" "$(lane trailing | grep -c '^system-stats$')" "0"

before() {
    local -a order=(${(f)"$(lane priority)"})
    (( order[(Ie)$1] && order[(Ie)$1] < order[(Ie)$2] )) && echo yes || echo no
}
for tile in omniwm notifications mullion-tray mullion-power; do
    check "Control Center outlasts $tile" "$(before control-center $tile)" yes
done
check "window level" "$(sed -n 's/^        windowLevel = "\(.*\)",$/\1/p' $SHELL_LUAU)" popup

# "label" in shell.luau is the name Edit Bar shows; docs/options.md uses it too.
for tile in mullion-privacy mullion-live mullion-controls mullion-tray mullion-columns mullion-power mullion-helper; do
    name=$(sed -n -E "s/^        \\[\"$tile\"\\] = \\{ label = \"([^\"]*)\".*/\\1/p" $SHELL_LUAU)
    check "$tile has a name" "${name:+yes}" yes
    check "options.md names $tile" "$(grep -ciF -- "$name" ${SHELL_LUAU:h:h:h}/docs/options.md | sed 's/^[1-9][0-9]*$/yes/')" yes
done

# Community refuses a widget whose name a style already uses, so Mullion's own
# are prefixed. The others replace OmniWM's widget of the same name.
for widget in $STYLE/widgets/*(/:t); do
    case $widget in
    mullion-* | clock | control-center | omniwm | system-stats) ;;
    *) fail "widgets/$widget: name it mullion-$widget" ;;
    esac
done

finish lanes
