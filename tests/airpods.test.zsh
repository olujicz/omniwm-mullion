#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Tests for AirPods noise control in the helper provider
# (styles/mullion/widgets/helper): its actions, mode checks, readings and
# timeouts, with a pods-control stand-in.
# Run: zsh tests/airpods.test.zsh. Needs /usr/bin/jq (macOS 15 and later).

setopt no_unset pipe_fail
ROOT=${0:A:h:h}
WORK=$(mktemp -d -t mullion-test) || exit 1
trap 'rm -rf $WORK' EXIT
failures=0

check() { # name got want
    if [[ $2 != $3 ]]; then
        (( failures++ ))
        print -r -- "FAIL $1: got [$2], want [$3]"
    fi
}

export HOME=$WORK/home
mkdir -p $HOME
OMNIWM_PROVIDER_OPTIONS='{}'
source $ROOT/styles/mullion/widgets/helper/provider.zsh
# Sourcing set its own EXIT trap; clean up both folders.
trap 'rm -rf $JOBS $WORK' EXIT
# Find no installed tools: a real mullion-helper on PATH would start a
# watch-hyper that never exits.
TOOL_DIRS=()
TOOL_USE_PATH=
check "on by default" "$airpods_enabled" "1"

# omniwmctl stand-in: records published shell values.
PUBLISHED=$WORK/published
print -r -- '#!/bin/sh
printf "%s\n" "$*" >> '${(qq)PUBLISHED} >|$WORK/omniwmctl
chmod +x $WORK/omniwmctl
CTL=$WORK/omniwmctl
: >|$PUBLISHED

# pods-control stand-in: records its arguments and answers like the tool.
CALLS=$WORK/calls
PODS=$WORK/pods-control
print -r -- '#!/bin/sh
printf "%s\n" "$*" >> '${(qq)CALLS}'
case "$*" in
    *"listening-mode list"*) echo "{\"result\":\"ok\",\"device\":\"Pods\",\"listeningMode\":\"adaptive\",\"supportedListeningModes\":[\"off\",\"adaptive\"]}" ;;
    *"conversation-awareness get"*) echo "{\"result\":\"ok\",\"device\":\"Pods\",\"conversationAwareness\":\"off\"}" ;;
    *"listening-mode set off"*) echo "{\"result\":\"ok\"}" ;;
    *"listening-mode set"*) echo "{\"result\":\"error\",\"error\":\"unsupported\"}" ;;
esac' >|$PODS
chmod +x $PODS

action() { # name args-json
    handle "$($JQ -cn --arg name $1 --argjson args "$2" '["action", "1", $name, $args]')"
}

STATE='{"device":"Pods","mode":"adaptive","modes":["off","adaptive"],"error":null,"conversationAwareness":"off"}'
# Not in $( ): the provider remembers the device between actions.
: >|$CALLS
action airpods-refresh '{"device":"Pods"}' >|$WORK/out
out=$(<$WORK/out)
check "refresh state" "$(head -1 <<<$out)" "[\"state\",\"mode\",$STATE]"
check "refresh result" "$(tail -1 <<<$out)" "[\"result\",\"1\",true,$STATE]"
check "shell value sent" "$(grep -c '^shell set mullion\.airpods ' $PUBLISHED)" "1"
check "shell value: mode" "$(grep '^shell set mullion\.airpods ' $PUBLISHED | grep -c '"mode"')" "1"
# The same reading again is not sent again within a minute.
action airpods-refresh '{"device":"Pods"}' >/dev/null
check "unchanged: not sent again" "$(grep -c '^shell set mullion\.airpods ' $PUBLISHED)" "1"
check "device passed on" "$(head -1 $CALLS)" "--device Pods listening-mode list --json"

check "set" "$(action airpods-set '{"mode":"off"}' | tail -1 | $JQ -c '.[2]')" "true"
check "device remembered" "$(grep -c -- '--device Pods listening-mode set off' $CALLS)" "1"
# The mode after a set is read in the background, not before the answer.
action airpods-set '{"mode":"off"}' >|$WORK/out
check "set: answered" "$(tail -1 $WORK/out | $JQ -c '.[2]')" "true"
check "set: read in the background" "$(job_running airpods || [[ -e $JOBS/airpods.json ]] && print yes)" "yes"
wait
check "set: reading handed on" "$(collect_jobs | grep -c '"state","mode"')" "1"
check "set fails" "$(action airpods-set '{"mode":"adaptive"}' | tail -1 | $JQ -c '.[2:]')" '[false,"unsupported"]'

: >|$CALLS
check "unknown mode" "$(action airpods-set '{"mode":"loud; rm -rf ~"}' | $JQ -c '.[2:]')" '[false,"Unknown mode: loud; rm -rf ~"]'
check "unknown mode not run" "$(wc -l <$CALLS | tr -d ' ')" "0"
check "not an action" "$(handle '["state", "x"]')" ""
check "not JSON" "$(handle 'nonsense')" ""

# Any other action reads everything again, AirPods included.
next_airpods=$(( SECONDS + 999 ))
out=$(action refresh '{}')
check "other action" "$(tail -1 <<<$out)" '["result","1",true,null]'
wait
collect_jobs >|$WORK/collected
check "other action reads AirPods" "$(grep -c '"state","mode"' $WORK/collected)" "1"

# Turned off in the options: no pods-control, and actions say so.
airpods_enabled=
: >|$CALLS
check "off: action" "$(action airpods-refresh '{}' | $JQ -c '.[2:]')" '[false,"Noise control is turned off"]'
next_airpods=0
refresh >/dev/null
wait
check "off: not run" "$(wc -l <$CALLS | tr -d ' ')" "0"
check "off by option" "$(OMNIWM_PROVIDER_OPTIONS='{"noiseControl":false}' zsh -c 'source "$1"; print -r -- ${airpods_enabled:-off}' zsh $ROOT/styles/mullion/widgets/helper/provider.zsh)" "off"
airpods_enabled=1

# Next reading: soon while no AirPods answer, later while they do.
airpods_apply '{"error":"no-device"}' >/dev/null
check "idle poll" "$(( next_airpods - SECONDS > 4 && next_airpods - SECONDS <= AIRPODS_IDLE_POLL ))" "1"
airpods_apply '{"error":"not-installed"}' >/dev/null
check "missing poll" "$(( next_airpods - SECONDS > AIRPODS_IDLE_POLL ))" "1"
airpods_apply 'nonsense' >/dev/null
check "bad reading ignored" "$airpods_state" '{"error":"not-installed"}'

# A missing tool and bad output each still give one JSON object.
find_pods() { PODS= }
check "not installed" "$(pods listening-mode list)" '{"result":"error","error":"not-installed"}'
PODS=/bin/echo
find_pods() { : }
check "bad output" "$(pods hello)" '{"result":"error","error":"bad-output"}'

# A tool that ignores SIGTERM is killed a second after the timeout.
print -r -- '#!/bin/zsh
trap "" TERM
exec sleep 30' >|$WORK/stubborn
chmod +x $WORK/stubborn
PODS=$WORK/stubborn
AIRPODS_TIMEOUT=1
typeset -F started=$SECONDS
pods >/dev/null
check "stubborn tool killed" "$(( SECONDS - started < 5 ))" "1"

if (( failures )); then
    print -r -- "airpods: $failures failed"
    exit 1
fi
print "airpods: ok"
