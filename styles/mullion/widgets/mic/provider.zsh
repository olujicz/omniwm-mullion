#!/bin/zsh
# OmniShell provider for the Microphone component: mutes or unmutes the
# default input device through ./mic (CoreAudio, built from mic.swift on first
# start). State topic "mic": {muted, device, error}. Actions: refresh, toggle.
# Re-reads every POLL seconds so a mute from elsewhere shows up.
# Protocol: JSON Lines over stdin/stdout, built and parsed with macOS's jq.

setopt no_unset pipe_fail
typeset -F SECONDS

JQ=/usr/bin/jq
POLL=3
DIR=${0:A:h}
MIC=$DIR/mic
state='{}'

if [[ ! -x $MIC || $DIR/mic.swift -nt $MIC ]]; then
    /usr/bin/swiftc -O $DIR/mic.swift -o $MIC >/dev/null 2>&1
fi

# Run ./mic; always print one JSON object.
run_mic() {
    local out=
    [[ -x $MIC ]] && out=$("$MIC" "$@" 2>/dev/null)
    if ! $JQ -e 'type == "object"' <<<"$out" >/dev/null 2>&1; then
        out='{"error":"unavailable"}'
    fi
    print -r -- "$out"
}

emit() {
    state=$($JQ -c '{muted: (.muted // null), device: (.device // null), error: (.error // null)}' <<<"$1")
    $JQ -cn --argjson s "$state" '["state", "mic", $s]'
}

result() {
    $JQ -cn --arg id "$1" --argjson ok "$2" --argjson value "$3" '["result", $id, $ok, $value]'
}

handle() {
    local kind= id= name=
    {
        read -r kind
        read -r id
        read -r name
    } < <($JQ -r 'select(type == "array") | .[0], .[1], .[2]' <<<"$1" 2>/dev/null)
    [[ $kind == action ]] || return
    case $name in
        refresh) emit "$(run_mic get)" ;;
        toggle) emit "$(run_mic toggle)" ;;
        *)
            result "$id" false '"Unknown action"'
            return
            ;;
    esac
    if [[ $($JQ -r '.error // empty' <<<"$state") == "" ]]; then
        result "$id" true "$state"
    else
        result "$id" false "$($JQ -c '.error' <<<"$state")"
    fi
}

emit "$(run_mic get)"
while true; do
    local line=
    local started=$SECONDS
    if read -r -t $POLL line; then
        handle "$line"
    elif (( SECONDS - started < POLL - 0.5 )); then
        exit 0 # stdin closed: OmniShell stopped the provider
    else
        local before=$state
        local now
        now=$(run_mic get)
        [[ $($JQ -c '{muted: (.muted // null), device: (.device // null), error: (.error // null)}' <<<"$now") == $before ]] || emit "$now"
    fi
done
