# shellcheck shell=sh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Sourced by tools/heal.sh, tools/install.sh and tools/switch.sh: ctl, omniwmctl stopped after
# 5 seconds (SIGTERM, then SIGKILL a second later if it ignores that), so a
# wedged OmniWM cannot hang an install. Waits by polling, so no stray sleep is
# left behind when omniwmctl ends first.
ctl() {
    omniwmctl "$@" &
    pid=$!
    left=50 # tenths of a second
    signal=TERM
    while kill -0 "$pid" 2>/dev/null; do
        if [ "$left" -le 0 ]; then
            kill -s "$signal" "$pid" 2>/dev/null
            [ "$signal" = KILL ] && break
            signal=KILL
            left=10
        fi
        sleep 0.1
        left=$((left - 1))
    done
    wait "$pid"
}
