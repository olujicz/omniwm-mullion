#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Tests for AirPods noise control in the helper provider
# (styles/mullion/widgets/mullion-helper): its actions, mode checks, readings and
# timeouts, with a pods-control stand-in.
# Run: zsh tests/airpods.test.zsh. Needs /usr/bin/jq (macOS 15 and later).

source ${0:A:h}/lib.zsh

export HOME=$WORK/home
mkdir -p $HOME
OMNIWM_PROVIDER_OPTIONS='{}'
source $ROOT/styles/mullion/widgets/mullion-helper/provider.zsh
# Sourcing set its own EXIT trap; clean up both folders.
trap 'rm -rf $JOBS $WORK' EXIT
# Find no installed tools: a real mullion-helper on PATH would start a
# watch-hyper that never exits.
TOOL_DIRS=()
check "on by default" "$airpods_enabled" "1"

# omniwmctl stand-in: records published shell values.
PUBLISHED=$WORK/published
fake_ctl $PUBLISHED
CTL=$WORK/omniwmctl
: >|$PUBLISHED

# pods-control stand-in: records its arguments and answers like the tool.
# Conversation Awareness fails while $CA_FAILS is there, and is not
# reported while $CA_NONE is. Found in TOOL_DIRS, as installed.
CALLS=$WORK/calls
CA_FAILS=$WORK/ca-fails
CA_NONE=$WORK/ca-none
mkdir -p $WORK/bin
TOOL_DIRS=($WORK/bin)
PODS=$WORK/bin/pods-control
print -r -- '#!/bin/sh
printf "%s\n" "$*" >> '${(qq)CALLS}'
case "$*" in
    *"conversation-awareness get"*) [ -e '${(qq)CA_FAILS}' ] && { echo "{\"result\":\"error\",\"error\":\"timeout\"}"; exit 0; }
        [ -e '${(qq)CA_NONE}' ] && { echo "{\"result\":\"ok\",\"device\":\"Pods\"}"; exit 0; } ;;
esac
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
# airpods-refresh answers at once with the last reading and reads the
# AirPods in the background.
: >|$CALLS
action airpods-refresh '{"device":"Pods"}' >|$WORK/out
out=$(<$WORK/out)
check "refresh: answered at once" "$out" '["result","1",true,{}]'
check "refresh: read in the background" "$(job_running airpods || { job_result airpods; [[ -e $REPLY ]] } && print yes)" "yes"
wait
collect_jobs >|$WORK/out
out=$(<$WORK/out)
check "refresh state" "$out" "[\"state\",\"mode\",$STATE]"
check "refresh: last reading" "$airpods_state" "$STATE"
check "shell value sent" "$(grep -c '^shell set mullion\.airpods ' $PUBLISHED)" "1"
check "shell value: mode" "$(grep '^shell set mullion\.airpods ' $PUBLISHED | grep -c '"mode"')" "1"
check "device passed on" "$(head -1 $CALLS)" "--device Pods listening-mode list --json"
check "device saved for the Flex recipe" "$(cat $AIRPODS_DEVICE_FILE)" "Pods"
# The same reading again is not sent again within a minute.
action airpods-refresh '{"device":"Pods"}' >/dev/null
wait
collect_jobs >/dev/null
check "unchanged: not sent again" "$(grep -c '^shell set mullion\.airpods ' $PUBLISHED)" "1"

# Conversation Awareness: read after an action, but a timed reading of the
# same mode keeps the last value instead of running pods-control again.
check "awareness: read after an action" "$(grep -c 'conversation-awareness get' $CALLS)" "2"
: >|$CALLS
next_airpods=0
refresh >/dev/null
wait
collect_jobs >|$WORK/out
check "awareness: kept" "$(grep -c 'conversation-awareness get' $CALLS)" "0"
check "awareness: still in the reading" "$airpods_state" "$STATE"
# Read again when the reading is due to be sent again.
airpods_published_at=$(( SECONDS - AIRPODS_REPUBLISH ))
next_airpods=0
refresh >/dev/null
wait
collect_jobs >/dev/null
check "awareness: read when sent again" "$(grep -c 'conversation-awareness get' $CALLS)" "1"
check "awareness: sent again" "$(grep -c '^shell set mullion\.airpods ' $PUBLISHED)" "2"
# And when the mode reading changed (here: another pair).
: >|$CALLS
airpods_base='{"device":"Other"}'
next_airpods=0
refresh >/dev/null
wait
collect_jobs >/dev/null
check "awareness: read for another reading" "$(grep -c 'conversation-awareness get' $CALLS)" "1"
# A failed read leaves no value to keep: the next reading reads it again.
: >|$CA_FAILS
airpods_base='{"device":"Other"}'
next_airpods=0
refresh >/dev/null
wait
collect_jobs >/dev/null
check "awareness: failed" "$airpods_ca" ""
rm -f $CA_FAILS
: >|$CALLS
next_airpods=0
refresh >/dev/null
wait
collect_jobs >/dev/null
check "awareness: read after a failure" "$(grep -c 'conversation-awareness get' $CALLS)" "1"
check "awareness: value after a failure" "$airpods_ca" "off"
# AirPods that do not report it: asked once, then not on every reading,
# and the reading leaves it out.
: >|$CA_NONE
: >|$CALLS
airpods_base='{"device":"Other"}'
next_airpods=0
refresh >/dev/null
wait
collect_jobs >/dev/null
check "awareness: not reported" "$airpods_ca" "none"
check "awareness: none left out" "$(grep -c conversationAwareness <<<$airpods_state)" "0"
next_airpods=0
refresh >/dev/null
wait
collect_jobs >/dev/null
check "awareness: not asked again" "$(grep -c 'conversation-awareness get' $CALLS)" "1"
check "awareness: none never sent" "$(grep -c '"none"' $PUBLISHED)" "0"
# Nor when the reading is sent again on the timer.
airpods_published_at=$(( SECONDS - AIRPODS_REPUBLISH ))
next_airpods=0
refresh >/dev/null
wait
collect_jobs >/dev/null
check "awareness: not asked when sent again" "$(grep -c 'conversation-awareness get' $CALLS)" "1"
rm -f $CA_NONE
# No pair: the saved one goes.
airpods_apply '{"device":null,"mode":null,"modes":[],"error":"no-device"}' >/dev/null
check "device file gone" "$([[ -e $AIRPODS_DEVICE_FILE ]] && print kept || print gone)" "gone"
# A pair file another run wrote is not this one's to remove, even at its
# first reading without a pair: it may be a live instance's.
mkdir -p ${AIRPODS_DEVICE_FILE:h}
print -rn -- Old >|$AIRPODS_DEVICE_FILE
zsh -c 'source "$1"; CTL=$2; airpods_apply "{\"device\":null,\"mode\":null,\"modes\":[],\"error\":\"no-device\"}"' \
    zsh $ROOT/styles/mullion/widgets/mullion-helper/provider.zsh $WORK/omniwmctl >/dev/null
check "another run's device file kept" "$(cat $AIRPODS_DEVICE_FILE 2>/dev/null)" "Old"
rm -f $AIRPODS_DEVICE_FILE
# Two instances share the file. One that removed it (stopping) or wrote
# another pair: the next reading of this one writes its pair again.
airpods_apply '{"device":"Pods","mode":"adaptive","modes":["adaptive"],"error":null}' >/dev/null
rm -f $AIRPODS_DEVICE_FILE
airpods_apply '{"device":"Pods","mode":"adaptive","modes":["adaptive"],"error":null}' >/dev/null
check "device file written again" "$(cat $AIRPODS_DEVICE_FILE 2>/dev/null)" "Pods"
# Stopping removes it only while it holds this instance's pair.
print -rn -- Other >|$AIRPODS_DEVICE_FILE
airpods_drop_device
check "other instance's file kept" "$(cat $AIRPODS_DEVICE_FILE 2>/dev/null)" "Other"
airpods_apply '{"device":"Pods","mode":"adaptive","modes":["adaptive"],"error":null}' >/dev/null
check "own pair written over" "$(cat $AIRPODS_DEVICE_FILE 2>/dev/null)" "Pods"
( stop ) >/dev/null
check "own file gone on stop" "$([[ -e $AIRPODS_DEVICE_FILE ]] && print kept || print gone)" "gone"
# Nor does a reading without a pair take another instance's file.
print -rn -- Other >|$AIRPODS_DEVICE_FILE
airpods_apply '{"device":null,"mode":null,"modes":[],"error":"no-device"}' >/dev/null
check "no pair: other's file kept" "$(cat $AIRPODS_DEVICE_FILE 2>/dev/null)" "Other"
# Even of the same pair: the other instance wrote its own file over this
# one's (renamed into place, as airpods_save_device does).
rm -f $AIRPODS_DEVICE_FILE
airpods_apply '{"device":"Pods","mode":"adaptive","modes":["adaptive"],"error":null}' >/dev/null
print -rn -- Pods >|$WORK/other-pair
mv -f $WORK/other-pair $AIRPODS_DEVICE_FILE
airpods_apply '{"device":null,"mode":null,"modes":[],"error":"no-device"}' >/dev/null
check "no pair: other's same pair kept" "$(cat $AIRPODS_DEVICE_FILE 2>/dev/null)" "Pods"
rm -f $AIRPODS_DEVICE_FILE
: >|$CALLS
action airpods-refresh '{"device":"Pods"}' >/dev/null
wait
collect_jobs >/dev/null

check "set" "$(action airpods-set '{"mode":"off"}' | tail -1 | $JQ -c '.[2]')" "true"
check "device remembered" "$(grep -c -- '--device Pods listening-mode set off' $CALLS)" "1"
# The mode after a set is read in the background, not before the answer.
action airpods-set '{"mode":"off"}' >|$WORK/out
check "set: answered" "$(tail -1 $WORK/out | $JQ -c '.[2]')" "true"
check "set: read in the background" "$(job_running airpods || { job_result airpods; [[ -e $REPLY ]] } && print yes)" "yes"
wait
check "set: reading handed on" "$(collect_jobs | grep -c '"state","mode"')" "1"
check "set fails" "$(action airpods-set '{"mode":"adaptive"}' | tail -1 | $JQ -c '.[2:]')" '[false,"unsupported"]'
# A set that worked answers with the new mode, and sends it as the "mode"
# state and mullion.airpods before the background reading, so the orb
# does not snap back to the old one meanwhile.
wait
collect_jobs >/dev/null
airpods_apply "$STATE" >/dev/null
: >|$PUBLISHED
action airpods-set '{"mode":"off"}' >|$WORK/out
check "set: new mode sent as state" "$(grep '"state","mode"' $WORK/out | $JQ -c '.[2].mode')" '"off"'
check "set: answered with the new mode" "$(tail -1 $WORK/out | $JQ -c '.[3].mode')" '"off"'
check "set: new mode published" "$(grep '^shell set mullion\.airpods ' $PUBLISHED | sed 's/^shell set mullion.airpods //' | $JQ -c '.mode')" '"off"'
check "set: rest of the reading kept" "$(tail -1 $WORK/out | $JQ -c '.[3] | {device, modes}')" '{"device":"Pods","modes":["off","adaptive"]}'
# A failed set leaves the mode as it was.
airpods_apply "$STATE" >/dev/null
action airpods-set '{"mode":"adaptive"}' >|$WORK/out
check "set fails: no new state" "$(grep -c '"state","mode"' $WORK/out)" "0"
check "set fails: mode kept" "$($JQ -c '.mode' <<<$airpods_state)" '"adaptive"'
wait
collect_jobs >/dev/null

: >|$CALLS
action airpods-set '{"mode":"off","device":" My Pods "}' >/dev/null
check "device: outer spaces kept" "$(grep -c -- '^--device  My Pods  listening-mode set off' $CALLS)" "1"
wait
collect_jobs >/dev/null

: >|$CALLS
check "unknown mode" "$(action airpods-set '{"mode":"loud; rm -rf ~"}' | $JQ -c '.[2:]')" '[false,"Unknown mode: loud; rm -rf ~"]'
check "unknown mode not run" "$(wc -l <$CALLS | tr -d ' ')" "0"
check "not an action" "$(handle '["state", "x"]')" ""
check "not JSON" "$(handle 'nonsense')" ""

# Any other action is refused: the orb sends only these two.
check "other action" "$(action refresh '{}')" '["result","1",false,"Unknown action: refresh"]'

# Turned off in the options: no pods-control, and actions say so.
airpods_enabled=
: >|$CALLS
check "off: action" "$(action airpods-refresh '{}' | $JQ -c '.[2:]')" '[false,"Noise control is turned off"]'
next_airpods=0
refresh >/dev/null
wait
check "off: not run" "$(wc -l <$CALLS | tr -d ' ')" "0"
check "off by option" "$(OMNIWM_PROVIDER_OPTIONS='{"noiseControl":false}' zsh -c 'source "$1"; print -r -- ${airpods_enabled:-off}' zsh $ROOT/styles/mullion/widgets/mullion-helper/provider.zsh)" "off"
airpods_enabled=1

# Next reading: soon after one that fails once (a Bluetooth hiccup), later
# when they keep failing.
airpods_settle_until=0
airpods_apply "$STATE" >/dev/null
airpods_apply '{"error":"no-device"}' >/dev/null
check "hiccup: read again soon" "$(( next_airpods - SECONDS <= AIRPODS_POLL ))" "1"
airpods_settle_until=0
airpods_apply '{"error":"no-device"}' >/dev/null
check "idle poll" "$(( next_airpods - SECONDS > 4 && next_airpods - SECONDS <= AIRPODS_IDLE_POLL ))" "1"
# Just after the orb asked (AirPods became the output), a failed reading is
# tried again soon: the pair may not answer yet.
airpods_settle_until=$(( SECONDS + AIRPODS_SETTLE ))
airpods_apply '{"error":"no-device"}' >/dev/null
check "settling poll" "$(( next_airpods - SECONDS <= AIRPODS_POLL ))" "1"
airpods_settle_until=0
airpods_apply '{"error":"not-installed"}' >/dev/null
# Installed a moment ago: found within a minute.
check "missing poll" "$(( next_airpods - SECONDS <= 60 ))" "1"
airpods_apply 'nonsense' >/dev/null
check "bad reading ignored" "$airpods_state" '{"error":"not-installed"}'

# Stopping removes the pair file.
airpods_save_device Pods
check "stop: device file there before" "$(cat $AIRPODS_DEVICE_FILE)" "Pods"
( stop ) >/dev/null
check "stop: device file gone" "$([[ -e $AIRPODS_DEVICE_FILE ]] && print kept || print gone)" "gone"

# A missing tool and bad output each still give one JSON object.
TOOL_DIRS=()
check "not installed" "$(pods listening-mode list)" '{"result":"error","error":"not-installed"}'
mkdir -p $WORK/echo
ln -s /bin/echo $WORK/echo/pods-control
TOOL_DIRS=($WORK/echo)
check "bad output" "$(pods hello)" '{"result":"error","error":"bad-output"}'

# A tool that ignores SIGTERM is killed a second after the timeout.
print -r -- '#!/bin/zsh
trap "" TERM
exec sleep 30' >|$WORK/stubborn
chmod +x $WORK/stubborn
mkdir -p $WORK/stubborn-bin
ln -s $WORK/stubborn $WORK/stubborn-bin/pods-control
TOOL_DIRS=($WORK/stubborn-bin)
AIRPODS_TIMEOUT=1
typeset -F started=$SECONDS
pods >/dev/null
check "stubborn tool killed" "$(( SECONDS - started < 5 ))" "1"

finish airpods
