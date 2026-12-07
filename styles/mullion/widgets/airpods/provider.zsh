#!/bin/zsh
# OmniShell provider for the AirPods component: runs pods-control
# (brew install raulgg/tap/pods-control) and reports the listening mode as the
# "mode" state topic. Re-reads every POLL seconds while AirPods are connected,
# IDLE_POLL seconds while they are not. Actions: refresh, set {mode}.
# Protocol: JSON Lines over stdin/stdout, built and parsed with macOS's jq.

setopt no_unset pipe_fail
typeset -F SECONDS

JQ=/usr/bin/jq
POLL=10
IDLE_POLL=30
wait=$POLL
state='{}'

TOOL=
for candidate in /opt/homebrew/bin/pods-control /usr/local/bin/pods-control; do
    if [[ -x $candidate ]]; then
        TOOL=$candidate
        break
    fi
done

# Run pods-control with --json; always print one JSON object.
run_tool() {
    if [[ -z $TOOL ]]; then
        print -r -- '{"result":"error","error":"not-installed"}'
        return
    fi
    local out
    out=$("$TOOL" "$@" --json 2>/dev/null)
    if ! $JQ -e 'type == "object"' <<<"$out" >/dev/null 2>&1; then
        out='{"result":"error","error":"bad-output"}'
    fi
    print -r -- "$out"
}

refresh() {
    local data
    data=$(run_tool listening-mode list)
    state=$($JQ -c '{device, mode: .listeningMode, modes: (.supportedListeningModes // []),
        error: (if .result == "ok" then null else .error end)}' <<<"$data")
    $JQ -cn --argjson s "$state" '["state", "mode", $s]'
    if [[ -z $($JQ -r '.error // empty' <<<"$state") ]]; then
        wait=$POLL
    else
        wait=$IDLE_POLL
    fi
}

# result <id> <true|false> <json value>
result() {
    $JQ -cn --arg id "$1" --argjson ok "$2" --argjson value "$3" '["result", $id, $ok, $value]'
}

text() {
    $JQ -cn --arg text "$1" '$text'
}

handle() {
    local kind= id= name= mode=
    {
        read -r kind
        read -r id
        read -r name
        read -r mode
    } < <($JQ -r 'select(type == "array") | .[0], .[1], .[2], ((.[3] | objects | .mode) // "")' <<<"$1" 2>/dev/null)
    [[ $kind == action ]] || return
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
