#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# OmniShell provider for the logitech component: reads the batteries of the
# Logitech devices OpenLogi (brew install --cask openlogi) sees, through its
# JSON API (openlogi api devices), every POLL seconds, and publishes them as
# the shell value "mullion.logitech" (omniwmctl shell set), which widgets read
# from ctx.data.vars; a component's provider state is not visible to them:
#   {"error": null | "not-installed" | "not-running", "devices": [{name, kind, level, charging}]}
# The OpenLogi app must be running: its agent owns the devices.
# Protocol: JSON Lines over stdin/stdout, built and parsed with macOS's jq.

setopt no_unset pipe_fail
typeset -F SECONDS

JQ=/usr/bin/jq
POLL=60
MISSING_POLL=60 # OpenLogi not installed or not running: look again now and then
TOOL_TIMEOUT=8
wait=$POLL
OUTPUT=$(mktemp -t mullion-logitech) || exit 1
trap 'rm -f $OUTPUT' EXIT
CTL=/Applications/OmniWM.app/Contents/MacOS/omniwmctl
[[ -x $CTL ]] || CTL=${commands[omniwmctl]:-omniwmctl}
KEY=mullion.logitech

# OpenLogi is optional and looked up again on every read while missing, so
# installing it later works without restarting OmniWM.
TOOL=
find_tool() {
    [[ -n $TOOL && -x $TOOL ]] && return
    TOOL=
    local candidate
    for candidate in /opt/homebrew/bin/openlogi /usr/local/bin/openlogi \
        /Applications/OpenLogi.app/Contents/MacOS/openlogi ${commands[openlogi]:-}; do
        if [[ -x $candidate ]]; then
            TOOL=$candidate
            return
        fi
    done
}

# Publish a reading for the widgets, and as the provider's state.
publish() {
    "$CTL" shell set $KEY "$1" >/dev/null 2>&1
    $JQ -cn --argjson v "$1" '["state", "devices", $v]'
}

refresh() {
    find_tool
    if [[ -z $TOOL ]]; then
        wait=$MISSING_POLL
        publish '{"error":"not-installed","devices":[]}'
        return
    fi
    "$TOOL" api devices >|$OUTPUT 2>/dev/null &
    local pid=$!
    { sleep $TOOL_TIMEOUT; kill $pid; } >/dev/null 2>&1 &
    local killer=$!
    wait $pid 2>/dev/null
    kill $killer 2>/dev/null
    # Online devices with a battery. Without a percentage, the coarse level
    # stands in for one.
    local reading
    reading=$($JQ -c 'if .ok == true then {error: null, devices: [.data.devices[]?
            | select(.online == true and .battery != null)
            | {name: (.name // "Logitech"), kind: (.kind // "other"),
               level: (.battery.percentage // ({full: 100, good: 60, low: 15, critical: 5}[.battery.level // ""])),
               charging: (.battery.status == "charging")}
            | select(.level != null)]}
        else {error: "not-running", devices: []} end' <$OUTPUT 2>/dev/null)
    [[ -n $reading ]] || reading='{"error":"not-running","devices":[]}'
    if [[ $($JQ -r '.error // empty' <<<"$reading") == not-running ]]; then
        wait=$MISSING_POLL
    else
        wait=$POLL
    fi
    publish "$reading"
}

refresh
while true; do
    local line=
    local started=$SECONDS
    if read -r -t $wait line; then
        refresh # no actions; any frame asks for a fresh reading
    elif (( SECONDS - started < wait - 0.5 )); then
        exit 0 # stdin closed: OmniShell stopped the provider
    else
        refresh
    fi
done
