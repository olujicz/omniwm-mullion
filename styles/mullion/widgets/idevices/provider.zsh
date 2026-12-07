#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# OmniShell provider for the idevices component: reads the battery of every
# iPhone and iPad that libimobiledevice reaches (brew install
# libimobiledevice), over USB or Wi-Fi, and sends them as a "devices" event:
#   {"error": null | "not-installed", "devices": [{id, name, kind, level, charging}]}
# A device must have trusted this Mac once over USB; for Wi-Fi, also turn on
# "Show this iPhone when on Wi-Fi" in Finder. Re-reads every POLL seconds.
# Protocol: JSON Lines over stdin/stdout, built and parsed with macOS's jq.

setopt no_unset pipe_fail
typeset -F SECONDS

JQ=/usr/bin/jq
POLL=60
MISSING_POLL=60 # libimobiledevice not installed: only look for it now and then
TOOL_TIMEOUT=8
wait=$POLL
OUTPUT=$(mktemp -t mullion-idevices) || exit 1
trap 'rm -f $OUTPUT' EXIT
CTL=/Applications/OmniWM.app/Contents/MacOS/omniwmctl
[[ -x $CTL ]] || CTL=${commands[omniwmctl]:-omniwmctl}
KEY=mullion.idevices

# Publish a reading for the widgets, and as the provider's state.
publish() {
    "$CTL" shell set $KEY "$1" >/dev/null 2>&1
    $JQ -cn --argjson v "$1" '["state", "devices", $v]'
}

# libimobiledevice is optional and looked up again on every read while
# missing, so installing it later works without restarting OmniWM.
BIN=
find_tools() {
    [[ -n $BIN && -x $BIN/ideviceinfo ]] && return
    BIN=
    local dir
    for dir in /opt/homebrew/bin /usr/local/bin $HOME/.local/bin ${${commands[ideviceinfo]:-}:h}; do
        if [[ -x $dir/ideviceinfo && -x $dir/idevice_id ]]; then
            BIN=$dir
            return
        fi
    done
}

# Run a libimobiledevice tool; a run over TOOL_TIMEOUT seconds is stopped,
# so an iPhone that drops off Wi-Fi cannot stall the provider.
run() {
    "$BIN/$1" "${@:2}" >|$OUTPUT 2>/dev/null &
    local pid=$!
    { sleep $TOOL_TIMEOUT; kill $pid; } >/dev/null 2>&1 &
    local killer=$!
    wait $pid 2>/dev/null
    kill $killer 2>/dev/null
    print -r -- "$(<$OUTPUT)"
}

# One device as JSON, or nothing when it does not answer. $2: -n for Wi-Fi.
device() {
    local id=$1 net=$2
    local -a via=()
    [[ -n $net ]] && via=(-n)
    local battery=$(run ideviceinfo $via -u $id -q com.apple.mobile.battery)
    local level=${${(M)${(f)battery}:#BatteryCurrentCapacity: *}#*: }
    [[ $level == <-> ]] || return
    local charging=${${(M)${(f)battery}:#BatteryIsCharging: *}#*: }
    local name=$(run ideviceinfo $via -u $id -k DeviceName)
    local kind=$(run ideviceinfo $via -u $id -k DeviceClass)
    $JQ -cn --arg id $id --arg name "${name:-$kind}" --arg kind "$kind" --argjson level $level \
        --argjson charging $([[ $charging == true ]] && print true || print false) \
        '{id: $id, name: $name, kind: ($kind | ascii_downcase), level: $level, charging: $charging}'
}

refresh() {
    find_tools
    if [[ -z $BIN ]]; then
        wait=$MISSING_POLL
        publish '{"error":"not-installed","devices":[]}'
        return
    fi
    wait=$POLL
    local -A seen
    local -a found
    local id line
    # USB first: it answers faster and also works without Wi-Fi sync.
    for id in ${(f)"$(run idevice_id -l)"}; do
        [[ -n $id && -z ${seen[$id]:-} ]] || continue
        line=$(device $id '') && [[ -n $line ]] && { found+=$line; seen[$id]=1 }
    done
    for id in ${(f)"$(run idevice_id -n)"}; do
        [[ -n $id && -z ${seen[$id]:-} ]] || continue
        line=$(device $id -n) && [[ -n $line ]] && { found+=$line; seen[$id]=1 }
    done
    publish "$(print -rl -- $found | $JQ -cs '{error: null, devices: .}')"
}

refresh
while true; do
    local line=
    local started=$SECONDS
    if read -r -t $wait line; then
        # No actions; any frame just asks for a fresh reading.
        refresh
    elif (( SECONDS - started < wait - 0.5 )); then
        exit 0 # stdin closed: OmniShell stopped the provider
    else
        refresh
    fi
done
