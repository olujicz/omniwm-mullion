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
    status-icon.awk 7f32245f72c65cc7ade2326500cb21e4312985e69c85c9002f981b2f66a81394
    shortcuts.awk 5fa22f8999290cedb8473697d90480c4de52b7a42edd04803bf2da3986bfe3c1
    airpods.zsh 54d562bf5a7698cf2d137afc3d6e72ae7f8ae6755e26174d73a95ec7762586d2
    devices.zsh 142d0a0735b58644a5286b4bc424bb4d7a859ca456530b6233d9afad643da014
    hyper.zsh 44b7c21d0236173035c6809044020f24ff09054516f4a0533da17d1ec9f52e90
    meetings.zsh aaf84f4bf791e6569d6558ddc2fe76df6c692f9f2efee441425cf30a847f8e8c
    menubar.zsh 32a5a1959afee2a8b2a1b858fcf0f708bcf6aa4d94d744c61e47fb30262de46d
    meetings.jq 9f788ea66d8514b9be364563bef87a0ee675b05a51b7a42c582aa661fea7e4ff
)
MENU_POLL=3
CTL_TIMEOUT=2
TOOL_TIMEOUT=8
# The private temporary folder, $TMPDIR/mullion-helper.XXXXXXXX. Its pid
# file names the provider that owns it, so a later start can tell a folder
# a killed provider left (see jobs_prune) from a live instance's. By its path,
# as GNU's mktemp, which may come first in PATH, reads -t another way.
JOBS=$(/usr/bin/mktemp -d -t mullion-helper) || exit 1
print -r -- $$ >|$JOBS/pid
trap on_exit EXIT
CTL=/Applications/OmniWM.app/Contents/MacOS/omniwmctl
[[ -x $CTL ]] || CTL=${commands[omniwmctl]:-omniwmctl}
SETTINGS=$HOME/.config/omniwm/settings.luau
HERE=${0:A:h}
CACHE=$HOME/Library/Caches/mullion
# The component's options, read with one jq, a line each:
# modes: the tile modes; only known values are kept.
# quiet: calendars without meeting alerts, lower case, from the
#   quietCalendars option, a list of names.
# airpods_enabled: noise control runs unless the noiseControl option is false.
# hyper_enabled: shortcut hints run unless the shortcutHints option is false.
typeset -a provider_options
provider_options=("${(@f)$($JQ -r '(objects // {}) as $o
    | ($o | with_entries(select(.value == "show" or .value == "hide")) | tojson),
      ([$o.quietCalendars // []
        | if type == "array" then map(strings) else [] end
        | .[] | gsub("^\\s+|\\s+$"; "") | ascii_downcase | select(. != "")] | tojson),
      (if $o.noiseControl == false then "off" else "on" end),
      (if $o.shortcutHints == false then "off" else "on" end)' \
    <<<"${OMNIWM_PROVIDER_OPTIONS:-{\}}" 2>/dev/null)}")
modes=${provider_options[1]:-}
[[ $modes == '{'* ]] || modes='{}'
quiet=${provider_options[2]:-}
[[ $quiet == '['* ]] || quiet='[]'
airpods_enabled=1
[[ ${provider_options[3]:-} == off ]] && airpods_enabled=
hyper_enabled=1
[[ ${provider_options[4]:-} == off ]] && hyper_enabled=
unset provider_options
next_idevices=0
next_logitech=0
next_meetings=0
next_airpods=0
# Background readings by name: the pid, and the run file (start_job).
typeset -A job_pid job_run

# Publish a reading ($1: shell value name) for the widgets. omniwmctl gets
# CTL_TIMEOUT seconds, so a busy OmniWM cannot stall the loop.
publish() {
    TOOL_TIMEOUT=$CTL_TIMEOUT timed /dev/null "$CTL" shell set $1 "$2"
}

# Publish a timed reading ($1: name, $2: the reading, "at" included) only
# when it changed or $3 seconds passed since it was last sent. $4 is what
# is compared: the reading without its "at". Every new text redraws each
# widget that reads the value on every display, so an unchanged reading
# goes out only to stay fresh (widgets drop one older than their STALE,
# which $3 stays well under). Remembered only once sent, so a failed
# publish is tried again at the next pass.
typeset -A sent_same sent_at
publish_kept() {
    if [[ -n ${sent_at[$1]:-} && ${sent_same[$1]:-} == "$4" ]] && (( SECONDS - sent_at[$1] < $3 )); then
        return 0
    fi
    publish $1 "$2" || return 1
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
# copies are what runs, so the file cannot change between check and use.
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

# The helper's cache folder, private to the user (0700): made so, or made
# so again when something left it open to others.
cache_dir() {
    [[ -d $CACHE ]] || mkdir -p -m 700 $CACHE 2>/dev/null || return
    local -a mode
    zstat -A mode +mode -- $CACHE 2>/dev/null || return
    (( (mode[1] & 8#077) == 0 )) || /bin/chmod 700 $CACHE 2>/dev/null
}

# The first executable among the paths given, printed; 1 when none is.
# Empty paths (an unset ${commands[...]}) are skipped.
find_bin() {
    local candidate
    for candidate in "$@"; do
        if [[ -n $candidate && -x $candidate ]]; then
            print -r -- $candidate
            return 0
        fi
    done
    return 1
}

# An optional tool ($1: its name), printed, as find_bin: in each of
# TOOL_DIRS (Homebrew on Apple silicon and Intel, ~/.local/bin), then any
# other paths given ($2...), then PATH (the system's folders only, see
# above) unless TOOL_USE_PATH is empty (the
# tests empty it). The same places for every tool: pods-control,
# terminal-notifier, OpenLogi and mullion-helper.
TOOL_DIRS=(/opt/homebrew/bin /usr/local/bin $HOME/.local/bin)
TOOL_USE_PATH=1
find_tool() {
    local name=$1
    shift
    find_bin ${^TOOL_DIRS}/$name "$@" ${TOOL_USE_PATH:+${commands[$name]:-}}
}

# Run a command with its output in a file ($1), stopping it after
# TOOL_TIMEOUT seconds: SIGTERM, then SIGKILL a second later if it ignores
# that. Waits by polling instead of a sleeping watchdog, so no stray sleep
# is left behind when the command ends first. Returns the command's status;
# its errors go to the file TIMED_ERR when set. With JOB_NAME set (a
# background reading in widgets/helper), the tool's pid is noted in a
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
    job_running $name && return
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
        [[ $reading == '{'*'}' ]] &&
            publish_kept mullion.$name "${reading%\}},\"at\":$EPOCHSECONDS}" $DEVICE_KEEP "$reading"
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
# actions (see airpods_action); any other asks for every reading now. It is
# answered at once, before the readings (the meetings and the menu bar are
# read in the loop, within their timeouts), and the readings arrive when
# they are done.
handle() {
    local id= name= mode= target=
    {
        read -r id
        read -r name
        read -r mode
        read -r target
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
            return
            ;;
    esac
    next_idevices=0
    next_logitech=0
    next_meetings=0
    next_airpods=0
    menubar_read_at=-999
    meetings_key=
    # Every reading is sent again, changed or not.
    sent_at=()
    result "$id" true null
    refresh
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
    if [[ -z $airpods_enabled ]]; then
        # No readings: a pair file an earlier run left goes, so the Flex
        # recipe does not keep naming it.
        airpods_save_device ''
    elif (( SECONDS >= next_airpods )); then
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
            kill -0 $pid 2>/dev/null && continue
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
# CTL_TIMEOUT seconds, so no hint letters stay up.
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
    local name hints_on=false
    local -a sets
    [[ -n $hyper_enabled ]] && hints_on=true
    [[ -n $timed_pid ]] && kill $timed_pid 2>/dev/null
    hyper_running && kill $hyper_pid 2>/dev/null
    for name in ${(k)job_pid}; do
        stop_job $name
    done
    # The pair goes with the readings, so the Flex recipe leaves the choice
    # to pods-control.
    airpods_drop_device
    # Device batteries the helper no longer renews go too.
    local -A off=(
        mullion.menubar '{"off":true}'
        mullion.hyper "{\"enabled\":$hints_on,\"hyper\":false}"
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
    while true; do
        line=
        read_line $MENU_POLL
        case $? in
            0)
                handle "$line"
                collect_jobs
                ;;
            1) refresh ;;
            *) stop ;;
        esac
    done
}

[[ $ZSH_EVAL_CONTEXT == toplevel ]] && main
