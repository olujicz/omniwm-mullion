#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# The hidden System Stats anchor is 1x1, so the bar gives it a lane gap on
# each side: between two tiles it leaves a 17 pt hole. It sits last in the
# centre lane, where nothing follows it.
# Run: zsh tests/lanes.test.zsh

setopt no_unset pipe_fail
SHELL_LUAU=${0:A:h:h}/styles/mullion/shell.luau
source ${0:A:h}/lib.zsh

lane() {
    awk -v lane=$1 '
        $0 ~ "^    " lane " = [{]" { inside = 1; next }
        inside && /^    [}]/ { exit }
        inside && match($0, /^        "[^"]+"/) { print substr($0, RSTART + 9, RLENGTH - 10) }
    ' $SHELL_LUAU
}

check "anchor last in centre" "$(lane center | tail -1)" "system-stats"
check "anchor not trailing" "$(lane trailing | grep -c '^system-stats$')" "0"

finish lanes
