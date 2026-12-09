#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# OmniShell provider for the helper component: one program, so Mullion asks
# for one approval. It publishes its readings as shell values (omniwmctl
# shell set: mullion.menubar, mullion.idevices, mullion.logitech,
# mullion.meetings, mullion.hyper and mullion.scratchpadHints), which widgets
# read from ctx.data.vars, since a component's provider state is not visible
# to them:
#
# mullion.menubar, within MENU_POLL seconds of a change, else once a minute:
#   {"autohide": bool, "items": {"wifi": bool, "bluetooth": bool, "omniwm": bool},
#    "modes": {<tile>: "auto" | "always" | "never"}, "at": seconds}
#   autohide: macOS hides the menu bar on the desktop (_HIHideMenuBar, set
#   by Automatically hide and show the menu bar: Always). items: whether Wi-Fi and Bluetooth show in the menu
#   bar (Control Center settings) and whether OmniWM shows its icon
#   (statusBar.showIcon in ~/.config/omniwm/settings.luau). modes: the
#   component's options, from OMNIWM_PROVIDER_OPTIONS (OmniWM restarts the
#   provider when they change); widgets cannot read a component's options
#   either. at: when it was read (Unix seconds); widgets treat a reading over
#   150 s old as gone. When the provider stops it publishes {"off": true},
#   so every tile shows again. It is checked every few seconds, but starts
#   its two processes (defaults) only when a preferences file it reads from
#   changed, or once a minute in case macOS has not written it yet, and
#   reads settings.luau only when it changed.
#
# mullion.idevices, every DEVICE_POLL seconds: the battery of every iPhone
# and iPad that libimobiledevice reaches (brew install libimobiledevice), over
# USB or Wi-Fi:
#   {"error": null | "not-installed", "devices": [{id, name, kind, level, charging}]}
#   A device must have trusted this Mac once over USB; for Wi-Fi, also turn
#   on "Show this iPhone when on Wi-Fi" in Finder. Apple Watches are read
#   through their paired iPhone (kind "watch") with watch-battery.c, built
#   once per provider run into its private temporary folder when the Xcode
#   Command Line Tools are installed (and again when libimobiledevice is
#   upgraded), and checked before every run to be the binary that was built
#   (see watches). A device's name and kind are read once per run; only the
#   battery is read every poll.
#   Devices over Wi-Fi are read every WIFI_POLL seconds, as each read wakes
#   the device's radio.
#
# mullion.logitech, every DEVICE_POLL seconds: the batteries of the Logitech
# devices OpenLogi (brew install --cask openlogi) sees, through its JSON API
# (openlogi api devices); the OpenLogi app must be running:
#   {"error": null | "not-installed" | "not-running", "devices": [{name, kind, level, charging}]}
#
# Both device readings run in the background (start_job), so a device that
# drops off Wi-Fi delays neither the menu bar, meeting alerts nor actions.
#
# mullion.meetings, every MEETING_POLL seconds: the video-call link of each
# meeting from 15 minutes ago to 36 hours ahead, read from macOS Calendar's
# database (OmniWM's Full Disk Access covers this helper), for the calendar
# panel's Join buttons:
#   {"at": seconds, "meetings": [{start, finish, title, calendar, url}]}
#   When the database cannot be read, the reading says so, with no meetings:
#   {"at": seconds, "error": "no-access" | "query-failed", "meetings": []}
#   no-access: OmniWM's Full Disk Access does not reach the helper;
#   query-failed: the query or meetings.jq failed.
#   start, finish: Unix seconds, as OmniWM's calendar events give them. A
#   minute before each one starts, the helper shows Signpost's alert, a
#   large card with Join in the middle of every display (needs Signpost
#   0.8: github.com/olujicz/omniwm-signpost), or without it a macOS
#   notification (click to join with terminal-notifier). The card shows one
#   meeting: others starting at the same time get a notification. url: see
#   meetings.jq (at most 50 meetings). Cancelled and all-day events, and
#   meetings you declined, are left out (see calendar_filters). calendar: the
#   calendar's name; meetings in the calendars named in the quietCalendars
#   option (a list of names, any case; an older comma-separated string still
#   works) keep their Join button but get no alert. Meetings already alerted
#   are remembered in $CACHE/alerted for a day, so a restart of the provider
#   (OmniWM restarts it when an option changes) does not alert again; the
#   file is read and written under a lock, so two helper instances (two bars
#   or profiles) alert each meeting once.
#
# AirPods noise control, for the orb the helper draws on the bar
# (lib/mullion/airpods.luau): sent as the provider's "mode" state and in the
# answers to its actions. pods-control (brew install raulgg/tap/pods-control) is read every
# AIRPODS_POLL seconds while AirPods are connected, only every
# AIRPODS_IDLE_POLL seconds while not (the helper sends airpods-refresh when
# AirPods connect or become the sound output, so they show at once), and every
# AIRPODS_MISSING_POLL seconds while it is not installed, in the background
# like the device readings:
#   {"device": name, "mode": id, "modes": [id], "error": null | "not-installed" | ..., "at": seconds}
# Actions: airpods-refresh {device?} reads it now, airpods-set {mode, device?}
# switches the mode. The device name is remembered and passed on, which
# matters when more than one pair is connected. Turned off (no pods-control
# runs) when noise control is off in the options.
#
# libimobiledevice, OpenLogi and pods-control are optional and looked up again now and then
# while missing, so installing them later works without restarting OmniWM.
# Protocol: JSON Lines over stdin/stdout, built and parsed with jq (macOS 15
# and later ship /usr/bin/jq; without any jq the provider reports an error
# and exits). Shell values are published with omniwmctl; only the AirPods
# "mode" goes out as provider state, plus "error" for a problem the
# provider cannot work around.
#
# OmniWM's approval covers this file's bytes only, so the files it loads
# (status-icon.awk, meetings.jq, watch-battery.c, watch-hyper.c) are copied into the
# private temporary folder at start and used only when their SHA-256 matches
# SOURCE_SHA256 below; a changed file is reported as the "error" state.
# After editing one of them, update its hash here (tests/helper.test.zsh
# checks they match).
#
# tests/helper.test.zsh sources this file: the loop at the end runs only when
# it is run as a program.

setopt no_unset pipe_fail
typeset -F SECONDS
zmodload zsh/datetime
zmodload zsh/zselect
zmodload zsh/system

zmodload -F zsh/stat b:zstat
# Built-in rm, mv and mkdir: the loop and the background readings use them
# often, and each external one would start a process.
zmodload -F zsh/files b:rm b:mv b:mkdir

JQ=/usr/bin/jq
[[ -x $JQ ]] || JQ=${commands[jq]:-}
typeset -A SOURCE_SHA256=(
    status-icon.awk 5aa01035ba4797970b53a0c1d78c0b544332684276e54165c7224c72d6dd52f1
    meetings.jq 85a8f6c2cbf54e46e7fad35300789f1121b30bf9b5649dfc257f6bbe5547a09f
    watch-battery.c d2451c9a92c32e9faa9d98f5392d9a57547139a7cbff69dfef1c9fb0fc1ce4c7
    watch-hyper.c 7bc12fbacebf9d723bfdca85f9be0519ecf666444e94099dac5d2647c2beb505
)
MENU_POLL=3
MENU_FILES=($HOME/Library/Preferences/com.apple.controlcenter.plist
    $HOME/Library/Preferences/.GlobalPreferences.plist)
WIFI_POLL=180
CTL_TIMEOUT=2
DEVICE_POLL=60 # also how often a missing tool is looked for again
TOOL_TIMEOUT=8
MEETING_POLL=60
ALERT_BEFORE=60
ALERT_AFTER=60
SIGNPOST_TRIES=3 # passes that try Signpost's card before a notification
meeting_reading='{"meetings":[]}'
typeset -a meeting_starts
typeset -A alerted alert_tries job_pid job_run
CALENDAR_DB="$HOME/Library/Group Containers/group.com.apple.calendar/Calendar.sqlitedb"
calendar_where=
calendar_join=
calendar_name="''"
calendar_checked=
JOBS=$(mktemp -d -t mullion-helper) || exit 1
trap 'rm -rf $JOBS' EXIT
ID_OUTPUT=$JOBS/idevices.out
LG_OUTPUT=$JOBS/logitech.out
CTL=/Applications/OmniWM.app/Contents/MacOS/omniwmctl
SIGNPOST_VERSION=$HOME/.config/omniwm/shell/widgets/signpost/version.luau
autoload -Uz is-at-least
[[ -x $CTL ]] || CTL=${commands[omniwmctl]:-omniwmctl}
SETTINGS=$HOME/.config/omniwm/settings.luau
HERE=${0:A:h}
CACHE=$HOME/Library/Caches/mullion
HELPER=$JOBS/watch-battery
HYPER_HELPER=$JOBS/watch-hyper
hyper_pid=
hyper_failed=
helper_key=
helper_hash=
helper_stamp=
helper_failed=
last_menubar=
menubar_at=0
menubar_files=
menubar_read_at=-999
# Tile modes from the component's options; only known values are kept.
modes=$($JQ -c 'objects | with_entries(select(.value == "auto" or .value == "always" or .value == "never"))' \
    <<<"${OMNIWM_PROVIDER_OPTIONS:-{\}}" 2>/dev/null)
[[ -n $modes ]] || modes='{}'
# Calendars without meeting alerts, lower case, from the quietCalendars
# option: a list of names, or (as older versions stored it) one
# comma-separated string.
quiet=$($JQ -c '[(objects | .quietCalendars) // []
    | if type == "string" then split(",") elif type == "array" then map(strings) else [] end
    | .[] | gsub("^\\s+|\\s+$"; "") | ascii_downcase | select(. != "")]' \
    <<<"${OMNIWM_PROVIDER_OPTIONS:-{\}}" 2>/dev/null)
[[ -n $quiet ]] || quiet='[]'
next_idevices=0
next_logitech=0
next_meetings=0
next_airpods=0
AIRPODS_POLL=10
AIRPODS_IDLE_POLL=60
AIRPODS_MISSING_POLL=300
AIRPODS_TIMEOUT=5
AP_OUTPUT=$JOBS/airpods.out
airpods_device=
# Noise control runs unless the noiseControl option is false.
airpods_enabled=$($JQ -r 'if (objects | .noiseControl == false) then "" else "1" end' \
    <<<"${OMNIWM_PROVIDER_OPTIONS:-{\}}" 2>/dev/null)
# Shortcut hints run unless the shortcutHints option is false.
hyper_enabled=$($JQ -r 'if (objects | .shortcutHints == false) then "" else "1" end' \
    <<<"${OMNIWM_PROVIDER_OPTIONS:-{\}}" 2>/dev/null)

# Publish a reading ($1: shell value name) for the widgets. omniwmctl gets
# CTL_TIMEOUT seconds, so a busy OmniWM cannot stall the loop.
publish() {
    TOOL_TIMEOUT=$CTL_TIMEOUT timed /dev/null "$CTL" shell set $1 "$2"
}

# Report a problem the provider cannot work around ($1: plain text without
# quotes or backslashes) as its "error" state, which OmniShell keeps for
# the component. Built without jq, which may be the problem.
report() {
    print -r -- "[\"state\",\"error\",\"$1\"]"
}

# ---- The files this program loads ----

# Copy each file this program loads into the private temporary folder and
# keep the copy only when its SHA-256 is the one in SOURCE_SHA256; the
# copies are what runs, so the file cannot change between check and use.
# A file that does not match is reported and not used. Runs once, at start
# (main), before anything reads source_ok.
typeset -A source_state
verify_sources() {
    local name copy sum
    mkdir -p $JOBS/src || return
    for name in ${(k)SOURCE_SHA256}; do
        copy=$JOBS/src/$name
        sum=
        cp -f $HERE/$name $copy 2>/dev/null && sum=$(/usr/bin/shasum -a 256 $copy 2>/dev/null)
        if [[ -n $sum && ${sum%% *} == $SOURCE_SHA256[$name] ]]; then
            source_state[$name]=ok
        else
            source_state[$name]=bad
            rm -f $copy
            report "$name is not the file this helper was approved with: reinstall Mullion"
        fi
    done
}

# Whether a loaded file ($1) passed verify_sources, and where its copy is.
source_ok() {
    [[ ${source_state[$1]:-} == ok ]]
}
source_path() {
    print -r -- $JOBS/src/$1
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

# Run a command with its output in a file ($1), stopping it after
# TOOL_TIMEOUT seconds: SIGTERM, then SIGKILL a second later if it ignores
# that. Waits by polling instead of a sleeping watchdog, so no stray sleep
# is left behind when the command ends first. Returns the command's status;
# its errors go to the file TIMED_ERR when set. With JOB_NAME set (a
# background reading in widgets/helper), the tool's pid is noted in
# $JOBS/$JOB_NAME.child while it runs, so the provider's stop() can end it
# too, and no tool starts once the job's run file (JOB_RUN) is gone: a job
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
        child=$JOBS/$JOB_NAME.child
        print -r -- $pid >|$child
    elif [[ $ZSH_SUBSHELL == 0 ]]; then
        timed_pid=$pid
    fi
    while kill -0 $pid 2>/dev/null; do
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
# is written to a file and renamed, so collect_jobs sees it whole or not at
# all; a job stopped meanwhile (its run file gone) hands on nothing.
start_job() {
    local name=$1 fn=$2
    job_running $name && return
    local run=$JOBS/$name.${EPOCHREALTIME/./}.run
    : >|$run
    job_run[$name]=$run
    {
        JOB_NAME=$name JOB_RUN=$run
        $fn >|$JOBS/$name.tmp && [[ -e $run ]] && mv -f $JOBS/$name.tmp $JOBS/$name.json
        rm -f $run
    } &
    job_pid[$name]=${!} # not $!: zsh stores that literally in an array element
}

# Stop a background reading ($1): no further tool of it starts, the running
# one ends, and its result, if any, is dropped. Only a job still running is
# signalled.
stop_job() {
    local name=$1
    if job_running $name; then
        kill ${job_pid[$name]} 2>/dev/null
        [[ -r $JOBS/$name.child ]] && kill $(<$JOBS/$name.child) 2>/dev/null
    fi
    [[ -n ${job_run[$name]:-} ]] && rm -f ${job_run[$name]}
    rm -f $JOBS/$name.json $JOBS/$name.child
    unset "job_pid[$name]" "job_run[$name]"
}

# Publish the background readings that are done, stamped with the time, so
# the widgets drop a reading the helper stopped renewing (see power.luau).
collect_jobs() {
    local name reading
    if [[ -s $JOBS/airpods.json ]]; then
        reading=$(<$JOBS/airpods.json)
        rm -f $JOBS/airpods.json
        unset "job_pid[airpods]" "job_run[airpods]"
        airpods_apply "$reading"
    fi
    for name in idevices logitech; do
        [[ -s $JOBS/$name.json ]] || continue
        # Each job prints one compact JSON object, so the time is added to
        # the text without starting jq.
        reading=$(<$JOBS/$name.json)
        [[ $reading == '{'*'}' ]] && reading="${reading%\}},\"at\":$EPOCHSECONDS}" || reading=
        rm -f $JOBS/$name.json
        unset "job_pid[$name]" "job_run[$name]"
        [[ -n $reading ]] && publish mullion.$name "$reading"
    done
}

# ---- Menu bar ----

# Whether the Control Center defaults ($1, as `defaults read` prints them)
# show an item ($2); missing counts as the given default ($3).
cc_flag() {
    local line=${(M)${(f)1}:#*\"NSStatusItem VisibleCC $2\" = *}
    if [[ -z $line ]]; then
        print -r -- $3
    elif [[ $line == *'= 1;'* || $line == *'= true;'* ]]; then
        print true
    else
        print false
    fi
}

# A cache key for file $1 in REPLY: its modification time and size, or empty
# when it is missing. The time counts whole seconds, so two writes within
# one second would leave a key on the time alone stale; the size catches most.
file_key() {
    local -A st
    REPLY=
    zstat -H st -- $1 2>/dev/null && REPLY="$st[mtime] $st[size]"
}

# OmniWM's statusBar.showIcon, true unless set to false. Reads the statusBar
# table by brace depth, so a one-line table and nested tables both count;
# comments are ignored. Sets icon_value; cached until settings.luau
# changes (see file_key). Runs in the provider itself (not in $( )), so the
# cache lasts.
icon_key=
icon_value=true
omniwm_icon() {
    local REPLY
    file_key $SETTINGS
    if [[ -z $REPLY ]]; then
        icon_key=
        icon_value=true
        return
    fi
    if [[ $REPLY != $icon_key ]]; then
        icon_value=
        source_ok status-icon.awk && icon_value=$(awk -f $(source_path status-icon.awk) $SETTINGS 2>/dev/null)
        [[ $icon_value == (true|false) ]] || icon_value=true
        icon_key=$REPLY
    fi
}

# The modification times of the files the menu bar reading comes from (the
# Control Center and global preferences, settings.luau), 0 for a missing
# one, in REPLY, without starting a process.
menubar_stamp() {
    local file
    REPLY=
    local -a mtime
    for file in $MENU_FILES $SETTINGS; do
        mtime=()
        zstat -A mtime +mtime -- $file 2>/dev/null
        REPLY+="${mtime[1]:-0} "
    done
}

# The menu bar reading, when a file it comes from changed or a minute has
# passed: macOS may hold a preference change in memory a while before it
# writes the file.
menubar_refresh() {
    local REPLY
    menubar_stamp
    [[ $REPLY == "$menubar_files" ]] && (( SECONDS - menubar_read_at < 60 )) && return
    menubar_files=$REPLY
    menubar_read_at=$SECONDS
    local cc autohide reading
    # Within CTL_TIMEOUT seconds each, like omniwmctl: this runs in the loop,
    # so a stuck defaults would hold up actions and meeting alerts.
    TOOL_TIMEOUT=$CTL_TIMEOUT timed $JOBS/defaults.out defaults read com.apple.controlcenter
    cc=$(<$JOBS/defaults.out)
    TOOL_TIMEOUT=$CTL_TIMEOUT timed $JOBS/defaults.out defaults read -g _HIHideMenuBar
    autohide=$(<$JOBS/defaults.out)
    [[ $autohide == (1|true) ]] && autohide=true || autohide=false
    omniwm_icon
    reading="{\"autohide\":$autohide,\"items\":{\"wifi\":$(cc_flag "$cc" WiFi true),\"bluetooth\":$(cc_flag "$cc" Bluetooth false),\"omniwm\":$icon_value},\"modes\":$modes}"
    # Unchanged readings go out once a minute too, in case the value was cleared.
    [[ $reading == "$last_menubar" ]] && (( SECONDS - menubar_at < 60 )) && return
    last_menubar=$reading
    menubar_at=$SECONDS
    publish mullion.menubar "${reading%\}},\"at\":$EPOCHSECONDS}"
}

# ---- iPhone, iPad and Apple Watch (libimobiledevice) ----

# libimobiledevice is optional and looked up again on every read while
# missing, so installing it later works without restarting OmniWM.
BIN=
find_tools() {
    [[ -n $BIN && -x $BIN/ideviceinfo && -x $BIN/idevice_id ]] && return
    local tool
    BIN=
    tool=$(find_bin /opt/homebrew/bin/ideviceinfo /usr/local/bin/ideviceinfo $HOME/.local/bin/ideviceinfo \
        ${commands[ideviceinfo]:-}) || return
    [[ -x ${tool:h}/idevice_id ]] && BIN=${tool:h}
}

# Build the watch helper against the libimobiledevice found, into the
# private temporary folder, from the verified copy of watch-battery.c (see
# verify_sources). Runs in the provider itself, before the idevices reading
# starts, so what it builds is remembered: built again only when either
# library changes (an upgrade moves them to a new Cellar path), and a failed
# build is not retried for the same libraries until the provider restarts,
# so installing the Command Line Tools later works after OmniWM restarts.
# The binary's SHA-256 is kept in helper_hash, and its file identity (see
# helper_identity) in helper_stamp; watches checks them before each run.
# Returns 0 when the helper is ready.
watch_helper() {
    [[ -n $BIN ]] && source_ok watch-battery.c || return 1
    local src=$(source_path watch-battery.c) prefix=${BIN:h}
    local imd=$prefix/lib/libimobiledevice-1.0.dylib plist=$prefix/lib/libplist-2.0.dylib
    [[ -r $src && -e $imd && -e $plist && -r $prefix/include/libimobiledevice/companion_proxy.h ]] || return 1
    local key="${imd:A} ${plist:A}"
    [[ $key == $helper_key && -n $helper_hash && -x $HELPER ]] && return 0
    [[ $key == $helper_failed ]] && return 1
    helper_key=
    helper_hash=
    helper_stamp=
    # Without the Command Line Tools, /usr/bin/clang would offer to install
    # them in a dialog: check first.
    if xcode-select -p >/dev/null 2>&1 && TOOL_TIMEOUT=60 timed /dev/null /usr/bin/clang -O2 \
        -I$prefix/include -L$prefix/lib -limobiledevice-1.0 -lplist-2.0 -o $HELPER $src; then
        helper_identity
        helper_stamp=$REPLY
        helper_hash=$(/usr/bin/shasum -a 256 $HELPER 2>/dev/null)
        helper_hash=${helper_hash%% *}
        if [[ -n $helper_hash ]]; then
            helper_key=$key
            return 0
        fi
    fi
    rm -f $HELPER
    helper_failed=$key
    return 1
}

# The watch helper's file identity in REPLY, without starting a process:
# inode, change time, modification time and size, empty when it is gone.
# Writing the file or replacing it changes the change time or the inode,
# and neither can be set back by hand (touch sets only the modification
# time), so an unchanged identity means unchanged bytes.
helper_identity() {
    local -A st
    REPLY=
    zstat -H st -- $HELPER 2>/dev/null && REPLY="$st[inode] $st[ctime] $st[mtime] $st[size]"
}

# Watches paired with one iPhone, as JSON lines. $2: -n for Wi-Fi. The
# helper runs only while it is the binary that was built: with the file
# identity noted at build time its SHA-256 is not read again (shasum is a
# Perl script, slow to start on every poll); with any other, only when the
# SHA-256 is still the one it was built with.
watches() {
    local id=$1 net=$2 udid name level charging sum REPLY
    [[ -n $helper_hash ]] || return
    helper_identity
    if [[ -z $REPLY || $REPLY != $helper_stamp ]]; then
        sum=$(/usr/bin/shasum -a 256 $HELPER 2>/dev/null)
        [[ ${sum%% *} == $helper_hash ]] || return
    fi
    local -a via=()
    [[ -n $net ]] && via=(-n)
    local out=$(BIN=${HELPER:h} run ${HELPER:t} $via $id)
    while IFS=$'\t' read -r udid name level charging; do
        [[ -n $udid && $level == <-> ]] || continue
        $JQ -cn --arg id $udid --arg name "$name" --argjson level $level \
            --argjson charging $([[ $charging == 1 ]] && print true || print false) \
            '{id: $id, name: $name, kind: "watch", level: $level, charging: $charging}'
    done <<<"$out"
}

# Run a libimobiledevice tool and print its output; a run over TOOL_TIMEOUT
# seconds is stopped, so an iPhone that drops off Wi-Fi cannot stall the read.
run() {
    timed $ID_OUTPUT "$BIN/$1" "${@:2}"
    print -r -- "$(<$ID_OUTPUT)"
}

# One device as JSON, or nothing when it does not answer. $2: -n for Wi-Fi.
# Its name and kind do not change, so they are read once per provider run
# and kept in $JOBS/devices (this runs in the background job); every later
# read asks only for the battery.
device() {
    local id=$1 net=$2 name= kind=
    local -a via=()
    [[ -n $net ]] && via=(-n)
    local battery=$(run ideviceinfo $via -u $id -q com.apple.mobile.battery)
    local level=${${(M)${(f)battery}:#BatteryCurrentCapacity: *}#*: }
    [[ $level == <-> ]] || return
    local charging=${${(M)${(f)battery}:#BatteryIsCharging: *}#*: }
    local known=$JOBS/devices/${id//\//_}
    if [[ -r $known ]]; then
        IFS=$'\t' read -r name kind <$known
    else
        name=$(run ideviceinfo $via -u $id -k DeviceName)
        kind=$(run ideviceinfo $via -u $id -k DeviceClass)
        # Only a full answer is kept: a lookup that timed out would leave
        # the device named after its kind ("iPhone") for the whole run.
        if [[ -n $name && -n $kind ]]; then
            mkdir -p $JOBS/devices && print -r -- "${name//$'\t'/ }"$'\t'"$kind" >|$known
        fi
    fi
    $JQ -cn --arg id $id --arg name "${name:-$kind}" --arg kind "$kind" --argjson level $level \
        --argjson charging $([[ $charging == true ]] && print true || print false) \
        '{id: $id, name: $name, kind: ($kind | ascii_downcase), level: $level, charging: $charging}'
}

# The devices (and their watches) on one route ($1: -l for USB, -n for
# Wi-Fi), as JSON lines; ids in the seen array are skipped and added.
devices_on() {
    local route=$1 net= id line
    [[ $route == -n ]] && net=-n
    for id in ${(f)"$(run idevice_id $route)"}; do
        [[ -n $id && -z ${seen[$id]:-} ]] || continue
        line=$(device $id "$net") && [[ -n $line ]] || continue
        seen[$id]=1
        print -r -- $line
        [[ $line == *'"kind":"iphone"'* ]] && watches $id "$net"
    done
}

# The idevices reading (runs in the background, see start_job). Devices on
# Wi-Fi are read every WIFI_POLL seconds; in between, their last lines (in
# $JOBS/wifi.lines) stand in, unless one of them is now on USB. The ids
# read over USB are kept in $JOBS/usb.ids for the next reading.
idevices_read() {
    if [[ -z $BIN ]]; then
        print -r -- '{"error":"not-installed","devices":[]}'
        return
    fi
    local -A seen
    local -a found wifi mtime usb
    local line id
    # USB first: it answers faster and also works without Wi-Fi sync.
    found=(${(f)"$(devices_on -l)"})
    for line in $found; do
        id=${${line#*\"id\":\"}%%\"*}
        seen[$id]=1
        [[ $line == *'"kind":"watch"'* ]] || usb+=$id
    done
    # A device just unplugged from USB is in neither list: the Wi-Fi lines
    # were read while it was on USB, so they skip it. Read Wi-Fi again now
    # rather than leave it out until they are WIFI_POLL seconds old.
    if [[ -r $JOBS/usb.ids ]]; then
        for id in ${(f)"$(<$JOBS/usb.ids)"}; do
            [[ -n $id && -z ${seen[$id]:-} ]] && { rm -f $JOBS/wifi.lines; break }
        done
    fi
    print -rl -- $usb >|$JOBS/usb.ids
    zstat -A mtime +mtime -- $JOBS/wifi.lines 2>/dev/null
    if (( ${mtime[1]:-0} && EPOCHSECONDS - mtime[1] < WIFI_POLL )); then
        for line in ${(f)"$(<$JOBS/wifi.lines)"}; do
            id=${${line#*\"id\":\"}%%\"*}
            [[ -n $line && -z ${seen[$id]:-} ]] && wifi+=$line
        done
    else
        wifi=(${(f)"$(devices_on -n)"})
        print -rl -- $wifi >|$JOBS/wifi.lines
    fi
    found+=($wifi)
    print -rl -- $found | $JQ -cs 'map(select(type == "object")) | {error: null, devices: .}'
}

# ---- Logitech (OpenLogi) ----

# OpenLogi is optional and looked up again on every read while missing, so
# installing it later works without restarting OmniWM.
OPENLOGI=
find_openlogi() {
    [[ -n $OPENLOGI && -x $OPENLOGI ]] && return
    OPENLOGI=$(find_bin /opt/homebrew/bin/openlogi /usr/local/bin/openlogi \
        /Applications/OpenLogi.app/Contents/MacOS/openlogi ${commands[openlogi]:-}) || OPENLOGI=
}

# The logitech reading (runs in the background, see start_job).
logitech_read() {
    find_openlogi
    if [[ -z $OPENLOGI ]]; then
        print -r -- '{"error":"not-installed","devices":[]}'
        return
    fi
    timed $LG_OUTPUT "$OPENLOGI" api devices
    # Online devices with a battery. Without a percentage, the coarse level
    # stands in for one.
    local reading
    reading=$($JQ -c 'if .ok == true then {error: null, devices: [.data.devices[]?
            | select(.online == true and .battery != null)
            | {name: (.name // "Logitech"), kind: (.kind // "other"),
               level: (.battery.percentage // ({full: 100, good: 60, low: 15, critical: 5}[.battery.level // ""])),
               charging: (.battery.status == "charging")}
            | select(.level != null)]}
        else {error: "not-running", devices: []} end' <$LG_OUTPUT 2>/dev/null)
    [[ -n $reading ]] || reading='{"error":"not-running","devices":[]}'
    print -r -- $reading
}

# ---- AirPods noise control (pods-control) ----

PODS=
find_pods() {
    [[ -n $PODS && -x $PODS ]] && return
    PODS=$(find_bin /opt/homebrew/bin/pods-control /usr/local/bin/pods-control \
        $HOME/.local/bin/pods-control ${commands[pods-control]:-}) || PODS=
}

# Run pods-control with --json for the remembered pair and print what it
# printed, or a JSON error object when it is not installed. A run over
# AIRPODS_TIMEOUT seconds is stopped (see timed), so a hung Bluetooth query
# cannot stall the reading.
pods_raw() {
    find_pods
    if [[ -z $PODS ]]; then
        print -r -- '{"result":"error","error":"not-installed"}'
        return
    fi
    local -a target=()
    [[ -n $airpods_device ]] && target=(--device "$airpods_device")
    TOOL_TIMEOUT=$AIRPODS_TIMEOUT timed $AP_OUTPUT "$PODS" "${target[@]}" "$@" --json
    print -r -- "$(<$AP_OUTPUT)"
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
    print -r -- $out
}

# Hand a mode reading ($1) to the component, and plan the next one: soon
# while AirPods answer, rarely while none are connected (the pill sends
# airpods-refresh when they connect) or pods-control is missing. One jq.
airpods_state='{}'
airpods_apply() {
    local -a out
    out=("${(@f)$($JQ -r 'objects | (["state", "mode", .] | tojson), (.error // "" | tostring)' \
        <<<"$1" 2>/dev/null)}")
    [[ ${out[1]:-} == '["state",'* ]] || return
    airpods_state=$1
    print -r -- $out[1]
    local wait
    case ${out[2]:-} in
        '') wait=$AIRPODS_POLL ;;
        not-installed) wait=$AIRPODS_MISSING_POLL ;;
        *) wait=$AIRPODS_IDLE_POLL ;;
    esac
    next_airpods=$(( SECONDS + wait ))
}

# An AirPods action ($1: id, $2: name, $3: mode, $4: device). A background
# reading still running is stopped first, so it cannot hand on an older mode
# after this one.
airpods_action() {
    local id=$1 name=$2 mode=$3
    [[ -n $4 ]] && airpods_device=$4
    stop_job airpods
    case $name in
        airpods-refresh)
            airpods_apply "$(airpods_read)"
            result "$id" true "$airpods_state"
            ;;
        airpods-set)
            case $mode in
                off|transparency|adaptive|noise-cancellation) ;;
                *)
                    result "$id" false "$(text "Unknown mode: $mode")"
                    return
                    ;;
            esac
            local data
            data=$(pods listening-mode set "$mode")
            airpods_apply "$(airpods_read)"
            if [[ $($JQ -r '.result' <<<"$data") == ok ]]; then
                result "$id" true "$airpods_state"
            else
                result "$id" false "$(text "$($JQ -r '.error // "Could not change the mode"' <<<"$data")")"
            fi
            ;;
    esac
}

# result <id> <true|false> <json value>
result() {
    $JQ -cn --arg id "$1" --argjson ok "$2" --argjson value "$3" '["result", $id, $ok, $value]'
}

# A JSON string.
text() {
    $JQ -cn --arg text "$1" '$text'
}

# ---- Meeting links (macOS Calendar) ----

# Core Data dates count from 2001-01-01.
APPLE_EPOCH=978307200

# Query Calendar's database read-only ($1: SQL; the rest: sqlite3 options).
calendar_sql() {
    local sql=$1
    shift
    # A busy timeout, so a moment's lock while Calendar writes is waited out
    # instead of reading as a failed query.
    /usr/bin/sqlite3 -readonly -cmd '.timeout 2000' "$@" "file:$CALENDAR_DB?mode=ro" "$sql"
}

# The conditions that leave out cancelled and all-day events and meetings
# you declined, for the columns this Calendar database has (Apple does not
# document it): CalendarItem.status 3 is cancelled and Participant.status 3
# is declined, as EKEventStatus and EKParticipantStatus number them. Read
# once per provider run.
calendar_filters() {
    local item participant calendar
    item=" $(calendar_sql "select group_concat(name, ' ') from pragma_table_info('CalendarItem')" 2>/dev/null) "
    participant=" $(calendar_sql "select group_concat(name, ' ') from pragma_table_info('Participant')" 2>/dev/null) "
    calendar=" $(calendar_sql "select group_concat(name, ' ') from pragma_table_info('Calendar')" 2>/dev/null) "
    calendar_where=
    calendar_join=
    calendar_name="''"
    if [[ $item == *' calendar_id '* && $calendar == *' title '* ]]; then
        calendar_join="left join Calendar cal on cal.ROWID = ci.calendar_id"
        calendar_name="coalesce(cal.title, '')"
    fi
    [[ $item == *' all_day '* ]] && calendar_where+=" and coalesce(ci.all_day, 0) = 0"
    [[ $item == *' status '* ]] && calendar_where+=" and coalesce(ci.status, 0) != 3"
    if [[ $item == *' self_attendee_id '* && $participant == *' status '* ]]; then
        calendar_where+=" and not exists (select 1 from Participant p where p.ROWID = ci.self_attendee_id and p.status = 3)"
    fi
    # Only once the columns were read: a locked database at the first read
    # must not leave the filters out for the rest of the run.
    [[ $item == *[a-z]* ]] && calendar_checked=1
}

# A reading that says the meetings cannot be read ($1: no-access or
# query-failed). Alerts go on from the last good reading meanwhile.
meetings_failed() {
    publish mullion.meetings "{\"at\":$EPOCHSECONDS,\"error\":\"$1\",\"meetings\":[]}"
}

# Calendar's database cannot be read: no-access when macOS refuses it (no
# Full Disk Access for the helper) or it is not there, else query-failed.
# $1: sqlite3's error output.
meetings_error() {
    if [[ ! -e $CALENDAR_DB || $1 == *(authoriz|ermission|unable to open|not permitted)* ]]; then
        print -r -- no-access
    else
        print -r -- query-failed
    fi
}

meetings_refresh() {
    next_meetings=$(( SECONDS + MEETING_POLL ))
    if [[ ! -r $CALENDAR_DB ]]; then
        meeting_reading="{\"at\":$EPOCHSECONDS,\"meetings\":[]}"
        meeting_starts=()
        meetings_failed no-access
        return
    fi
    if ! source_ok meetings.jq; then
        meetings_failed query-failed
        return
    fi
    [[ -n $calendar_checked ]] || calendar_filters
    # From 12 hours back, so a meeting that is still on keeps its Join
    # button until it ends (meetings.jq drops the finished ones).
    local from=$(( EPOCHSECONDS - 12 * 3600 - APPLE_EPOCH )) to=$(( EPOCHSECONDS + 36 * 3600 - APPLE_EPOCH ))
    # Occurrences, so repeating meetings count too, with the text a link can
    # be in. Read-only: Calendar keeps writing the database meanwhile.
    local rows
    rows=$(calendar_sql "
        select cast(coalesce(oc.occurrence_start_date, oc.occurrence_date) + $APPLE_EPOCH as integer) as start,
            cast(coalesce(oc.occurrence_start_date, oc.occurrence_date) + $APPLE_EPOCH
                + coalesce(ci.end_date - ci.start_date, 0) as integer) as finish,
            ci.summary as title,
            $calendar_name as calendar,
            coalesce(ci.conference_url, '') || ' ' || coalesce(ci.conference_url_detected, '') || ' ' ||
            coalesce(ci.url, '') || ' ' || coalesce(l.title, '') || ' ' || coalesce(ci.description, '') as text
        from OccurrenceCache oc
        join CalendarItem ci on ci.ROWID = oc.event_id
        left join Location l on l.ROWID = ci.location_id
        $calendar_join
        where coalesce(oc.occurrence_start_date, oc.occurrence_date) between $from and $to$calendar_where" \
        -json 2>|$JOBS/calendar.err)
    if (( $? )); then
        meetings_failed $(meetings_error "$(<$JOBS/calendar.err)")
        return
    fi
    local reading
    reading=$($JQ -c --argjson at $EPOCHSECONDS -f $(source_path meetings.jq) <<<"${rows:-[]}" 2>/dev/null)
    if [[ -z $reading ]]; then
        meetings_failed query-failed
        return
    fi
    publish mullion.meetings "$reading"
    meeting_reading=$reading
    # The alert keys ("<start> <link>", as meetings_due makes them) of the
    # meetings that may alert: quiet calendars are left out.
    meeting_starts=(${(f)"$($JQ -r --argjson quiet "$quiet" '.meetings[]
        | select((.calendar // "" | ascii_downcase) as $c | $quiet | index($c) | not)
        | "\(.start) \(.url // "")"' <<<"$reading" 2>/dev/null)"})
}

# Whether the installed Signpost has the alert (0.8 and later). An older one
# answers the trigger as done without showing anything, so its exit code
# cannot tell. The version is the first quoted version number in the file.
signpost_alerts() {
    [[ -r $SIGNPOST_VERSION && $(<$SIGNPOST_VERSION) =~ "[\"']([0-9]+(\.[0-9]+)*)[\"']" ]] || return 1
    is-at-least 0.8.0 $match[1]
}

# Alert once per meeting, from ALERT_BEFORE seconds before a meeting with a
# call until ALERT_AFTER seconds after it starts. alerted is keyed by start
# and link, so meetings starting at the same time each get one. Signpost's
# card holds one meeting: the first gets it, the others a notification. jq
# runs only when a meeting not yet alerted is in that window, once for all
# due meetings: four
# lines each (start, finish, link, title on one line). The alerted file is
# read again and written under a lock meanwhile, so a second helper instance
# (another bar or profile) does not alert the same meeting.
meetings_alert() {
    local key start due=
    for key in $meeting_starts; do
        start=${key%% *}
        [[ $start == <-> ]] || continue
        (( start - EPOCHSECONDS <= ALERT_BEFORE && EPOCHSECONDS - start <= ALERT_AFTER )) \
            && [[ ${alerted[$key]:-} != 1 ]] && { due=1; break }
    done
    [[ -n $due ]] || return 0
    local lock=
    { mkdir -p $CACHE && zsystem flock -t 5 -f lock $ALERTED.lock } 2>/dev/null || lock=
    alerted_load
    meetings_due
    [[ -n $lock ]] && zsystem flock -u $lock
    return 0
}

# The due meetings' alerts (see meetings_alert).
meetings_due() {
    local start finish url title key card=1 changed=
    local -a fields
    fields=("${(@f)$($JQ -r --argjson now $EPOCHSECONDS --argjson before $ALERT_BEFORE \
        --argjson after $ALERT_AFTER --argjson quiet "$quiet" \
        '.meetings[] | select(.start - $now <= $before and $now - .start <= $after)
            | select((.calendar // "" | ascii_downcase) as $c | $quiet | index($c) | not)
            | .start, .finish, (.url // ""),
              (if (.title // "") == "" then "Meeting" else .title end | gsub("[\\r\\n\\t]"; " "))' \
        <<<"$meeting_reading" 2>/dev/null)}")
    while (( ${#fields} >= 4 )); do
        start=$fields[1] finish=$fields[2] url=$fields[3] title=$fields[4]
        fields=("${(@)fields[5,-1]}")
        key="$start $url"
        [[ ${alerted[$key]:-} == 1 ]] && { card=0; continue }
        meeting_alert $start $finish "$url" "$title" $card
        [[ ${alerted[$key]:-} == 1 ]] && changed=1
        card=0
    done
    [[ -n $changed ]] && alerted_save
}

# Meetings already alerted, kept in a file for a day: "<start> <url>" lines,
# added to the ones this run remembers.
ALERTED=$CACHE/alerted
alerted_load() {
    [[ -r $ALERTED ]] || return 0
    local line
    for line in ${(f)"$(<$ALERTED)"}; do
        [[ ${line%% *} == <-> ]] && (( EPOCHSECONDS - ${line%% *} < 86400 )) && alerted[$line]=1
    done
}

# Meetings over a day old leave the file and this run's memory alike
# (alerted and alert_tries), so neither grows for as long as the provider
# runs. The two are rebuilt rather than unset key by key, as unset would
# read brackets in a link as part of the subscript.
alerted_save() {
    local key
    local -a keep
    local -A fresh tries
    for key in ${(k)alerted}; do
        [[ ${key%% *} == <-> ]] && (( EPOCHSECONDS - ${key%% *} < 86400 )) || continue
        fresh[$key]=$alerted[$key]
        [[ ${alerted[$key]} == 1 ]] && keep+=$key
    done
    for key in ${(k)alert_tries}; do
        [[ ${key%% *} == <-> ]] && (( EPOCHSECONDS - ${key%% *} < 86400 )) && tries[$key]=$alert_tries[$key]
    done
    alerted=("${(@kv)fresh}")
    alert_tries=("${(@kv)tries}")
    mkdir -p $CACHE 2>/dev/null && print -rl -- $keep >|$ALERTED.new && mv -f $ALERTED.new $ALERTED
}

# The video service of a call link, by its host (as links.luau does).
call_service() {
    local host=${${1#https://}%%[/?#]*}
    case ${host:l} in
        meet.google.com) print -r -- "Google Meet" ;;
        zoom.us|*.zoom.us) print -r -- "Zoom" ;;
        teams.microsoft.com|teams.live.com) print -r -- "Microsoft Teams" ;;
    esac
}

# One meeting's alert ($1: start, $2: finish, $3: link, $4: title, $5: 1 to
# use Signpost's card). Signpost counts down to the start, opens the call
# from Join, and drops the alert when it ends.
meeting_alert() {
    local start=$1 finish=$2 url=$3 title=$4
    [[ $start == <-> && $finish == <-> ]] || return
    local key="$start $url"
    alerted[$key]=1
    (( finish > start )) || finish=$(( start + 600 ))
    local detail service
    detail="$(strftime %H:%M $start)–$(strftime %H:%M $finish)"
    service=$(call_service $url)
    [[ -n $service ]] && detail+=" · $service"
    if (( $5 )) && signpost_alerts; then
        local err card
        card=$($JQ -cn --arg title "$title" --arg detail "$detail" \
            --arg url "$url" --argjson start $start --argjson until $finish \
            '{title: $title, detail: $detail, url: $url, button: "Join", symbol: "video.fill",
              start: $start, until: $until}')
        TOOL_TIMEOUT=$CTL_TIMEOUT TIMED_ERR=$JOBS/trigger.err timed /dev/null \
            "$CTL" shell trigger signpost alert "$card" && return
        err=$(<$JOBS/trigger.err)
        # Signpost not loaded: notify. Any other failure (OmniWM busy, a
        # timeout) may still have shown the card, so try Signpost again on
        # the next pass instead of notifying as well, up to SIGNPOST_TRIES
        # passes: a card that did show is not shown over and over, and a
        # Signpost that keeps failing still leaves a notification.
        if [[ $err != *not_found* ]]; then
            alert_tries[$key]=$(( ${alert_tries[$key]:-0} + 1 ))
            if (( alert_tries[$key] < SIGNPOST_TRIES )); then
                alerted[$key]=0
                return
            fi
        fi
    fi
    meetings_notify "$title" "$url" "$detail"
}

# terminal-notifier, looked up on every use so installing it later works
# without restarting OmniWM.
find_notifier() {
    find_bin /opt/homebrew/bin/terminal-notifier /usr/local/bin/terminal-notifier \
        $HOME/.local/bin/terminal-notifier ${commands[terminal-notifier]:-}
}

# terminal-notifier reads its arguments as macOS defaults, which take a value
# starting with one of these as a list, a dictionary or a flag: a backslash
# keeps it text.
notifier_text() {
    if [[ $1 == [\[\(\{\<\"-]* ]]; then
        print -r -- "\\$1"
    else
        print -r -- "$1"
    fi
}

# Without Signpost, a macOS notification instead ($1: title, $2: link, $3:
# detail). With terminal-notifier installed, clicking it opens the call;
# otherwise it only tells.
meetings_notify() {
    local title=$1 url=$2 notifier
    if notifier=$(find_notifier); then
        "$notifier" -title "$(notifier_text "$title")" -message "$(notifier_text "$3")" \
            -open "$url" -sound default -group "mullion.meeting.$url" >/dev/null 2>&1 &!
    else
        osascript - "$title" "$3" >/dev/null 2>&1 <<'APPLESCRIPT' &!
on run argv
    display notification (item 2 of argv) with title (item 1 of argv) sound name "default"
end run
APPLESCRIPT
    fi
}

# An action from the component, ["action", id, name, value]: the AirPods
# actions (see airpods_action); any other asks for every reading now, and the
# device readings arrive when they are done.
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
    menubar_at=-999
    refresh
    result "$id" true null
}

# Build and start the Hyper modifier watcher (watch-hyper.c); it publishes
# mullion.hyper directly via omniwmctl on hold/release. Called at start and
# then from refresh at most every HYPER_CHECK seconds, so a watcher that died
# is started again, and one is restarted when hyperKeyModifiers changes.
HYPER_CHECK=10
hyper_checked=-999
hyper_mods_running=
hyper_start() {
    if [[ -z $hyper_enabled ]]; then
        (( hyper_checked < 0 )) && publish mullion.hyper '{"enabled":false,"hyper":false}'
        hyper_checked=$SECONDS
        return 0
    fi
    (( hyper_checked < 0 )) && publish mullion.hyper '{"enabled":true,"hyper":false}'
    hyper_checked=$SECONDS
    local hyper_mods=
    if [[ -r $SETTINGS ]]; then
        # The first hyperKeyModifiers = "..." outside a -- comment.
        hyper_mods=$(sed -n -e '/^[[:space:]]*--/d' -e 's/--.*//' \
            -e 's/.*hyperKeyModifiers *= *"\([^"]*\)".*/\1/p' "$SETTINGS" 2>/dev/null | head -n 1)
    fi
    if [[ -n $hyper_pid ]] && kill -0 $hyper_pid 2>/dev/null; then
        [[ $hyper_mods == $hyper_mods_running ]] && return 0
        kill $hyper_pid 2>/dev/null
    fi
    hyper_pid=
    [[ -n $hyper_failed ]] && return 1
    source_ok watch-hyper.c || return 1
    if [[ ! -x $HYPER_HELPER ]]; then
        local src=$(source_path watch-hyper.c)
        if ! xcode-select -p >/dev/null 2>&1 || ! TOOL_TIMEOUT=60 timed /dev/null /usr/bin/clang -O2 \
            -framework CoreGraphics -framework CoreFoundation -o $HYPER_HELPER $src; then
            rm -f $HYPER_HELPER
            hyper_failed=1
            return 1
        fi
    fi
    "$HYPER_HELPER" "$CTL" "$hyper_mods" </dev/null >/dev/null 2>&1 &
    hyper_pid=$!
    hyper_mods_running=$hyper_mods
}

# Publish scratchpad shortcut letters (toggleScratchpad.<id>) from
# settings.luau as mullion.scratchpadHints whenever settings.luau changes.
hints_key=
hints_last=
scratchpad_hints_refresh() {
    [[ -n $hyper_enabled ]] || return 0
    local REPLY
    file_key $SETTINGS
    [[ -n $REPLY && $REPLY == $hints_key ]] && return
    hints_key=$REPLY
    [[ -n $REPLY ]] || return
    local parsed
    parsed=$(awk '
        /\{/ { b = ""; id = "" }
        /binding *= *"/ {
            s = $0; sub(/.*binding *= *"/, "", s); sub(/".*/, "", s); b = s
        }
        /id *= *"toggleScratchpad\.[0-9]+"/ {
            s = $0; sub(/.*toggleScratchpad\./, "", s); sub(/".*/, "", s); id = s
        }
        /\}/ {
            if (id != "" && b != "" && b != "Unassigned") {
                sub(/.*\+/, "", b)
                if (b != "") print id "\t" b
            }
            b = ""; id = ""
        }
    ' "$SETTINGS" 2>/dev/null | $JQ -Rnc 'reduce inputs as $line ({}; ($line | split("\t")) as $p | if ($p | length) == 2 then .[$p[0]] = $p[1] else . end)' 2>/dev/null)
    [[ -n $parsed ]] || parsed='{}'
    if [[ $parsed != $hints_last ]]; then
        hints_last=$parsed
        publish mullion.scratchpadHints "$parsed"
    fi
}

# Every reading that is due.
refresh() {
    collect_jobs
    menubar_refresh
    scratchpad_hints_refresh
    (( SECONDS - hyper_checked >= HYPER_CHECK )) && hyper_start
    if (( SECONDS >= next_idevices )); then
        next_idevices=$(( SECONDS + DEVICE_POLL ))
        # Here, not in the job, so the tools found and the watch helper
        # built are remembered (see watch_helper).
        find_tools
        watch_helper
        start_job idevices idevices_read
    fi
    if (( SECONDS >= next_logitech )); then
        next_logitech=$(( SECONDS + DEVICE_POLL ))
        start_job logitech logitech_read
    fi
    if [[ -n $airpods_enabled ]] && (( SECONDS >= next_airpods )); then
        # Until the reading arrives; airpods_apply plans the next one.
        next_airpods=$(( SECONDS + AIRPODS_POLL ))
        start_job airpods airpods_read
    fi
    (( SECONDS >= next_meetings )) && meetings_refresh
    meetings_alert
}

# Stopping: tell the widgets, so tiles do not stay hidden on a stale reading.
# OmniWM closes stdin, then sends SIGTERM: either way, say so first.
# The values are set at once, each within a second, since OmniWM
# kills the provider two seconds after asking it to stop.
stop() {
    # Once only: OmniWM's SIGTERM comes while the end of input is still
    # being handled, and a second run would send every value twice.
    trap '' TERM HUP INT
    local name hints_on=false
    local -a sets
    [[ -n $hyper_enabled ]] && hints_on=true
    [[ -n $timed_pid ]] && kill $timed_pid 2>/dev/null
    [[ -n $hyper_pid ]] && kill $hyper_pid 2>/dev/null
    for name in ${(k)job_pid}; do
        stop_job $name
    done
    # Device batteries the helper no longer renews go too.
    local -A off=(
        mullion.menubar '{"off":true}'
        mullion.hyper "{\"enabled\":$hints_on,\"hyper\":false}"
        mullion.idevices '{"devices":[]}'
        mullion.logitech '{"devices":[]}'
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
        report "jq is missing: Mullion helper needs macOS 15 or later, or jq installed"
        exit 1
    fi
    trap stop TERM HUP INT
    verify_sources
    hyper_start
    rm -f $CACHE/watch-battery $CACHE/watch-battery.key 2>/dev/null # older versions built it there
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
