#!/bin/zsh -f
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# OmniShell provider for the helper component: one program, so Mullion asks
# for one approval. It publishes its readings as shell values (omniwmctl
# shell set), which widgets read from ctx.data.vars, since a component's
# provider state is not visible to them. This file runs the loop; each
# reading is in a file beside it, which says what it publishes:
#
#   menubar.zsh   mullion.menubar and mullion.dimming
#   devices.zsh   mullion.idevices and mullion.logitech
#   meetings.zsh  mullion.meetings and the meeting alerts (mullion.alert)
#   airpods.zsh   noise control: provider state "mode" and mullion.airpods
#   hyper.zsh     mullion.hyper and mullion.scratchpadHints
#
# libimobiledevice, OpenLogi and pods-control are optional and looked up
# again now and then while missing, so installing them later works without
# restarting OmniWM.
# Protocol: JSON Lines over stdin/stdout, built and parsed with jq (macOS 15
# and later ship /usr/bin/jq; without any jq the provider reports an error
# and exits). Shell values are published with omniwmctl; only the AirPods
# "mode" goes out as provider state, plus "error" for a problem the
# provider cannot work around.
#
# OmniWM's approval covers this file's bytes only, so every file it loads is
# copied into the private temporary folder at start and used only when its
# SHA-256 matches SOURCE_SHA256 below; a changed file is reported as the
# "error" state. Without one of the .zsh files the helper does not run;
# without a .awk or .jq file only its reading is missing. After editing one,
# run just pin, which updates its hash here (tests/helper.test.zsh checks
# they match): so a change to any of them asks for approval again.
#
# -f on the first line: without it zsh reads the user's ~/.zshenv, and what
# that prints would end up in the protocol.
#
# tests/helper.test.zsh sources this file: the loop at the end runs only when
# it is run as a program.

setopt no_unset pipe_fail
# Only the system's own folders: OmniWM's PATH starts with folders any of
# the user's programs can write (~/.local/bin, Homebrew, mise shims), and
# what this runs gets OmniWM's Full Disk Access. Optional tools are looked
# up by path (find_tool).
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
typeset -F SECONDS
zmodload zsh/datetime
zmodload zsh/zselect
zmodload zsh/system
zmodload zsh/parameter # jobstates

zmodload -F zsh/stat b:zstat
# Built-in rm, mv and mkdir: the loop and the background readings use them
# often, and each external one would start a process.
zmodload -F zsh/files b:rm b:mv b:mkdir

JQ=/usr/bin/jq
[[ -x $JQ ]] || JQ=
typeset -A SOURCE_SHA256=(
    settings.awk 331ae75dbc6b9f6f78973fd4f6ab041d0f9314a8ea396fa562a61de208aa372e
    airpods.zsh 347bf6e82442dc118fc4b35ee23a9a02107d834b8e672440bd07f46d46140bd6
    devices.zsh c06b89b2961aac3ef219d84f268746ffef4d3ea6157ade0e53017d62742e51d4
    hyper.zsh f07ead939e9c6c8a1ef4c9c3cb15d798d4344df105a1f030fe0dbb0176b38bd5
    meetings.zsh b2baa150ce1ca87c3eae8fbdfc16051f442e2560b3b490665836c4089d16e88f
    menubar.zsh 2a9507daf21c231a04edad82563c7059c9880e269d1e813530b405f42aa7d74a
    meetings.jq eae936f42df3cb3193e073952304c7bad87344754a38394cdda65c7f7c9b6d8a
)
MENU_POLL=3
# How long one command run in the loop may take (omniwmctl, defaults,
# osascript): the loop waits for it, and with it actions and meeting alerts.
LOOP_TIMEOUT=2
# OmniWM refuses a shell value over 4,096 bytes (UTF-8); readings that can
# grow (the meetings, the meeting card) stay under this, with room to spare.
VALUE_BUDGET=3800
TOOL_TIMEOUT=8
# The private temporary folder, $TMPDIR/mullion-helper.XXXXXXXX. Its pid
# file names the provider that owns it, so a later start can tell a folder
# a killed provider left (see jobs_prune) from a live instance's. By its path,
# as GNU's mktemp, which may come first in PATH, reads -t another way.
JOBS=$(/usr/bin/mktemp -d -t mullion-helper) || exit 1
print -r -- $$ >|$JOBS/pid
trap on_exit EXIT
# OmniWM Dev's omniwmctl when OmniWM Dev started this provider, else the
# release's: one from the other build may speak another protocol, and OmniWM
# then refuses every shell value. Only these two paths: a process can set the
# name ps prints, and what this runs gets OmniWM's Full Disk Access.
CTL=/Applications/OmniWM.app/Contents/MacOS/omniwmctl
DEV="$HOME/Applications/OmniWM Dev.app/Contents/MacOS"
[[ $(/bin/ps -o comm= -p $PPID) == "$DEV/OmniWM" ]] && CTL=$DEV/omniwmctl
SETTINGS=$HOME/.config/omniwm/settings.luau
HERE=${0:A:h}
CACHE=$HOME/Library/Caches/mullion
# The component's options, read with one jq, a line each:
# quiet: calendars without meeting alerts, from the quietCalendars option, a
#   list of names, trimmed (LOUD in meetings.zsh compares them in any case).
# airpods_enabled: noise control runs unless the noiseControl option is false.
# hyper_enabled: shortcut hints run unless the shortcutHints option is false.
typeset -a provider_options
provider_options=("${(@f)$($JQ -r '(objects // {}) as $o
    | ([$o.quietCalendars // []
        | if type == "array" then map(strings) else [] end
        | .[] | gsub("^\\s+|\\s+$"; "") | select(. != "")] | tojson),
      (if $o.noiseControl == false then "off" else "on" end),
      (if $o.shortcutHints == false then "off" else "on" end)' \
    <<<"${OMNIWM_PROVIDER_OPTIONS:-{\}}" 2>/dev/null)}")
quiet=${provider_options[1]:-}
[[ $quiet == '['* ]] || quiet='[]'
airpods_enabled=1
[[ ${provider_options[2]:-} == off ]] && airpods_enabled=
hyper_enabled=1
[[ ${provider_options[3]:-} == off ]] && hyper_enabled=
unset provider_options
next_idevices=0
next_logitech=0
next_meetings=0
next_airpods=0
# Background readings by name: the pid, and the run file (start_job).
typeset -A job_pid job_run

# Run omniwmctl ($2...) within LOOP_TIMEOUT seconds, its output into file
# $1, so a busy OmniWM cannot stall the loop.
ctl_run() {
    TOOL_TIMEOUT=$LOOP_TIMEOUT timed $1 "$CTL" "${@:2}"
}

# Publish a reading ($1: shell value name) for the widgets.
publish() {
    ctl_run /dev/null shell set $1 "$2"
}

# A reading ($1, one compact JSON object) with "at", now, added, in REPLY,
# without starting jq.
stamped() {
    REPLY="${1%\}},\"at\":$EPOCHSECONDS}"
}

# Publish a timed reading ($1: name, $2: the reading, "at" included) only
# when it changed or $3 seconds passed since it was last sent. $4 is what
# is compared: the reading without its "at". Every new text redraws each
# widget that reads the value on every display, so an unchanged reading
# goes out only to stay fresh (widgets drop one older than their STALE,
# which $3 stays well under). Remembered only once sent, so a failed
# publish is tried again at the next pass. Returns publish's status, so a
# caller can tell a refusal from a timeout (128 and over).
typeset -A sent_same sent_at
publish_kept() {
    if [[ -n ${sent_at[$1]:-} && ${sent_same[$1]:-} == "$4" ]] && (( SECONDS - sent_at[$1] < $3 )); then
        return 0
    fi
    publish $1 "$2" || return
    sent_same[$1]=$4
    sent_at[$1]=$SECONDS
}

# Report a problem the provider cannot work around ($1: plain text) as its
# "error" state, which OmniShell keeps for the component. Built without jq,
# which may be the problem, so quotes, backslashes and control characters
# are left out of the text: part of it may come from another program (a
# mullion-helper's version).
report() {
    local message=${1//[\"\\[:cntrl:]]/}
    print -r -- "[\"state\",\"error\",\"$message\"]"
}

# Take back an "error" state that mh_find reported, once the problem is
# gone (another mullion-helper, or none): OmniShell keeps a state until the
# provider sends another, and null clears it. A file that failed its check
# (verify_sources) is reported again instead, as that error still holds.
mh_reported=
mh_unreport() {
    [[ -n $mh_reported ]] || return 0
    mh_reported=
    local name
    for name in ${(ok)source_state}; do
        if [[ $source_state[$name] == bad ]]; then
            source_report $name
            return 0
        fi
    done
    print -r -- '["state","error",null]'
}

# ---- The files this program loads ----

# Copy each file this program loads into the private temporary folder and
# keep the copy only when its SHA-256 is the one in SOURCE_SHA256; the
# copies are what runs, so an install or edit after the check changes
# nothing. It is no guard against a program running as the user, which can
# write to the copies, and to the approval in settings.luau, too.
# A file that does not match is reported and not used. Runs once, at start,
# before the parts are loaded.
typeset -A source_state
verify_sources() {
    local name line
    local -A sums
    mkdir -p $JOBS/src || return
    for name in ${(k)SOURCE_SHA256}; do
        rm -f $JOBS/src/$name
        cp -f $HERE/$name $JOBS/src/$name 2>/dev/null
    done
    for line in ${(f)"$(cd $JOBS/src && /usr/bin/shasum -a 256 ${(k)SOURCE_SHA256} 2>/dev/null)"}; do
        sums[${line#*  }]=${line%% *}
    done
    for name in ${(ok)SOURCE_SHA256}; do
        if [[ ${sums[$name]:-} == $SOURCE_SHA256[$name] ]]; then
            source_state[$name]=ok
        else
            source_state[$name]=bad
            rm -f $JOBS/src/$name
            source_report $name
        fi
    done
}

# Report a loaded file ($1) that failed verify_sources.
source_report() {
    report "$1 is not the file this helper was approved with: reinstall Mullion"
}

# Whether a loaded file ($1) passed verify_sources, and where its copy is.
source_ok() {
    [[ ${source_state[$1]:-} == ok ]]
}
source_path() {
    print -r -- $JOBS/src/$1
}

# A cache key for file $1 in REPLY: its modification time and size, or empty
# when it is missing. The time counts whole seconds, so two writes within
# one second would leave a key on the time alone stale; the size catches most.
file_key() {
    local -A st
    REPLY=
    zstat -H st -- $1 2>/dev/null && REPLY="$st[mtime] $st[size]"
}

# What the helper reads from settings.luau (settings.awk): icon_value,
# whether OmniWM's menu bar item shows (true unless the statusBar table
# turns it off); shortcuts_hyper, the hyperKeyModifiers; and
# shortcuts_hints, the scratchpad letters as JSON ({"<id>": "<key>"}).
# Cached until settings.luau changes (see file_key). A missing settings.luau,
# or a settings.awk that failed verify_sources, gives the defaults. Runs in
# the provider itself (not in $( )), so the cache lasts.
settings_key=-
icon_value=true
shortcuts_hyper=
shortcuts_hints='{}'
settings_read() {
    local REPLY
    file_key $SETTINGS
    [[ $REPLY == "$settings_key" ]] && return
    settings_key=$REPLY
    icon_value=true
    shortcuts_hyper=
    shortcuts_hints='{}'
    [[ -n $REPLY ]] && source_ok settings.awk || return 0
    local line parsed
    local -a fields hints
    parsed=$(awk -f "$(source_path settings.awk)" $SETTINGS 2>/dev/null)
    for line in ${(f)parsed}; do
        fields=("${(@ps:\t:)line}")
        case $fields[1] in
            statusbar) [[ ${fields[2]:-} == false ]] && icon_value=false ;;
            hyper) shortcuts_hyper=${fields[2]:-} ;;
            hint) (( ${#fields} == 3 )) && hints+=($line) ;;
        esac
    done
    (( ${#hints} )) || return 0
    shortcuts_hints=$(print -rl -- $hints | $JQ -Rnc 'reduce (inputs | split("\t")) as $p ({};
        if ($p | length) == 3 then .[$p[1]] = $p[2] else . end)' 2>/dev/null)
    [[ $shortcuts_hints == '{'* ]] || shortcuts_hints='{}'
}

# Write $2 to file $1 in the cache folder, privately: to a new file
# (mktemp) renamed over $1, so a reader never sees half of it. Its inode in
# REPLY; 1 when it could not be written.
cache_write() {
    local tmp
    local -a inode
    REPLY=
    cache_dir || return
    tmp=$(/usr/bin/mktemp $1.XXXXXX 2>/dev/null) || return
    if print -rn -- "$2" >|$tmp 2>/dev/null && zstat -A inode +inode -- $tmp 2>/dev/null \
        && mv -f $tmp $1 2>/dev/null; then
        REPLY=$inode[1]
        return 0
    fi
    rm -f $tmp
    return 1
}

# The helper's cache folder, private to the user (0700): made so, or made
# so again when something left it open to others.
cache_dir() {
    [[ -d $CACHE ]] || mkdir -p -m 700 $CACHE 2>/dev/null || return
    local -a mode
    zstat -A mode +mode -- $CACHE 2>/dev/null || return
    (( (mode[1] & 8#077) == 0 )) || /bin/chmod 700 $CACHE 2>/dev/null
}

# An optional tool ($1: its name), printed; 1 when none is found. Looked
# for in each of TOOL_DIRS (Homebrew on Apple silicon and Intel,
# ~/.local/bin), then at any other paths given ($2...). The same places for
# every tool: pods-control, terminal-notifier, OpenLogi and mullion-helper.
TOOL_DIRS=(/opt/homebrew/bin /usr/local/bin $HOME/.local/bin)
find_tool() {
    local name=$1 candidate
    shift
    for candidate in ${^TOOL_DIRS}/$name "$@"; do
        if [[ -x $candidate ]]; then
            print -r -- $candidate
            return 0
        fi
    done
    return 1
}

# Run a command with its output in a file ($1), stopping it after
# TOOL_TIMEOUT seconds: SIGTERM, then SIGKILL a second later if it ignores
# that. Waits by polling instead of a sleeping watchdog, so no stray sleep
# is left behind when the command ends first. Returns the command's status;
# its errors go to the file TIMED_ERR when set. With JOB_NAME set (a
# background reading in widgets/mullion-helper), the tool's pid is noted in a
# .child file beside the job's run file (JOB_RUN) while it runs, so
# stop_job can signal it at once. The job also ends the tool itself, as at
# the time limit (SIGTERM, then SIGKILL), once its run file is gone, so a
# tool that ignores SIGTERM or started just as the job was stopped does not
# outlive it; and no tool starts once the run file is gone, so a job
# stopped between two tools does not start the next. In the provider's own
# shell the pid is kept in timed_pid instead, for stop() to end: once the
# provider exits, nothing would enforce the time limit any more.
timed_pid=
timed() {
    local out=$1 child=
    shift
    [[ -z ${JOB_RUN:-} || -e $JOB_RUN ]] || return 143
    "$@" >|$out 2>|${TIMED_ERR:-/dev/null} &
    local pid=$! deadline=$(( SECONDS + TOOL_TIMEOUT )) signal=TERM
    if [[ -n ${JOB_NAME:-} ]]; then
        child=${JOB_RUN:+${JOB_RUN%.run}.child}
        child=${child:-$JOBS/$JOB_NAME.child}
        print -r -- $pid >|$child
    elif [[ $ZSH_SUBSHELL == 0 ]]; then
        timed_pid=$pid
    fi
    while kill -0 $pid 2>/dev/null; do
        # Stopped: end it now, as at the time limit.
        if [[ -n ${JOB_RUN:-} && ! -e $JOB_RUN ]] && (( deadline > SECONDS + 1 )); then
            deadline=$SECONDS
        fi
        if (( SECONDS >= deadline )); then
            kill -$signal $pid 2>/dev/null
            [[ $signal == KILL ]] && break
            signal=KILL
            deadline=$(( SECONDS + 1 ))
        fi
        zselect -t 5
    done
    wait $pid 2>/dev/null
    local result=$?
    # Gone, so stop() must not signal a pid the system may hand out again.
    [[ -n $child ]] && rm -f $child
    [[ $timed_pid == $pid ]] && timed_pid=
    return $result
}

# ---- Background readings ----

# Whether a background reading ($1) is still running: its run file is there
# (the job removes it as it ends, so a finished job's pid, which the system
# may hand out again, never counts) and its process is.
job_running() {
    local pid=${job_pid[$1]:-} run=${job_run[$1]:-}
    [[ -n $pid && -n $run && -e $run ]] && kill -0 $pid 2>/dev/null
}

# Start a reading ($1: idevices, logitech or airpods) in the background with
# the function that prints it ($2), unless one is still running. The reading
# is written to a file of this run and renamed, so collect_jobs sees it
# whole or not at all. Every file is this run's own (job_result), and
# collect_jobs takes only the current run's: a job stopped meanwhile hands
# on nothing, even while it is still ending its tool as the next one runs.
start_job() {
    local name=$1 fn=$2
    job_busy $name && return
    local run=$JOBS/$name.${EPOCHREALTIME/./}.run
    : >|$run
    job_run[$name]=$run
    {
        JOB_NAME=$name JOB_RUN=$run
        local tmp=${run%.run}.tmp
        if $fn >|$tmp && [[ -e $run ]]; then
            mv -f $tmp ${run%.run}.json
            # Stopped just now: nothing will collect it.
            [[ -e $run ]] || rm -f ${run%.run}.json
        fi
        rm -f $run $tmp
    } &
    job_pid[$name]=${!} # not $!: zsh stores that literally in an array element
}

# Whether a background reading ($1) is running, or done with its reading
# not collected yet: it may end after collect_jobs ran and before the next
# start, and a new run would replace the reading collect_jobs looks for.
job_busy() {
    local REPLY
    job_running $1 && return
    job_result $1
    [[ -n $REPLY && -s $REPLY ]]
}

# Stop a background reading ($1): its run file goes, so no further tool of
# it starts, the running one is sent SIGTERM now and is killed by the job a
# second later if it ignores that (see timed), and its result, if any, is
# dropped. The job itself is left to end on its own, so something is
# always there to kill a stubborn tool. Only a job still running is
# signalled.
stop_job() {
    local name=$1
    local run=${job_run[$name]:-}
    local child=${run:+${run%.run}.child}
    if job_running $name; then
        rm -f $run
        [[ -n $child && -r $child ]] && kill $(<$child) 2>/dev/null
    fi
    [[ -n $run ]] && rm -f $run ${run%.run}.json
    unset "job_pid[$name]" "job_run[$name]"
}

# The file the current run of a background reading ($1) hands its reading
# on in, in REPLY; empty when none is running or done.
job_result() {
    REPLY=${job_run[$1]:-}
    [[ -n $REPLY ]] && REPLY=${REPLY%.run}.json
}

# Publish the background readings that are done, stamped with the time, so
# the widgets drop a reading the helper stopped renewing (see power.luau).
collect_jobs() {
    local name reading
    job_result airpods
    if [[ -n $REPLY && -s $REPLY ]]; then
        reading=$(<$REPLY)
        rm -f $REPLY
        unset "job_pid[airpods]" "job_run[airpods]"
        airpods_apply "$reading"
    fi
    for name in idevices logitech; do
        job_result $name
        [[ -n $REPLY && -s $REPLY ]] || continue
        # Each job prints one compact JSON object, so the time is added to
        # the text without starting jq. Sent when it changed or every
        # DEVICE_KEEP seconds (publish_kept).
        reading=$(<$REPLY)
        rm -f $REPLY
        unset "job_pid[$name]" "job_run[$name]"
        [[ $reading == '{'*'}' ]] || continue
        stamped $reading
        publish_kept mullion.$name "$REPLY" $DEVICE_KEEP "$reading"
    done
}

# ---- Actions and the loop ----

# result <id> <true|false> <json value>
result() {
    $JQ -cn --arg id "$1" --argjson ok "$2" --argjson value "$3" '["result", $id, $ok, $value]'
}

# A JSON string.
text() {
    $JQ -cn --arg text "$1" '$text'
}

# The parts: without one of them the helper does not run (verify_sources
# said which).
verify_sources
for part in menubar devices airpods meetings hyper; do
    if ! source_ok $part.zsh; then
        rm -rf $JOBS
        trap - EXIT
        exit 1
    fi
    source "$(source_path $part.zsh)"
done
unset part

# An action from the component, ["action", id, name, value]: the AirPods
# actions (see airpods_action), the only ones the orb sends; any other is
# refused.
handle() {
    local id= name= mode= target=
    {
        read -r id
        read -r name
        read -r mode
        # A device's name may start or end with a space.
        IFS= read -r target
    } < <($JQ -r 'select(type == "array" and .[0] == "action") | (.[1] | tostring), (.[2] | tostring),
        ((.[3] | objects | .mode | strings) // ""), ((.[3] | objects | .device | strings) // "")' <<<"$1" 2>/dev/null)
    [[ -n $id ]] || return
    case $name in
        airpods-refresh|airpods-set)
            if [[ -n $airpods_enabled ]]; then
                airpods_action "$id" "$name" "$mode" "$target"
            else
                result "$id" false "$(text "Noise control is turned off")"
            fi
            ;;
        *) result "$id" false "$(text "Unknown action: $name")" ;;
    esac
}

# Every reading that is due.
refresh() {
    collect_jobs
    menubar_refresh
    scratchpad_hints_refresh
    dimming_refresh
    (( SECONDS - hyper_checked >= HYPER_CHECK )) && hyper_start
    if (( SECONDS >= next_idevices )); then
        next_idevices=$(( SECONDS + DEVICE_POLL ))
        # Here, not in the job, so what is found is remembered.
        mh_refresh
        start_job idevices idevices_read
    fi
    if (( SECONDS >= next_logitech )); then
        next_logitech=$(( SECONDS + DEVICE_POLL ))
        start_job logitech logitech_read
    fi
    if [[ -n $airpods_enabled ]] && (( SECONDS >= next_airpods )); then
        # Until the reading arrives; airpods_apply plans the next one.
        next_airpods=$(( SECONDS + AIRPODS_POLL ))
        airpods_start
    fi
    (( SECONDS >= next_meetings )) && meetings_refresh
    meetings_alert
}

# Remove the temporary folders ($1: where they are) that providers which
# are gone left behind, with what they held (calendar rows, which may hold
# passcodes, after a SIGKILL). A folder counts as gone when the pid in its
# pid file no longer runs; one without a pid file (an older helper's, or
# one killed before writing it) only once it was not changed for
# JOBS_STALE seconds, as a live provider changes its folder every minute.
# Only the user's own folders, and never this run's.
JOBS_STALE=3600
jobs_prune() {
    local dir pid
    local -a mtime
    for dir in $1/mullion-helper.*(N/U); do
        [[ $dir == $JOBS ]] && continue
        pid=
        [[ -r $dir/pid ]] && pid=$(<$dir/pid)
        if [[ $pid == <-> ]]; then
            # Only "no such process" means gone: a sandbox may refuse the
            # signal ("operation not permitted") to a live provider.
            [[ $(kill -0 $pid 2>&1) == *"no such process"* ]] || continue
        else
            zstat -A mtime +mtime -- $dir 2>/dev/null || continue
            (( EPOCHSECONDS - mtime[1] >= JOBS_STALE )) || continue
        fi
        rm -rf $dir
    done
}

# Leaving: this run's temporary folder goes. When the provider ends any
# other way than through stop (an error, or exit at start), the Hyper
# watcher is ended and mullion.hyper set off, best effort within
# LOOP_TIMEOUT seconds, so no hint letters stay up.
stopped=
on_exit() {
    if [[ -z $stopped && -n $hyper_announced ]]; then
        hyper_running && kill $hyper_pid 2>/dev/null
        hyper_off
    fi
    rm -rf $JOBS
}

# Stopping: tell the widgets, so tiles do not stay hidden on a stale reading.
# OmniWM closes stdin, then sends SIGTERM: either way, say so first.
# The values are set at once, each within a second, since OmniWM
# kills the provider two seconds after asking it to stop.
stop() {
    # Once only: OmniWM's SIGTERM comes while the end of input is still
    # being handled, and a second run would send every value twice.
    trap '' TERM HUP INT
    stopped=1
    local name REPLY
    local -a sets
    [[ -n $timed_pid ]] && kill $timed_pid 2>/dev/null
    hyper_running && kill $hyper_pid 2>/dev/null
    for name in ${(k)job_pid}; do
        stop_job $name
    done
    # The pair goes with the readings, so the Flex recipe leaves the choice
    # to pods-control.
    airpods_drop_device
    # Device batteries the helper no longer renews go too.
    hyper_off_value
    local -A off=(
        mullion.menubar '{"off":true}'
        mullion.hyper "$REPLY"
        mullion.idevices '{"devices":[]}'
        mullion.logitech '{"devices":[]}'
        mullion.airpods '{"off":true}'
        mullion.dimming '{"off":true}'
    )
    for name in ${(k)off}; do
        TOOL_TIMEOUT=1 timed /dev/null "$CTL" shell set $name "$off[$name]" &
        sets+=$!
    done
    wait $sets 2>/dev/null
    exit 0
}

# The next line from stdin into line, waiting at most $1 seconds. Returns 0
# for a line, 1 when the time is up and 2 at the end of input (OmniShell
# stopped the provider). sysread tells the two apart by its status (4: time
# up, 5: end of input), which read -t cannot; input is kept in inbuf until
# its line is whole.
inbuf=
read_line() {
    local chunk st
    while [[ $inbuf != *$'\n'* ]]; do
        chunk=
        sysread -t $1 -i 0 chunk
        st=$?
        case $st in
            0) inbuf+=$chunk ;;
            4) return 1 ;;
            *)
                # End of input (5) or a read error: a last unterminated line
                # still counts.
                [[ -n $inbuf ]] || return 2
                line=$inbuf
                inbuf=
                return 0
                ;;
        esac
    done
    line=${inbuf%%$'\n'*}
    inbuf=${inbuf#*$'\n'}
    return 0
}

main() {
    if [[ -z $JQ ]]; then
        report "/usr/bin/jq is missing: Mullion helper needs macOS 15 or later"
        exit 1
    fi
    trap stop TERM HUP INT
    jobs_prune ${JOBS:h}
    mh_find
    hyper_start
    refresh
    local line
    local -F refreshed=$SECONDS
    while true; do
        line=
        read_line $MENU_POLL
        case $? in
            0)
                handle "$line"
                # Actions that keep coming would leave no quiet spell for
                # the readings and the meeting alerts.
                if (( SECONDS - refreshed >= MENU_POLL )); then
                    refresh
                    refreshed=$SECONDS
                else
                    collect_jobs
                fi
                ;;
            1)
                refresh
                refreshed=$SECONDS
                ;;
            *) stop ;;
        esac
    done
}

[[ $ZSH_EVAL_CONTEXT == toplevel ]] && main
