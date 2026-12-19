# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# The AirPods' noise control.
#
# AirPods noise control, for the orb the helper draws on the bar
# (lib/mullion/airpods.luau): sent as the provider's "mode" state and in the
# answers to its actions. pods-control (brew install raulgg/tap/pods-control) is read every
# AIRPODS_POLL seconds while AirPods are connected, only every
# AIRPODS_IDLE_POLL seconds while not (the helper sends airpods-refresh when
# AirPods connect or become the sound output, so they show at once, and
# they are read every AIRPODS_POLL seconds for a minute after), and every
# AIRPODS_MISSING_POLL seconds while it is not installed, in the background
# like the device readings:
#   {"device": name, "mode": id, "modes": [id], "error": null | "not-installed" | ...,
#    "conversationAwareness": "on" | "off" (when the AirPods report it), "at": seconds}
# Actions: airpods-refresh {device?} reads it now, airpods-set {mode, device?}
# switches the mode. The device name is remembered and passed on, which
# matters when more than one pair is connected. Turned off (no pods-control
# runs) when noise control is off in the options.
# Conversation Awareness takes a second pods-control run, so it is read
# only when the mode reading changed (another pair, mode or error), after
# an action, and when the reading is due to be sent again (below);
# otherwise the last value is kept in the reading.
# The same reading goes out as the shell value mullion.airpods for the
# sound panel (lib/mullion/noise-control.luau), which cannot read the
# provider's state. It is sent when it changes and at least every
# AIRPODS_REPUBLISH seconds while AirPods answer (a reading without them is
# sent again with each idle reading), and {"off": true} when the provider
# stops.
# The pair it was read from is also written to $CACHE/airpods-device, for
# the Flex recipe flex/mullion-airpods: its commands cannot read shell
# values, and without --device pods-control could set another pair.
#
# One of the parts provider.zsh loads (SOURCE_SHA256 there): run just pin
# after editing it.

AIRPODS_POLL=10
# While no AirPods answer: the orb asks for a reading (airpods-refresh) when
# AirPods become the sound output, so they show at once. For AIRPODS_SETTLE
# seconds after it asks, a failed reading is tried again every
# AIRPODS_POLL seconds, as a pair that just connected may not answer yet.
AIRPODS_IDLE_POLL=300
AIRPODS_SETTLE=60
airpods_settle_until=0
# How often the unchanged reading is sent to the sound panel again, so it
# never looks stale (it is dropped after AIRPODS_STALE in noise-control.luau).
AIRPODS_REPUBLISH=60
AIRPODS_MISSING_POLL=60 # only looks for the file, so installing it shows soon
AIRPODS_TIMEOUT=5
AIRPODS_DEVICE_FILE=$CACHE/airpods-device
airpods_device=

# ---- AirPods noise control (pods-control) ----

# Run pods-control with --json for the remembered pair and print what it
# printed, or a JSON error object when it is not installed. A run over
# AIRPODS_TIMEOUT seconds is stopped (see timed), so a hung Bluetooth query
# cannot stall the reading. Each run writes a file of its own (named by the
# process and the time) and removes it: a stopped background reading may
# still be ending its run while an action's begins, and a shared file would
# hand the action what the stopped run wrote last. pods-control is looked
# up on every run, so installing it later works without a restart.
pods_raw() {
    local pods
    if ! pods=$(find_tool pods-control); then
        print -r -- '{"result":"error","error":"not-installed"}'
        return
    fi
    local -a target=()
    [[ -n $airpods_device ]] && target=(--device "$airpods_device")
    local out=$JOBS/airpods.$sysparams[pid].${EPOCHREALTIME/./}.out
    TOOL_TIMEOUT=$AIRPODS_TIMEOUT timed $out "$pods" "${target[@]}" "$@" --json
    print -r -- "$(<$out)"
    rm -f $out
}

# pods_raw, but always one JSON object.
pods() {
    local out=$(pods_raw "$@")
    if ! $JQ -e 'type == "object"' <<<"$out" >/dev/null 2>&1; then
        out='{"result":"error","error":"bad-output"}'
    fi
    print -r -- "$out"
}

# The mode reading, from pods-control's listening-mode list. One jq both
# checks and reads it, as this runs every AIRPODS_IDLE_POLL seconds even
# without AirPods.
airpods_read() {
    local out
    out=$($JQ -c 'if type == "object" then
            {device, mode: .listeningMode, modes: (.supportedListeningModes // []),
             error: (if .result == "ok" then null else (.error // "failed") end)}
        else error("bad") end' <<<"$(pods_raw listening-mode list)" 2>/dev/null)
    [[ -n $out ]] || out='{"device":null,"mode":null,"modes":[],"error":"bad-output"}'
    # Conversation Awareness ("on" or "off") for the sound panel; "none"
    # when the AirPods answer without it, which airpods_apply leaves out.
    # Read when airpods_start asked for it (after an action, or when the
    # reading is due to be sent again, unless the AirPods said they have
    # none: nothing can have set it since), the mode reading changed or
    # there is no value to keep (the last read failed); otherwise the last
    # value is kept. This runs in a background job, so it sees those as
    # they were when the job started.
    if [[ $out == *'"error":null}' ]]; then
        local ca=$airpods_ca
        if [[ $airpods_ca_due == action || ( -n $airpods_ca_due && $ca != none ) \
            || $out != "$airpods_base" || -z $ca ]]; then
            ca=$($JQ -r 'objects | select(.result == "ok") | .conversationAwareness
                | if . == "on" or . == "off" then . else "none" end' \
                <<<"$(pods_raw conversation-awareness get)" 2>/dev/null)
        fi
        [[ -n $ca ]] && out=${out%\}},\"conversationAwareness\":\"$ca\"}
    fi
    print -r -- $out
}

# Start a reading in the background (see airpods_read), unless one is still
# running or its reading was not collected yet (job_busy). Conversation
# Awareness is read too when $1 is set (after an action) or when the
# reading is due to be sent again: then the reading sent on a timer never
# carries a value kept from before, which would undo what a Flex command
# set since.
airpods_ca_due=
airpods_start() {
    job_busy airpods && return
    airpods_ca_due=
    if [[ -n ${1:-} ]]; then
        airpods_ca_due=action
    elif (( SECONDS >= airpods_published_at + AIRPODS_REPUBLISH )); then
        airpods_ca_due=republish
    fi
    start_job airpods airpods_read
}

# Hand a mode reading ($1) to the component, and plan the next one: soon
# while AirPods answer, rarely while none are connected (the pill sends
# airpods-refresh when they connect), every AIRPODS_MISSING_POLL seconds
# while pods-control is missing. One jq.
# The reading is sent again on a timer only when it read Conversation
# Awareness anew (see airpods_start); the next one does, a pass later.
airpods_state='{}'
airpods_published=
airpods_published_at=0
# The last mode reading without Conversation Awareness, and its value
# ("none" when the AirPods do not report it), for airpods_read; the pair
# this run wrote to AIRPODS_DEVICE_FILE, and that file's inode.
airpods_base=
airpods_ca=
airpods_device_saved=
airpods_device_inode=
# Whether the last reading succeeded. One that fails right after counts as a
# hiccup: the next ones come every AIRPODS_POLL seconds again for a while.
airpods_answered=
airpods_apply() {
    local -a out
    out=("${(@f)$($JQ -r --argjson at $EPOCHSECONDS 'objects
        | (.conversationAwareness // "" | tostring) as $ca
        | if $ca == "none" then del(.conversationAwareness) else . end
        | (["state", "mode", .] | tojson), (.error // "" | tostring),
          (del(.at) | tojson), (. + {at: $at} | tojson),
          (del(.at, .conversationAwareness) | tojson), $ca,
          (.device // "" | tostring), tojson' \
        <<<"$1" 2>/dev/null)}")
    [[ ${out[1]:-} == '["state",'* ]] || return
    airpods_state=${out[8]:-$1}
    airpods_base=${out[5]:-}
    airpods_ca=${out[6]:-}
    print -r -- $out[1]
    if [[ ${out[3]:-} != "$airpods_published" ]] \
        || { [[ -n $airpods_ca_due ]] && (( SECONDS >= airpods_published_at + AIRPODS_REPUBLISH )) }; then
        publish mullion.airpods "${out[4]}" && airpods_published=${out[3]} airpods_published_at=$SECONDS
    fi
    airpods_save_device "${out[7]:-}"
    local wait
    case ${out[2]:-} in
        '') airpods_answered=1 wait=$AIRPODS_POLL ;;
        not-installed) airpods_answered= wait=$AIRPODS_MISSING_POLL ;;
        *)
            [[ -n $airpods_answered ]] && airpods_settle_until=$(( SECONDS + AIRPODS_SETTLE ))
            airpods_answered=
            (( SECONDS < airpods_settle_until )) && wait=$AIRPODS_POLL || wait=$AIRPODS_IDLE_POLL
            ;;
    esac
    next_airpods=$(( SECONDS + wait ))
}

# Write the pair the reading came from ($1, empty for none) to
# AIRPODS_DEVICE_FILE when the file does not already hold it, through a new
# private file renamed over the old one, so the Flex recipe never reads
# half a name. The file is compared, not what this run wrote last: a second
# provider instance (another bar) may have removed or changed it, and the
# next reading puts it right. With no pair the file goes when it is the one
# this run wrote (see airpods_drop_device); the recipe's commands then leave
# the choice to pods-control. A file another run left is not touched: it
# may be a live instance's, and the sound panel's rows follow the helper's
# reading, whose pair is written here first.
airpods_save_device() {
    if [[ -z $1 ]]; then
        airpods_drop_device
        return 0
    fi
    local saved=
    [[ -r $AIRPODS_DEVICE_FILE ]] && { saved=$(<$AIRPODS_DEVICE_FILE) } 2>/dev/null
    [[ $saved == "$1" ]] && return 0
    cache_dir || return 0
    local tmp
    local -a inode
    tmp=$(/usr/bin/mktemp $AIRPODS_DEVICE_FILE.XXXXXX 2>/dev/null) || return 0
    if print -rn -- "$1" >|$tmp 2>/dev/null && zstat -A inode +inode -- $tmp 2>/dev/null \
        && mv -f $tmp $AIRPODS_DEVICE_FILE 2>/dev/null; then
        airpods_device_saved=$1 airpods_device_inode=$inode[1]
    else
        rm -f $tmp
    fi
}

# Remove AIRPODS_DEVICE_FILE only while it is the file this run wrote: the
# same inode (a rename keeps it) and pair. Another instance may have
# written its own over it, the same pair too, and keeps that one.
airpods_drop_device() {
    [[ -n $airpods_device_inode ]] || return 0
    local saved=
    local -a inode
    zstat -A inode +inode -- $AIRPODS_DEVICE_FILE 2>/dev/null \
        && [[ $inode[1] == "$airpods_device_inode" ]] \
        && { saved=$(<$AIRPODS_DEVICE_FILE) } 2>/dev/null \
        && [[ $saved == "$airpods_device_saved" ]] \
        && rm -f $AIRPODS_DEVICE_FILE 2>/dev/null
    airpods_device_saved= airpods_device_inode=
    return 0
}

# An AirPods action ($1: id, $2: name, $3: mode, $4: device). A background
# reading still running is stopped first, so it cannot hand on an older mode
# after this one. Both answer at once with the last reading (after a set,
# with the new mode, also sent as the "mode" state and mullion.airpods, so
# the orb does not snap back until the next reading) and read the
# AirPods in the background, Conversation Awareness included, so the loop
# waits for at most one pods-control run (airpods-set's), not two or three.
airpods_action() {
    local id=$1 name=$2 mode=$3
    [[ -n $4 ]] && airpods_device=$4
    stop_job airpods
    case $name in
        airpods-refresh)
            airpods_settle_until=$(( SECONDS + AIRPODS_SETTLE ))
            result "$id" true "$airpods_state"
            airpods_start now
            ;;
        airpods-set)
            case $mode in
                off|transparency|adaptive|noise-cancellation) ;;
                *)
                    result "$id" false "$(text "Unknown mode: $mode")"
                    return
                    ;;
            esac
            # One jq: "ok", or "error " and pods-control's reason.
            local answer
            answer=$(pods listening-mode set "$mode" | $JQ -r \
                'if .result == "ok" then "ok" else "error " + (.error // "" | tostring) end' 2>/dev/null)
            if [[ $answer == ok ]]; then
                local changed
                changed=$($JQ -c --arg mode "$mode" 'objects | select(.mode | type == "string") | .mode = $mode' \
                    <<<"$airpods_state" 2>/dev/null)
                [[ $changed == '{'* ]] && airpods_apply "$changed"
                result "$id" true "$airpods_state"
            else
                answer=${answer#error}
                result "$id" false "$(text "${${answer# }:-Could not change the mode}")"
            fi
            airpods_start now
            ;;
    esac
}
