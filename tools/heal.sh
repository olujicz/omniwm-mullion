#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# After an install: if OmniShell lost a component of the style while its
# files changed ("No component named ... is installed"), switch to the default
# profile and back, which rescans the components. Touching the files or
# selecting the same profile again does not. Does nothing without omniwmctl
# or when the style is not the active profile.
profile=${1:?usage: heal.sh <profile>}
command -v omniwmctl >/dev/null 2>&1 || exit 0
jq=/usr/bin/jq
[ -x "$jq" ] || jq=$(command -v jq) || exit 0

# omniwmctl, stopped after 5 seconds (SIGTERM, then SIGKILL a second later
# if it ignores that), so a wedged OmniWM cannot hang make install. Waits by
# polling, so no stray sleep is left behind when omniwmctl ends first.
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

# Read as JSON, so the check does not depend on how omniwmctl spaces it.
# Any "error" anywhere in the answer that names a missing component counts.
failed() {
    ctl query shell-widgets 2>/dev/null | "$jq" -e \
        'any(.. | objects | .error? | strings; startswith("No component named"))' >/dev/null 2>&1
}

# shellcheck disable=SC2016 # $p is a jq variable
ctl query shell-widgets 2>/dev/null | "$jq" -e --arg p "$profile" \
    '.result.payload.profile == $p' >/dev/null 2>&1 || exit 0
sleep 2 # let OmniShell pick up the changed files first
failed || exit 0
echo "OmniShell lost a component; reloading the $profile profile"
ctl shell profile default >/dev/null
sleep 1
ctl shell profile "$profile" >/dev/null
sleep 2
if failed; then
    echo "Still missing after the reload; see: omniwmctl query shell-widgets" >&2
    exit 1
fi
