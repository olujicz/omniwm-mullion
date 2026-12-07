#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# OmniShell provider for the AirPods component: runs pods-control
# (brew install raulgg/tap/pods-control) and reports the listening mode as the
# "mode" state topic. Re-reads every POLL seconds while AirPods are connected
# and IDLE_POLL seconds while they are not, so new AirPods show their modes
# within a few seconds. Actions: refresh {device?}, set {mode, device?}; a
# device name is remembered and passed on, which matters when more than one
# compatible device is connected.
# Protocol: JSON Lines over stdin/stdout, built and parsed with macOS's jq.

setopt no_unset pipe_fail
typeset -F SECONDS
zmodload zsh/zselect

JQ=/usr/bin/jq
POLL=10
IDLE_POLL=5
MISSING_POLL=30 # pods-control not installed: only look for it now and then
TOOL_TIMEOUT=5
wait=$POLL
state='{}'
device=
OUTPUT=$(mktemp -t mullion-airpods) || exit 1
trap 'rm -f $OUTPUT' EXIT

# pods-control is optional: without it the AirPods pill still shows battery
# and volume, and the modes stay hidden. It is looked up again on every read
# while missing, so installing it later works without restarting OmniWM.
TOOL=
find_tool() {
    [[ -n $TOOL && -x $TOOL ]] && return
    TOOL=
    local candidate
    for candidate in /opt/homebrew/bin/pods-control /usr/local/bin/pods-control \
        $HOME/.local/bin/pods-control ${commands[pods-control]:-}; do
        if [[ -x $candidate ]]; then
            TOOL=$candidate
            return
        fi
    done
}

# Run pods-control with --json for the remembered device; always print one
# JSON object. A run that takes over TOOL_TIMEOUT seconds is stopped, so a
# hung Bluetooth query cannot stall the provider. Waits by polling instead
# of a sleeping watchdog, so no stray sleep is left behind.
run_tool() {
    find_tool
    if [[ -z $TOOL ]]; then
        print -r -- '{"result":"error","error":"not-installed"}'
        return
    fi
    local -a target=()
    [[ -n $device ]] && target=(--device "$device")
    "$TOOL" "${target[@]}" "$@" --json >|$OUTPUT 2>/dev/null &
    local pid=$! deadline=$(( SECONDS + TOOL_TIMEOUT ))
    while kill -0 $pid 2>/dev/null; do
        if (( SECONDS >= deadline )); then
            kill $pid 2>/dev/null
            break
        fi
        zselect -t 5
    done
    wait $pid 2>/dev/null
    local out=$(<$OUTPUT)
    if ! $JQ -e 'type == "object"' <<<"$out" >/dev/null 2>&1; then
        out='{"result":"error","error":"bad-output"}'
    fi
    print -r -- "$out"
}

refresh() {
    local data
    data=$(run_tool listening-mode list)
    state=$($JQ -c '{device, mode: .listeningMode, modes: (.supportedListeningModes // []),
        error: (if .result == "ok" then null else (.error // "failed") end)}' <<<"$data")
    $JQ -cn --argjson s "$state" '["state", "mode", $s]'
    case $($JQ -r '.error // empty' <<<"$state") in
        '') wait=$POLL ;;
        not-installed) wait=$MISSING_POLL ;;
        *) wait=$IDLE_POLL ;;
    esac
}

# result <id> <true|false> <json value>
result() {
    $JQ -cn --arg id "$1" --argjson ok "$2" --argjson value "$3" '["result", $id, $ok, $value]'
}

text() {
    $JQ -cn --arg text "$1" '$text'
}

handle() {
    local kind= id= name= mode= target=
    {
        read -r kind
        read -r id
        read -r name
        read -r mode
        read -r target
    } < <($JQ -r 'select(type == "array") | .[0], .[1], .[2],
        ((.[3] | objects | .mode | strings) // ""), ((.[3] | objects | .device | strings) // "")' <<<"$1" 2>/dev/null)
    [[ $kind == action ]] || return
    [[ -n $target ]] && device=$target
    case $name in
        refresh)
            refresh
            result "$id" true "$state"
            ;;
        set)
            case $mode in
                off|transparency|adaptive|noise-cancellation) ;;
                *)
                    result "$id" false "$(text "Unknown mode: $mode")"
                    return
                    ;;
            esac
            local data
            data=$(run_tool listening-mode set "$mode")
            refresh
            if [[ $($JQ -r '.result' <<<"$data") == ok ]]; then
                result "$id" true "$state"
            else
                result "$id" false "$(text "$($JQ -r '.error // "Could not change the mode"' <<<"$data")")"
            fi
            ;;
        *)
            result "$id" false "$(text "Unknown action: $name")"
            ;;
    esac
}

refresh
while true; do
    local line=
    local started=$SECONDS
    if read -r -t $wait line; then
        handle "$line"
    elif (( SECONDS - started < wait - 0.5 )); then
        exit 0 # stdin closed: OmniShell stopped the provider
    else
        refresh
    fi
done
