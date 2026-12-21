# shellcheck shell=sh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Sourced by the tools, after they set tool (their name, for messages).
#
# die: prints "<tool>: <message>" to stderr and exits 1.
die() {
    printf '%s: %s\n' "${tool:-mullion}" "$*" >&2
    exit 1
}

# now_stamp: the time now, for backup names. Called only by the tools that
# make backups, so the others never depend on date.
now_stamp() { date +%Y-%m-%d-%H%M%S; }

# unique_path <path>: <path>, or <path>-2, -3... when that is taken, as
# Community names its backups, so a second backup within the same second
# never lands inside the first.
unique_path() {
    unique=$1 unique_n=1
    while [ -e "$unique" ]; do
        unique_n=$((unique_n + 1))
        unique=$1-$unique_n
    done
    echo "$unique"
}

# ctl: omniwmctl stopped after
# 5 seconds (SIGTERM, then SIGKILL a second later if it ignores that), so a
# wedged OmniWM cannot hang an install; it then returns 124. Waits by polling,
# so no stray sleep is left behind when omniwmctl ends first. CTL_TENTHS
# shortens the wait for the tests.
ctl() {
    omniwmctl "$@" &
    pid=$!
    left=${CTL_TENTHS:-50} # tenths of a second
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
    ctl_status=0
    wait "$pid" || ctl_status=$?
    [ "$signal" = TERM ] || return 124
    return "$ctl_status"
}

# OmniWM's active style, or nothing when there is no OmniWM to ask. Fails
# when OmniWM is running but did not answer in time: its style is unknown.
active_profile() {
    command -v omniwmctl >/dev/null 2>&1 || return 0
    answer=$(ctl query shell-widgets 2>/dev/null) || {
        [ $? -ne 124 ] || return 1
        return 0
    }
    printf '%s\n' "$answer" | /usr/bin/jq -r '.result.payload.profile // empty' 2>/dev/null || true
}
