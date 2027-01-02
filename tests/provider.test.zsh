#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Tests for the helper provider's own loop (styles/mullion/widgets/mullion-helper):
# reading actions from stdin, telling the end of input from a quiet spell,
# stopping, the menu bar reading only when its files change, meeting
# reading errors, the quietCalendars option and background jobs.
# Run: zsh tests/provider.test.zsh. Needs /usr/bin/jq (macOS 15 and later).

source ${0:A:h}/lib.zsh
zmodload zsh/datetime zsh/zselect
PROVIDER=$ROOT/styles/mullion/widgets/mullion-helper/provider.zsh

export HOME=$WORK/home
mkdir -p $HOME

# omniwmctl stand-in: records what it is asked.
CALLS=$WORK/calls
fake_ctl $CALLS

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
        main' provider $PROVIDER $WORK ${1:-3} $CALLS >|$WORK/out
}

# ---- omniwmctl comes from the OmniWM that started the provider ----

# $1: the name the parent process runs under. Prints the provider's CTL.
ctl_for() {
    (exec -a "$1" zsh -c 'zsh -c '\''source "$1"; print -r -- $CTL'\'' zsh "$1"; :' zsh $PROVIDER)
}
RELEASE=/Applications/OmniWM.app/Contents/MacOS
DEV="$HOME/Applications/OmniWM Dev.app/Contents/MacOS"
check "ctl: the release's" "$(ctl_for $RELEASE/OmniWM)" "$RELEASE/omniwmctl"
check "ctl: OmniWM Dev's when it runs" "$(ctl_for "$DEV/OmniWM")" "$DEV/omniwmctl"
# A process can set its own name, so no other folder is trusted.
check "ctl: not from another folder" "$(ctl_for "$WORK/OmniWM Dev.app/Contents/MacOS/OmniWM")" "$RELEASE/omniwmctl"
check "ctl: not from a relative path" "$(ctl_for ./OmniWM)" "$RELEASE/omniwmctl"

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
check "eof: unknown action refused" "$(grep -c '\["result","a1",false,"Unknown action: refresh"\]' $WORK/out)" "1"
check "eof: noise control off" "$(grep -c '\["result","a2",false,"Noise control is turned off"\]' $WORK/out)" "1"
check "eof: tiles shown" "$(grep -c 'shell set mullion.menubar {"off":true}' $CALLS)" "1"
check "eof: devices cleared" "$(grep -c 'shell set mullion.\(idevices\|logitech\) {"devices":\[\]}' $CALLS)" "2"
check "eof: no provider state for shell values" "$(grep -c '"state","\(menubar\|idevices\|logitech\|meetings\)"' $WORK/out)" "0"

# A last line without its newline still counts.
: >|$CALLS
print -rn -- '["action", "a3", "refresh", {}]' | provider
check "eof: unterminated line" "$(grep -c '\["result","a3",false,' $WORK/out)" "1"

# ---- A quiet spell is not the end of input ----

: >|$CALLS
started=$EPOCHREALTIME
{ zselect -t 250; print -r -- '["action", "b1", "refresh", {}]' } | provider 1
check "quiet: kept running" "$(( EPOCHREALTIME - started >= 2.4 ))" "1"
check "quiet: answered after" "$(grep -c '\["result","b1",false,' $WORK/out)" "1"
check "quiet: stopped at the end" "$(grep -c 'shell set mullion.menubar {"off":true}' $CALLS)" "1"

# ---- Actions that keep coming do not hold up the readings ----

# An action every 0.3 s, well within the poll, for 3 s: a settings.luau
# written meanwhile still reaches the bar before they end.
: >|$CALLS
mkdir -p $HOME/.config/omniwm
{
    for i in {1..10}; do
        (( i == 3 )) && print -r -- 'return { statusBar = { showIcon = false } }' >|$HOME/.config/omniwm/settings.luau
        print -r -- "[\"action\", \"s$i\", \"refresh\", {}]"
        zselect -t 30
    done
    cp $CALLS $WORK/calls.busy
} | provider 1
check "busy: every action answered" "$(grep -c '\["result","s[0-9]*",false,' $WORK/out)" "10"
check "busy: readings go on" "$(grep -c 'shell set mullion.menubar .*"omniwm":false' $WORK/calls.busy)" "1"
rm -f $HOME/.config/omniwm/settings.luau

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
check "no jq: error" "$out" '["state","error","/usr/bin/jq is missing: Mullion helper needs macOS 15 or later"]'

# ---- The provider sourced, for its parts ----

OMNIWM_PROVIDER_OPTIONS='{"quietCalendars":["Team ", "Holidays, US"]}'
source $PROVIDER
# Sourcing set its own EXIT trap; clean up both folders.
trap 'rm -rf $JOBS $WORK' EXIT
check "quiet: list" "$quiet" '["Team","Holidays, US"]'
check "quiet: string ignored" "$(OMNIWM_PROVIDER_OPTIONS='{"quietCalendars":"A, b"}' zsh -c 'source "$1"; print -r -- $quiet' zsh $PROVIDER)" '[]'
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
check "menubar: unchanged, not sent again" "$(grep -c 'shell set mullion.menubar' $CALLS)" "1"
sent_at[mullion.menubar]=$(( SECONDS - MENU_KEEP ))
menubar_refresh
check "menubar: sent to stay fresh" "$(grep -c 'shell set mullion.menubar' $CALLS)" "2"
check "menubar: not read for that" "$(grep -c '^defaults' $CALLS)" "4"
menubar_read_at=$(( SECONDS - MENU_REREAD ))
menubar_refresh
check "menubar: read every MENU_REREAD" "$(grep -c '^defaults' $CALLS)" "6"
# A defaults that was stopped (exit 128 and over, as timed gives) keeps the
# last reading, and the next pass reads again; a missing key (exit 1)
# reads as the default.
defaults() { print -r -- "defaults $*" >>$CALLS; [[ $* == *_HIHideMenuBar* ]] && print 1 }
menubar_read_at=$(( SECONDS - MENU_REREAD ))
menubar_refresh
check "menubar: autohide on" "$(grep -c '"autohide":true' <<<$menubar_reading)" "1"
defaults() { print -r -- "defaults $*" >>$CALLS; [[ $* == *_HIHideMenuBar* ]] && return 143 || return 0 }
menubar_read_at=$(( SECONDS - MENU_REREAD ))
menubar_refresh
check "menubar: stopped, reading kept" "$(grep -c '"autohide":true' <<<$menubar_reading)" "1"
: >|$CALLS
menubar_refresh
check "menubar: stopped, read again next pass" "$(grep -c '^defaults' $CALLS)" "2"
defaults() { print -r -- "defaults $*" >>$CALLS; return 1 }
menubar_refresh
check "menubar: missing key is off" "$(grep -c '"autohide":false' <<<$menubar_reading)" "1"
check "menubar: read once more after it" "$(grep -c '^defaults' $CALLS)" "4"
defaults() { print -r -- "defaults $*" >>$CALLS }

# statusBar.showIcon is read again when settings.luau changes within the
# same second: the size counts as well as the modification time.
print -r -- 'statusBar = { showIcon = true }' >|$SETTINGS
touch -t 202601010000.00 $SETTINGS
settings_read
check "icon: read" "$icon_value" "true"
print -r -- 'statusBar = { showIcon = false }' >|$SETTINGS
touch -t 202601010000.00 $SETTINGS
settings_read
check "icon: same second, read again" "$icon_value" "false"

# ---- Shortcut hints: mullion.hyper and mullion.scratchpadHints ----

# Turned off by the option: start and stop both say so.
: >|$CALLS
OMNIWM_PROVIDER_OPTIONS='{"shortcutHints":false}' zsh -c 'source "$1"; CTL=$2; hyper_start; scratchpad_hints_refresh; stop' zsh $PROVIDER $WORK/omniwmctl
check "hints off: start" "$(grep -c 'shell set mullion.hyper {"enabled":false,"hyper":false}' $CALLS)" "2"
check "hints off: no letters" "$(grep -c 'mullion.scratchpadHints' $CALLS)" "0"

# A failed publish (omniwmctl busy) is tried again: the first mullion.hyper
# at the next check, the letters at the next pass.
print -r -- '#!/bin/sh
printf "%s\n" "$*" >> '${(qq)CALLS}'
[ -e '${(qq)WORK}'/ctl-fails ] && exit 1
exit 0' >|$WORK/omniwmctl-flaky
chmod +x $WORK/omniwmctl-flaky
print -r -- 'hotkeys = { { id = "toggleScratchpad.1", binding = "Hyper+K" } }' >|$WORK/flaky.luau
: >|$CALLS
: >|$WORK/ctl-fails
zsh -c 'source "$1"; CTL=$2; SETTINGS=$3; TOOL_DIRS=(); verify_sources
    hyper_start; scratchpad_hints_refresh
    print -r -- "after fail: ${hyper_announced:-no} ${hints_last:-none}"
    rm -f "$4"
    hyper_start; scratchpad_hints_refresh
    print -r -- "after retry: ${hyper_announced:-no} ${hints_last:-none}"
    hyper_start; scratchpad_hints_refresh
    stop' zsh $PROVIDER $WORK/omniwmctl-flaky $WORK/flaky.luau $WORK/ctl-fails >|$WORK/flaky.out
check "retry: not marked on failure" "$(grep 'after fail' $WORK/flaky.out)" "after fail: no none"
check "retry: marked once sent" "$(grep 'after retry' $WORK/flaky.out)" 'after retry: 1 {"1":"K"}'
check "retry: hyper sent twice, then stop" "$(grep -c 'shell set mullion.hyper {"enabled":true,"hyper":false}' $CALLS)" "3"
check "retry: letters sent twice" "$(grep -c 'shell set mullion.scratchpadHints {"1":"K"}' $CALLS)" "2"

# Leaving without stop (an error): mullion.hyper goes off, so no letters
# stay up; leaving through stop sends it once, not again.
: >|$CALLS
zsh -c 'source "$1"; CTL=$2; TOOL_DIRS=(); hyper_start; exit 3' zsh $PROVIDER $WORK/omniwmctl
check "exit: status kept" "$?" "3"
check "exit: hyper off" "$(grep -c 'shell set mullion.hyper {"enabled":true,"hyper":false}' $CALLS)" "2"
: >|$CALLS
zsh -c 'source "$1"; CTL=$2; TOOL_DIRS=(); hyper_start; stop' zsh $PROVIDER $WORK/omniwmctl
check "exit: through stop, once" "$(grep -c 'shell set mullion.hyper' $CALLS)" "2"
# Before anything was sent (no jq: exit at start), nothing is.
: >|$CALLS
zsh -c 'source "$1"; CTL=$2; exit 1' zsh $PROVIDER $WORK/omniwmctl
check "exit: nothing sent at start" "$(grep -c 'mullion.hyper' $CALLS)" "0"

# Stop: every value, mullion.airpods too (the sound panel reads it).
: >|$CALLS
( stop )
check "stop: hyper" "$(grep -c 'shell set mullion.hyper {"enabled":true,"hyper":false}' $CALLS)" "1"
check "stop: values" "$(sed 's/^shell set \([^ ]*\) .*/\1/' $CALLS | sort | tr '\n' ' ')" \
    "mullion.airpods mullion.dimming mullion.hyper mullion.idevices mullion.logitech mullion.menubar "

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
# watch-hyper gets omniwmctl's path; without omniwmctl none starts.
saved_ctl=$CTL
MH=$WORK/watch-hyper mh_key=$WORK/watch-hyper
mh_features=(watch-hyper 1)
CTL=$WORK/no-omniwmctl
hyper_start
check "watcher: none without omniwmctl" "${hyper_pid:-none}" "none"
print -r -- '#!/bin/sh
[ "$1" = watch-hyper ] || exit 64
case "$2" in /*) ;; *) exit 64 ;; esac
printf "%s\n" "$2" >> '${(qq)WORK}'/hyper-ctl
exec sleep 30' >|$WORK/watch-hyper-ctl
chmod +x $WORK/watch-hyper-ctl
MH=$WORK/watch-hyper-ctl mh_key=$MH
(CTL=$WORK/omniwmctl && hyper_start && for i in {1..100}; do [[ -s $WORK/hyper-ctl ]] && break; zselect -t 3; done; kill $hyper_pid)
check "watcher: omniwmctl's path" "$(cat $WORK/hyper-ctl 2>/dev/null)" "$WORK/omniwmctl"
CTL=$saved_ctl
# One that ran and has no successor (mullion-helper removed) leaves Hyper
# released: it may have gone while Hyper was held.
saved_publish=$functions[publish]
publish() { print -r -- "$*" >>$WORK/hyper-off }
: >|$WORK/hyper-off
sleep 30 &
hyper_pid=$! hyper_key_running=old hyper_announced=1 MH=
hyper_start
check "watcher: gone, Hyper released" "$(<$WORK/hyper-off)" 'mullion.hyper {"enabled":true,"hyper":false}'
hyper_start
check "watcher: gone, said once" "$(wc -l <$WORK/hyper-off | tr -d ' ')" "1"
functions[publish]=$saved_publish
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
settings_key=-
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
# Only shortcuts that hold Hyper, by name or by its modifiers, get a letter.
print -r -- 'hotkeys = {
    { id = "toggleScratchpad.1", binding = "Option+S" },
    { id = "toggleScratchpad.2", binding = "control + Option+Shift+K" },
    { id = "toggleScratchpad.3", binding = "Hyper+L" },
    { id = "toggleScratchpad.4", binding = "M" },
}
hyperKeyModifiers = "Control+Option"' >|$SETTINGS
scratchpad_hints_refresh
check "hints: Hyper only" "$(grep 'mullion.scratchpadHints' $CALLS | tail -1 | sed 's/.*scratchpadHints //')" '{"2":"K","3":"L"}'
# settings.luau removed: no stale letters.
rm -f $SETTINGS
scratchpad_hints_refresh
check "hints: settings gone" "$(grep 'mullion.scratchpadHints' $CALLS | tail -1 | sed 's/.*scratchpadHints //')" '{}'

# ---- Dim Inactive Windows: mullion.dimming ----

# Read with omniwmctl query (stood in for) only when settings.luau changed;
# a failed or unreadable query publishes nothing and is tried again after
# DIMMING_RETRY seconds, or at once when settings.luau changes again.
print -r -- '#!/bin/sh
printf "%s\n" "$*" >> '${(qq)CALLS}'
[ "$1" = query ] && [ "$2" = inactive-dimming ] || exit 0
cat '${(qq)WORK}'/dimming.json' >|$WORK/omniwmctl-dim
chmod +x $WORK/omniwmctl-dim
saved_ctl=$CTL
CTL=$WORK/omniwmctl-dim
print -r -- 'borders = {}' >|$SETTINGS
print -r -- '{"ok":true,"result":{"kind":"inactive-dimming","payload":{"direction":"dark","enabled":true,"strength":0.05}}}' >|$WORK/dimming.json
: >|$CALLS
dimming_key=-
dimming_refresh
check "dimming: published" "$(grep 'mullion.dimming' $CALLS)" 'shell set mullion.dimming {"enabled":true}'
dimming_refresh
check "dimming: unchanged settings, not queried" "$(grep -c 'query inactive-dimming' $CALLS)" "1"
print -r -- 'borders = { inactiveWindowDimming = { enabled = false } }' >|$SETTINGS
print -r -- '{"ok":true,"result":{"kind":"inactive-dimming","payload":{"enabled":false}}}' >|$WORK/dimming.json
dimming_refresh
check "dimming: changed" "$(grep 'mullion.dimming' $CALLS | tail -1)" 'shell set mullion.dimming {"enabled":false}'
print -r -- 'borders = { inactiveWindowDimming = { enabled = true } }' >|$SETTINGS
print -r -- 'not json' >|$WORK/dimming.json
dimming_refresh
check "dimming: unreadable, nothing" "$(grep -c 'mullion.dimming' $CALLS)" "2"
print -r -- '{"ok":true,"result":{"payload":{"enabled":true}}}' >|$WORK/dimming.json
dimming_refresh
check "dimming: failed, not queried again at once" "$(grep -c 'query inactive-dimming' $CALLS)" "3"
dimming_retry_at=$SECONDS
dimming_refresh
check "dimming: tried again after the wait" "$(grep -c 'mullion.dimming' $CALLS)" "3"
print -r -- 'not json' >|$WORK/dimming.json
print -r -- 'borders = { inactiveWindowDimming = { enabled = false } } -- off' >|$SETTINGS
dimming_refresh
check "dimming: failed again" "$(grep -c 'mullion.dimming' $CALLS)" "3"
print -r -- '{"ok":true,"result":{"payload":{"enabled":false}}}' >|$WORK/dimming.json
print -r -- 'borders = { inactiveWindowDimming = { enabled = false } }' >|$SETTINGS
dimming_refresh
check "dimming: settings changed, tried at once" "$(grep 'mullion.dimming' $CALLS | tail -1)" 'shell set mullion.dimming {"enabled":false}'
CTL=$saved_ctl
rm -f $SETTINGS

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
check "meetings: not opened is no refusal" "$(CALENDAR_DB=$WORK/bad.sqlitedb meetings_error 'Error: unable to open database file (14)')" "query-failed"

# ---- Background jobs: one at a time, and stopped ones hand on nothing ----

slow() { timed $WORK/slow sleep 1; print -r -- '{"devices":[]}' }
start_job idevices slow
first=${job_pid[idevices]}
check "job: pid kept" "$(( first > 0 ))" "1"
start_job idevices slow
check "job: one at a time" "${job_pid[idevices]}" "$first"
stop_job idevices
wait
check "job: stopped hands on nothing" "$(print -r -- $JOBS/idevices.*.json(N))" ""
check "job: forgotten" "${job_pid[idevices]:-none}" "none"
# A stopped job's tool goes even when it ignores SIGTERM, or started just
# as the job was stopped; the next run starts meanwhile, and only its
# reading is handed on.
print -r -- '#!/bin/zsh
trap "" TERM
exec sleep 8' >|$WORK/stubborn
chmod +x $WORK/stubborn
stubborn() { timed $WORK/stubborn-out $WORK/stubborn; print -r -- '{"devices":["old"]}' }
start_job idevices stubborn
stubborn_run=${job_run[idevices]}
for _ in {1..100}; do [[ -s ${stubborn_run%.run}.child ]] && break; zselect -t 2; done
stubborn_pid=$(<${stubborn_run%.run}.child)
started=$SECONDS
stop_job idevices
fresh() { print -r -- '{"devices":["new"]}' }
start_job idevices fresh
check "job: next run starts" "${job_run[idevices]:+started}" "started"
check "job: next run starts meanwhile" "${job_run[idevices]}" "${job_run[idevices]:#$stubborn_run}"
wait
check "job: stubborn tool killed" "$(kill -0 $stubborn_pid 2>/dev/null && print alive || print gone)" "gone"
check "job: killed soon" "$(( SECONDS - started < 5 ))" "1"
: >|$CALLS
collect_jobs
check "job: only the new run handed on" "$(grep -c '"new"' $CALLS)/$(grep -c '"old"' $CALLS)" "1/0"
check "job: stopped run's files gone" "$(print -r -- ${stubborn_run%.run}.*(N))" ""
# A tool started just as the job was stopped (its run file already gone
# once it is noted) is ended too.
gone_run=$JOBS/late.1.run
started=$SECONDS
JOB_NAME=late JOB_RUN=$gone_run timed $WORK/out $WORK/stubborn 2>/dev/null
check "job: late tool refused" "$?" "143"
: >|$gone_run
( sleep 0.3; rm -f $gone_run ) &
JOB_NAME=late JOB_RUN=$gone_run timed $WORK/out $WORK/stubborn
check "job: late tool ended" "$(( SECONDS - started < 5 ))" "1"
# A job that is done counts as done even when its pid is alive again
# (handed out to another process): its run file is gone.
quick() { print -r -- '{"devices":[]}' }
start_job logitech quick
wait
job_pid[logitech]=$$
check "job: done despite a live pid" "$(job_running logitech && print running || print done)" "done"
# A run that ended after collect_jobs looked is not replaced by the next
# start: its reading is still handed on, and its file goes.
stop_job logitech
done_read() { print -r -- '{"devices":["done"]}' }
later_read() { print -r -- '{"devices":["later"]}' }
: >|$CALLS
start_job logitech done_read
wait
start_job logitech later_read
wait
collect_jobs
check "job: done reading handed on" "$(grep -c '"done"' $CALLS)/$(grep -c '"later"' $CALLS)" "1/0"
check "job: done reading's file gone" "$(print -r -- $JOBS/logitech.*(N))" ""

# ---- Two instances alert a meeting once ----

meetings_notify() { print -r -- "notify $1" >>$WORK/notes }
meeting_card() { print -r -- 'error: not_found' >|$JOBS/trigger.out; return 1 }
now=$EPOCHSECONDS
meeting_reading="{\"meetings\":[{\"start\":$(( now + 30 )),\"finish\":$(( now + 600 )),\"end\":$(( now + 600 )),\"title\":\"Sync\",\"url\":\"https://zoom.us/j/1\"}]}"
meeting_starts=("$(( now + 30 )) $(( now + 600 )) https://zoom.us/j/1")
quiet='[]'
alerted=()
rm -f $ALERTED
: >|$WORK/notes
cache_dir
: >>$ALERTED.lock
# The other instance (a second zsh) holds the lock while it alerts: this one
# leaves the alert to it.
zsh -c 'zmodload zsh/system zsh/zselect
zsystem flock -f fd "$1" || exit 1
: >|"$2"
zselect -t 150' zsh $ALERTED.lock $WORK/locked &
holder=$!
for i in {1..250}; do [[ -e $WORK/locked ]] && break; zselect -t 2; done
check "instances: lock held by the other" "$([[ -e $WORK/locked ]] && print held)" "held"
meetings_alert
check "instances: held, left to the other" "$(wc -l <$WORK/notes | tr -d ' ')" "0"
wait $holder
meetings_alert
check "instances: alerted once free" "$(wc -l <$WORK/notes | tr -d ' ')" "1"
# The other instance has its own memory, but reads the file under the lock.
alerted=()
meetings_alert
check "instances: one alert" "$(wc -l <$WORK/notes | tr -d ' ')" "1"

# ---- Leftover temporary folders: a gone provider's go, a live one's stay ----

read -r noted <$JOBS/pid
check "jobs: pid noted" "$noted" "$$"
TMPD=$WORK/tmp
mkdir -p $TMPD/mullion-helper.dead $TMPD/mullion-helper.live $TMPD/mullion-helper.old \
    $TMPD/mullion-helper.fresh $TMPD/mullion-helper.refused $TMPD/other.dead
zsh -c 'exit 0' &
dead=$!
wait $dead
print -r -- $dead >|$TMPD/mullion-helper.dead/pid
print -r -- secret >|$TMPD/mullion-helper.dead/calendar.out
print -r -- $dead >|$TMPD/other.dead/pid
print -r -- $$ >|$TMPD/mullion-helper.live/pid
# launchd runs, but refuses this user's signals, as a sandbox does.
print -r -- 1 >|$TMPD/mullion-helper.refused/pid
touch -t 202001010000 $TMPD/mullion-helper.old
jobs_prune $TMPD
check "jobs: pruned" "$(cd $TMPD && print -r -- *(N))" "mullion-helper.fresh mullion-helper.live mullion-helper.refused other.dead"
saved_jobs=$JOBS
JOBS=$TMPD/mullion-helper.live
jobs_prune $TMPD
check "jobs: own kept" "$(cd $TMPD && print -r -- mullion-helper.*(N))" "mullion-helper.fresh mullion-helper.live mullion-helper.refused"
JOBS=$saved_jobs
jobs_prune ${JOBS:h}
check "jobs: this run's kept" "$([[ -d $JOBS ]] && print kept)" "kept"

finish provider
