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
# Apple Watches are read through their paired iPhone (kind "watch") with
# watch-battery.c, built here on first use when the Xcode Command Line Tools
# are installed; without them the panel lists no watch.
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
HERE=${0:A:h}
CACHE=$HOME/Library/Caches/mullion
HELPER=$CACHE/watch-battery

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

# Build the watch helper against the libimobiledevice found, again whenever
# its source changes. A failed build is tried once per provider run, so
# installing the Command Line Tools later works after OmniWM restarts.
HELPER_TRIED=
watch_helper() {
    local src=$HERE/watch-battery.c prefix=${BIN:h}
    [[ -x $HELPER && ! $src -nt $HELPER ]] && return 0
    [[ -z $HELPER_TRIED ]] || return 1
    HELPER_TRIED=1
    # Without the Command Line Tools, /usr/bin/clang would offer to install
    # them in a dialog: check first.
    xcode-select -p >/dev/null 2>&1 || return 1
    [[ -r $src && -r $prefix/include/libimobiledevice/companion_proxy.h ]] || return 1
    mkdir -p $CACHE || return 1
    /usr/bin/clang -O2 -I$prefix/include -L$prefix/lib -limobiledevice-1.0 -lplist-2.0 \
        -o $HELPER.new $src >/dev/null 2>&1 && mv -f $HELPER.new $HELPER && return 0
    rm -f $HELPER.new
    return 1
}

# Watches paired with one iPhone, as JSON lines. $2: -n for Wi-Fi.
watches() {
    local id=$1 net=$2 udid name level charging
    local -a via=()
    [[ -n $net ]] && via=(-n)
    local out=$(BIN=$CACHE run watch-battery $via $id)
    while IFS=$'\t' read -r udid name level charging; do
        [[ -n $udid && $level == <-> ]] || continue
        $JQ -cn --arg id $udid --arg name "$name" --argjson level $level \
            --argjson charging $([[ $charging == 1 ]] && print true || print false) \
            '{id: $id, name: $name, kind: "watch", level: $level, charging: $charging}'
    done <<<"$out"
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
    local id line paired=
    watch_helper && paired=1
    # USB first: it answers faster and also works without Wi-Fi sync.
    for id in ${(f)"$(run idevice_id -l)"}; do
        [[ -n $id && -z ${seen[$id]:-} ]] || continue
        line=$(device $id '') && [[ -n $line ]] && { found+=$line; seen[$id]=1 } || continue
        [[ -n $paired && $line == *'"kind":"iphone"'* ]] && found+=(${(f)"$(watches $id '')"})
    done
    for id in ${(f)"$(run idevice_id -n)"}; do
        [[ -n $id && -z ${seen[$id]:-} ]] || continue
        line=$(device $id -n) && [[ -n $line ]] && { found+=$line; seen[$id]=1 } || continue
        [[ -n $paired && $line == *'"kind":"iphone"'* ]] && found+=(${(f)"$(watches $id -n)"})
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
