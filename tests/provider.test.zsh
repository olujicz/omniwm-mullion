#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Tests for the helper provider's own loop (styles/mullion/widgets/helper):
# reading actions from stdin, telling the end of input from a quiet spell,
# stopping, the menu bar reading only when its files change, meeting
# reading errors, the quietCalendars option and background jobs.
# Run: zsh tests/provider.test.zsh. Needs /usr/bin/jq (macOS 15 and later).

setopt no_unset pipe_fail
zmodload zsh/datetime zsh/zselect
ROOT=${0:A:h:h}
PROVIDER=$ROOT/styles/mullion/widgets/helper/provider.zsh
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

# omniwmctl stand-in: records what it is asked.
CALLS=$WORK/calls
print -r -- '#!/bin/sh
printf "%s\n" "$*" >> '${(qq)CALLS} > $WORK/omniwmctl
chmod +x $WORK/omniwmctl

# The provider as OmniShell runs it, with every outside tool stood in for,
# so nothing reaches the real OmniWM, devices or Calendar. Its stdout goes
# to $WORK/out, and its pid to $WORK/pid. Paths go in as arguments, not
# into the script's text, so a checkout path with spaces works.
provider() {
    OMNIWM_PROVIDER_OPTIONS='{"noiseControl":false}' zsh -c '
        print -r -- $$ >|"$2/pid"
        test_work=$2 test_poll=$3 test_calls=$4
        source "$1"
        CTL=$test_work/omniwmctl
        CALENDAR_DB=$test_work/none.sqlitedb
        MENU_POLL=$test_poll
        defaults() { print -r -- "defaults $*" >>$test_calls }
        TOOL_DIRS=()
        TOOL_USE_PATH=
        main' provider $PROVIDER $WORK ${1:-3} $CALLS >|$WORK/out
}

# ---- End of input: actions answered, then the provider stops ----

: >|$CALLS
typeset -F started=$EPOCHREALTIME
print -r -- '["action", "a1", "refresh", {}]
["action", "a2", "airpods-refresh", {}]' | provider
check "eof: exit" "$?" "0"
# Without the end of input it would run on: the bound leaves room for zsh
# and the first readings to start on a busy machine.
check "eof: soon" "$(( EPOCHREALTIME - started < 5 ))" "1"
check "eof: results" "$(grep -c '"result"' $WORK/out)" "2"
check "eof: refresh result" "$(grep -c '\["result","a1",true,null\]' $WORK/out)" "1"
check "eof: noise control off" "$(grep -c '\["result","a2",false,"Noise control is turned off"\]' $WORK/out)" "1"
check "eof: tiles shown" "$(grep -c 'shell set mullion.menubar {"off":true}' $CALLS)" "1"
check "eof: devices cleared" "$(grep -c 'shell set mullion.\(idevices\|logitech\) {"devices":\[\]}' $CALLS)" "2"
check "eof: no provider state for shell values" "$(grep -c '"state","\(menubar\|idevices\|logitech\|meetings\)"' $WORK/out)" "0"

# A last line without its newline still counts.
: >|$CALLS
print -rn -- '["action", "a3", "refresh", {}]' | provider
check "eof: unterminated line" "$(grep -c '\["result","a3",true,null\]' $WORK/out)" "1"

# ---- A quiet spell is not the end of input ----

: >|$CALLS
started=$EPOCHREALTIME
{ zselect -t 250; print -r -- '["action", "b1", "refresh", {}]' } | provider 1
check "quiet: kept running" "$(( EPOCHREALTIME - started >= 2.4 ))" "1"
check "quiet: answered after" "$(grep -c '\["result","b1",true,null\]' $WORK/out)" "1"
check "quiet: stopped at the end" "$(grep -c 'shell set mullion.menubar {"off":true}' $CALLS)" "1"

# ---- SIGTERM stops it the same way ----

: >|$CALLS
rm -f $WORK/pid
# Input stays open for 10 s, so an end well before that is SIGTERM's.
started=$EPOCHREALTIME
{ zselect -t 1000 } | provider &
# Ready once main has set its trap: it publishes mullion.hyper just after.
# Then only this run's provider is signalled, by its own pid.
for i in {1..250}; do
    [[ -s $WORK/pid ]] && grep -q 'shell set mullion.hyper' $CALLS && break
    zselect -t 2
done
fixture_pid=
read -r fixture_pid <$WORK/pid
kill -TERM $fixture_pid 2>/dev/null
check "term: signalled" "$?" "0"
# Waits for the provider's last values (wait would also wait out the input).
for i in {1..250}; do
    grep -q 'shell set mullion.menubar {"off":true}' $CALLS && break
    zselect -t 2
done
check "term: stopped by it" "$(( EPOCHREALTIME - started < 6 ))" "1"
wait
check "term: tiles shown" "$(grep -c 'shell set mullion.menubar {"off":true}' $CALLS)" "1"

# ---- jq missing: an error, and a non-zero exit ----

out=$(zsh -c 'source "$1"; JQ=; main' zsh $PROVIDER </dev/null 2>/dev/null)
check "no jq: exit" "$?" "1"
check "no jq: error" "$out" '["state","error","jq is missing: Mullion helper needs macOS 15 or later, or jq installed"]'

# ---- The provider sourced, for its parts ----

OMNIWM_PROVIDER_OPTIONS='{"quietCalendars":["Team ", "Holidays, US"]}'
source $PROVIDER
# Sourcing set its own EXIT trap; clean up both folders.
trap 'rm -rf $JOBS $WORK' EXIT
check "quiet: list" "$quiet" '["team","holidays, us"]'
check "quiet: string" "$(OMNIWM_PROVIDER_OPTIONS='{"quietCalendars":"A, b"}' zsh -c 'source "$1"; print -r -- $quiet' zsh $PROVIDER)" '["a","b"]'
check "quiet: none" "$(OMNIWM_PROVIDER_OPTIONS='{}' zsh -c 'source "$1"; print -r -- $quiet' zsh $PROVIDER)" '[]'
CTL=$WORK/omniwmctl
verify_sources

# ---- Menu bar: read only when a file it comes from changed ----

MENU_FILES=($WORK/cc.plist $WORK/global.plist)
SETTINGS=$WORK/settings.luau
print x >|$WORK/cc.plist
print x >|$WORK/global.plist
defaults() { print -r -- "defaults $*" >>$CALLS }
: >|$CALLS
menubar_refresh
check "menubar: first read" "$(grep -c '^defaults' $CALLS)" "2"
check "menubar: published" "$(grep -c 'shell set mullion.menubar' $CALLS)" "1"
menubar_refresh
menubar_refresh
check "menubar: unchanged, not read" "$(grep -c '^defaults' $CALLS)" "2"
zstat -A mtime +mtime -- $WORK/cc.plist
touch -t $(strftime %Y%m%d%H%M.%S $(( mtime[1] + 5 ))) $WORK/cc.plist
menubar_refresh
check "menubar: changed, read" "$(grep -c '^defaults' $CALLS)" "4"
menubar_read_at=$(( SECONDS - 61 ))
menubar_refresh
check "menubar: read once a minute" "$(grep -c '^defaults' $CALLS)" "6"

# statusBar.showIcon is read again when settings.luau changes within the
# same second: the size counts as well as the modification time.
print -r -- 'statusBar = { showIcon = true }' >|$SETTINGS
touch -t 202601010000.00 $SETTINGS
omniwm_icon
check "icon: read" "$icon_value" "true"
print -r -- 'statusBar = { showIcon = false }' >|$SETTINGS
touch -t 202601010000.00 $SETTINGS
omniwm_icon
check "icon: same second, read again" "$icon_value" "false"

# ---- Shortcut hints: mullion.hyper and mullion.scratchpadHints ----

# Turned off by the option: start and stop both say so.
: >|$CALLS
OMNIWM_PROVIDER_OPTIONS='{"shortcutHints":false}' zsh -c 'source "$1"; CTL=$2; hyper_start; scratchpad_hints_refresh; ( stop )' zsh $PROVIDER $WORK/omniwmctl
check "hints off: start" "$(grep -c 'shell set mullion.hyper {"enabled":false,"hyper":false}' $CALLS)" "2"
check "hints off: no letters" "$(grep -c 'mullion.scratchpadHints' $CALLS)" "0"

# Stop: every value, mullion.airpods too (the sound panel reads it).
: >|$CALLS
( stop )
check "stop: hyper" "$(grep -c 'shell set mullion.hyper {"enabled":true,"hyper":false}' $CALLS)" "1"
check "stop: values" "$(sed 's/^shell set \([^ ]*\) .*/\1/' $CALLS | sort | tr '\n' ' ')" \
    "mullion.airpods mullion.hyper mullion.idevices mullion.logitech mullion.menubar "

# The watcher (stood in for): started with the modifiers outside comments,
# restarted when they change or when it died, checked at most every
# HYPER_CHECK seconds.
print -r -- '#!/bin/sh
[ "$1" = watch-hyper ] || exit 64
printf "%s\n" "$3" >> '${(qq)WORK}'/hyper
exec sleep 30' >|$WORK/watch-hyper
chmod +x $WORK/watch-hyper
MH=$WORK/watch-hyper
mh_key=$MH
mh_features=(watch-hyper 1)
: >|$WORK/hyper
# Waits (up to 3 s) until the stand-in watcher has written $1 lines.
wait_hyper() {
    local i
    for i in {1..100}; do
        (( $(wc -l <$WORK/hyper) >= $1 )) && return 0
        zselect -t 3
    done
    return 1
}
: >|$CALLS
print -r -- '-- hyperKeyModifiers = "Shift"
hyperKeyModifiers = "Control+Option" -- not "Command"' >|$SETTINGS
hyper_start
wait_hyper 1
check "watcher: started" "$?" "0"
check "watcher: published" "$(grep -c 'shell set mullion.hyper {"enabled":true,"hyper":false}' $CALLS)" "1"
check "watcher: comment skipped" "$(head -1 $WORK/hyper)" "Control+Option"
first=$hyper_pid
hyper_start
check "watcher: kept" "$hyper_pid" "$first"
print -r -- 'hyperKeyModifiers = "Command+Option"' >|$SETTINGS
hyper_start
wait_hyper 2
check "watcher: started again" "$?" "0"
check "watcher: restarted on change" "$(tail -1 $WORK/hyper)" "Command+Option"
check "watcher: old one stopped" "$(kill -0 $first 2>/dev/null && print alive || print gone)" "gone"
kill $hyper_pid; wait $hyper_pid 2>/dev/null
first=$hyper_pid
# refresh, with only the watcher check.
saved=$functions[refresh]
functions[refresh]=$(grep -o '.*hyper_checked >= HYPER_CHECK.*' <<<$saved)
hyper_checked=$SECONDS
refresh
check "watcher: rate limited" "$hyper_pid" "$first"
hyper_checked=$(( SECONDS - HYPER_CHECK ))
refresh
check "watcher: dead one restarted" "$(( hyper_pid != first ))" "1"
check "watcher: published once" "$(grep -c 'shell set mullion.hyper' $CALLS)" "1"
# A new mullion-helper (brew upgrade: another resolved path) restarts it.
first=$hyper_pid
lines=$(wc -l <$WORK/hyper)
mh_key=$WORK/upgraded
hyper_start
wait_hyper $(( lines + 1 ))
check "watcher: started on upgrade" "$?" "0"
check "watcher: restarted on upgrade" "$(( hyper_pid != first ))" "1"
check "watcher: old one stopped on upgrade" "$(kill -0 $first 2>/dev/null && print alive || print gone)" "gone"
# Without mullion-helper (uninstalled): the watcher stops, none starts.
first=$hyper_pid
MH= mh_key= mh_features=()
hyper_start
check "watcher: none without helper" "${hyper_pid:-none}" "none"
wait $first 2>/dev/null
check "watcher: stopped without helper" "$(kill -0 $first 2>/dev/null && print alive || print gone)" "gone"
# Found by the periodic lookup: the watcher starts at once, not at the next
# HYPER_CHECK.
saved_find=$functions[mh_find]
mh_find() { MH=$WORK/watch-hyper; mh_key=$MH; mh_features=(watch-hyper 1) }
lines=$(wc -l <$WORK/hyper)
hyper_checked=$SECONDS
mh_refresh
wait_hyper $(( lines + 1 ))
check "watcher: started when found, in time" "$?" "0"
check "watcher: started when found" "$(( $(wc -l <$WORK/hyper) > lines ))" "1"
first=$hyper_pid
mh_refresh
check "watcher: kept when unchanged" "$hyper_pid" "$first"
functions[mh_find]=$saved_find
kill $hyper_pid 2>/dev/null; wait $hyper_pid 2>/dev/null
hyper_pid=
# watch-hyper needs omniwmctl's absolute path: given a relative one it is
# made absolute, and without one (omniwmctl not found) none starts.
saved_ctl=$CTL
MH=$WORK/watch-hyper mh_key=$WORK/watch-hyper
mh_features=(watch-hyper 1)
CTL=omniwmctl
hyper_start
check "watcher: none without omniwmctl" "${hyper_pid:-none}" "none"
print -r -- '#!/bin/sh
[ "$1" = watch-hyper ] || exit 64
case "$2" in /*) ;; *) exit 64 ;; esac
printf "%s\n" "$2" >> '${(qq)WORK}'/hyper-ctl
exec sleep 30' >|$WORK/watch-hyper-ctl
chmod +x $WORK/watch-hyper-ctl
MH=$WORK/watch-hyper-ctl mh_key=$MH
(cd $WORK && CTL=./omniwmctl && hyper_start && for i in {1..100}; do [[ -s $WORK/hyper-ctl ]] && break; zselect -t 3; done; kill $hyper_pid)
check "watcher: absolute omniwmctl" "$(cat $WORK/hyper-ctl 2>/dev/null)" "${WORK:A}/omniwmctl"
CTL=$saved_ctl
MH= mh_key= mh_features=()
functions[refresh]=$saved

# Scratchpad letters: the key after the last +, Unassigned left out,
# published only when they change.
print -r -- 'hotkeys = {
    { id = "toggleScratchpad.1", binding = "Hyper+Shift+A" },
    {
        id = "toggleScratchpad.2",
        binding = "Unassigned",
    },
    { binding = "Hyper+B", id = "toggleScratchpad.3" },
    { id = "focusWorkspace.1", binding = "Hyper+1" },
}' >|$SETTINGS
: >|$CALLS
scratchpad_hints_refresh
check "hints: parsed" "$(grep 'mullion.scratchpadHints' $CALLS | sed 's/.*scratchpadHints //')" '{"1":"A","3":"B"}'
shortcuts_key=-
scratchpad_hints_refresh
check "hints: unchanged, not published" "$(grep -c 'mullion.scratchpadHints' $CALLS)" "1"
print -r -- 'hotkeys = { { id = "toggleScratchpad.1", binding = "Hyper+Shift+C" } }' >|$SETTINGS
scratchpad_hints_refresh
check "hints: changed, published" "$(grep 'mullion.scratchpadHints' $CALLS | tail -1 | sed 's/.*scratchpadHints //')" '{"1":"C"}'
# Comments are skipped, also at the end of a line; a -- inside a string is
# kept.
print -r -- 'hotkeys = {
    -- { id = "toggleScratchpad.1", binding = "Hyper+X" },
    { id = "toggleScratchpad.2", binding = "Hyper+D" }, -- binding = "Hyper+Y"
    { id = "toggleScratchpad.3", binding = "Hyper+E", name = "a--b" },
}' >|$SETTINGS
scratchpad_hints_refresh
check "hints: comments skipped" "$(grep 'mullion.scratchpadHints' $CALLS | tail -1 | sed 's/.*scratchpadHints //')" '{"2":"D","3":"E"}'
# Strings are read as Luau reads them: single quotes, escapes, braces
# inside a string, and block comments.
print -r -- "hyperKeyModifiers = 'Control+Option'
hotkeys = {
    { id = 'toggleScratchpad.1', binding = 'Hyper+F' },
    { name = \"a } b\", id = \"toggleScratchpad.2\", binding = \"Hyper+G\" },
    { name = 'it\\'s {', id = 'toggleScratchpad.3', binding = 'Hyper+H' },
    --[[ { id = 'toggleScratchpad.4', binding = 'Hyper+X' },
    ]] { id = [[toggleScratchpad.5]], binding = \"Hyper+J\" },
}" >|$SETTINGS
scratchpad_hints_refresh
check "hints: Luau strings" "$(grep 'mullion.scratchpadHints' $CALLS | tail -1 | sed 's/.*scratchpadHints //')" '{"1":"F","2":"G","3":"H","5":"J"}'
check "hints: single-quoted hyper" "$shortcuts_hyper" "Control+Option"
# settings.luau removed: no stale letters.
rm -f $SETTINGS
scratchpad_hints_refresh
check "hints: settings gone" "$(grep 'mullion.scratchpadHints' $CALLS | tail -1 | sed 's/.*scratchpadHints //')" '{}'

# ---- Meetings: a reading that says why there are none ----

: >|$CALLS
CALENDAR_DB=$WORK/none.sqlitedb
meetings_refresh
check "meetings: no database" "$(grep 'shell set mullion.meetings' $CALLS | sed 's/.*mullion.meetings //' | $JQ -c '{error, meetings}')" \
    '{"error":"no-access","meetings":[]}'
print 'not a database' >|$WORK/bad.sqlitedb
CALENDAR_DB=$WORK/bad.sqlitedb
calendar_checked=
: >|$CALLS
meetings_refresh
check "meetings: query fails" "$(grep 'shell set mullion.meetings' $CALLS | sed 's/.*mullion.meetings //' | $JQ -c '{error, meetings}')" \
    '{"error":"query-failed","meetings":[]}'
check "meetings: error removed" "$(print -l $JOBS/calendar.*(N))" ""
check "meetings: error kinds" "$(CALENDAR_DB=$WORK/bad.sqlitedb meetings_error 'Error: authorization denied')" "no-access"

# ---- Background jobs: one at a time, and stopped ones hand on nothing ----

slow() { timed $WORK/slow sleep 1; print -r -- '{"devices":[]}' }
start_job idevices slow
first=${job_pid[idevices]}
check "job: pid kept" "$(( first > 0 ))" "1"
start_job idevices slow
check "job: one at a time" "${job_pid[idevices]}" "$first"
stop_job idevices
wait
check "job: stopped hands on nothing" "$(print -r -- $JOBS/idevices.json(N))" ""
check "job: forgotten" "${job_pid[idevices]:-none}" "none"
# A job that is done counts as done even when its pid is alive again
# (handed out to another process): its run file is gone.
quick() { print -r -- '{"devices":[]}' }
start_job logitech quick
wait
job_pid[logitech]=$$
check "job: done despite a live pid" "$(job_running logitech && print running || print done)" "done"

# ---- Two instances alert a meeting once ----

meetings_notify() { print -r -- "notify $1" >>$WORK/notes }
signpost_alerts() { return 1 }
now=$EPOCHSECONDS
meeting_reading="{\"meetings\":[{\"start\":$(( now + 30 )),\"finish\":$(( now + 600 )),\"end\":$(( now + 600 )),\"title\":\"Sync\",\"url\":\"https://zoom.us/j/1\"}]}"
meeting_starts=("$(( now + 30 )) $(( now + 600 )) https://zoom.us/j/1")
quiet='[]'
alerted=()
rm -f $ALERTED
: >|$WORK/notes
meetings_alert
# The other instance has its own memory, but reads the file under the lock.
alerted=()
meetings_alert
check "instances: one alert" "$(wc -l <$WORK/notes | tr -d ' ')" "1"

if (( failures )); then
    print -r -- "provider: $failures failed"
    exit 1
fi
print "provider: ok"
