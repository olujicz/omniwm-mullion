#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# OmniShell provider for the helper component: one program, so Mullion asks
# for one approval. It publishes four readings as shell values (omniwmctl
# shell set), which widgets read from ctx.data.vars, since a component's
# provider state is not visible to them:
#
# mullion.menubar, every MENU_POLL seconds when it changes, else once a minute:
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
#   so every tile shows again. This runs every few seconds, so it starts
#   only two processes (defaults) and reads settings.luau only when it changed.
#
# mullion.idevices, every DEVICE_POLL seconds: the battery of every iPhone
# and iPad that libimobiledevice reaches (brew install libimobiledevice), over
# USB or Wi-Fi:
#   {"error": null | "not-installed", "devices": [{id, name, kind, level, charging}]}
#   A device must have trusted this Mac once over USB; for Wi-Fi, also turn
#   on "Show this iPhone when on Wi-Fi" in Finder. Apple Watches are read
#   through their paired iPhone (kind "watch") with watch-battery.c, built on
#   first use when the Xcode Command Line Tools are installed, and built again
#   when the source or the libimobiledevice it links changes.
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
#   {"at": seconds, "meetings": [{start, finish, title, url}]}
#   start, finish: Unix seconds, as OmniWM's calendar events give them. A
#   minute before each one starts, the helper shows Signpost's alert, a
#   large card with Join in the middle of every display (needs Signpost
#   0.8: github.com/olujicz/omniwm-signpost), or without it a macOS
#   notification (click to join with terminal-notifier). The card shows one
#   meeting: others starting at the same time get a notification. url: see
#   meetings.jq. Cancelled and all-day events, and meetings you declined, are
#   left out (see calendar_filters). calendar: the calendar's name; meetings
#   in the calendars named in the quietCalendars option (comma-separated,
#   any case) keep their Join button but get no alert. Meetings already
#   alerted are remembered in $CACHE/alerted for a day, so a restart of the
#   provider (OmniWM restarts it when an option changes) does not alert again.
#
# AirPods noise control, for the AirPods pill this component draws: not a
# shell value but the provider's own "mode" state, which only this component
# reads. pods-control (brew install raulgg/tap/pods-control) is read every
# AIRPODS_POLL seconds while AirPods are connected, AIRPODS_IDLE_POLL while
# not, and AIRPODS_MISSING_POLL while it is not installed, in the background
# like the device readings:
#   {"device": name, "mode": id, "modes": [id], "error": null | "not-installed" | ...}
# Actions: airpods-refresh {device?} reads it now, airpods-set {mode, device?}
# switches the mode. The device name is remembered and passed on, which
# matters when more than one pair is connected. Turned off (no pods-control
# runs) when the pill or its noise control is off in the options.
#
# libimobiledevice, OpenLogi and pods-control are optional and looked up again now and then
# while missing, so installing them later works without restarting OmniWM.
# Protocol: JSON Lines over stdin/stdout, built and parsed with macOS's jq.
#
# tests/helper.test.zsh sources this file: the loop at the end runs only when
# it is run as a program.

setopt no_unset pipe_fail
typeset -F SECONDS
zmodload zsh/datetime
zmodload zsh/zselect
zmodload -F zsh/stat b:zstat

JQ=/usr/bin/jq
MENU_POLL=3
DEVICE_POLL=60 # also how often a missing tool is looked for again
TOOL_TIMEOUT=8
MEETING_POLL=60
ALERT_BEFORE=60
ALERT_AFTER=60
SIGNPOST_TRIES=3 # passes that try Signpost's card before a notification
meeting_reading='{"meetings":[]}'
typeset -a meeting_starts
typeset -A alerted alert_tries job_pid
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
HELPER=$CACHE/watch-battery
last_menubar=
menubar_at=0
# Tile modes from the component's options; only known values are kept.
modes=$($JQ -c 'objects | with_entries(select(.value == "auto" or .value == "always" or .value == "never"))' \
    <<<"${OMNIWM_PROVIDER_OPTIONS:-{\}}" 2>/dev/null)
[[ -n $modes ]] || modes='{}'
# Calendars without meeting alerts, lower case, from the quietCalendars
# option: a JSON array of names.
quiet=$($JQ -c '[(objects | .quietCalendars | strings) // "" | split(",")[]
    | gsub("^\\s+|\\s+$"; "") | ascii_downcase | select(. != "")]' \
    <<<"${OMNIWM_PROVIDER_OPTIONS:-{\}}" 2>/dev/null)
[[ -n $quiet ]] || quiet='[]'
next_idevices=0
next_logitech=0
next_meetings=0
next_airpods=0
AIRPODS_POLL=10
AIRPODS_IDLE_POLL=5
AIRPODS_MISSING_POLL=30
AIRPODS_TIMEOUT=5
AP_OUTPUT=$JOBS/airpods.out
airpods_device=
# Noise control runs unless the airpods or noiseControl option is false.
airpods_enabled=$($JQ -r 'if (objects | (.airpods == false or .noiseControl == false)) then "" else "1" end' \
    <<<"${OMNIWM_PROVIDER_OPTIONS:-{\}}" 2>/dev/null)

# Publish a reading ($1: shell value name) for the widgets, and as the
# provider's state under its last name part.
publish() {
    "$CTL" shell set $1 "$2" >/dev/null 2>&1
    $JQ -cn --arg k ${1#mullion.} --argjson v "$2" '["state", $k, $v]'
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
# is left behind when the command ends first. Returns the command's status.
# With JOB_NAME set (a background reading in widgets/helper), the tool's pid
# is noted in $JOBS/$JOB_NAME.child while it runs, so the provider's stop()
# can end it too.
timed() {
    local out=$1 child=
    shift
    "$@" >|$out 2>/dev/null &
    local pid=$! deadline=$(( SECONDS + TOOL_TIMEOUT )) signal=TERM
    if [[ -n ${JOB_NAME:-} ]]; then
        child=$JOBS/$JOB_NAME.child
        print -r -- $pid >|$child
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
    return $result
}

# ---- Background readings ----

# Start a reading ($1: idevices or logitech) in the background with the
# function that prints it ($2), unless one is still running. The reading is
# written to a file and renamed, so collect_jobs sees it whole or not at all.
start_job() {
    local name=$1 fn=$2
    [[ -n ${job_pid[$name]:-} ]] && kill -0 ${job_pid[$name]} 2>/dev/null && return
    { JOB_NAME=$name; $fn >|$JOBS/$name.tmp && mv -f $JOBS/$name.tmp $JOBS/$name.json } &
    job_pid[$name]=$!
}

# Publish the background readings that are done, stamped with the time, so
# the widgets drop a reading the helper stopped renewing (see power.luau).
collect_jobs() {
    local name reading
    if [[ -s $JOBS/airpods.json ]]; then
        reading=$(<$JOBS/airpods.json)
        rm -f $JOBS/airpods.json
        airpods_apply "$reading"
    fi
    for name in idevices logitech; do
        [[ -s $JOBS/$name.json ]] || continue
        reading=$($JQ -c --argjson at $EPOCHSECONDS 'objects | .at = $at' <$JOBS/$name.json 2>/dev/null)
        rm -f $JOBS/$name.json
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

# OmniWM's statusBar.showIcon, true unless set to false. Reads the statusBar
# table by brace depth, so a one-line table and nested tables both count;
# comments are ignored. Cached until settings.luau changes.
icon_mtime=
icon_value=true
omniwm_icon() {
    local mtime
    mtime=$(zstat +mtime $SETTINGS 2>/dev/null) || { icon_mtime=; icon_value=true; print true; return }
    if [[ $mtime != $icon_mtime ]]; then
        icon_value=$(awk -f $HERE/status-icon.awk $SETTINGS 2>/dev/null)
        [[ $icon_value == (true|false) ]] || icon_value=true
        icon_mtime=$mtime
    fi
    print -r -- $icon_value
}

menubar_refresh() {
    local cc autohide reading
    cc=$(defaults read com.apple.controlcenter 2>/dev/null)
    autohide=$(defaults read -g _HIHideMenuBar 2>/dev/null)
    [[ $autohide == (1|true) ]] && autohide=true || autohide=false
    reading="{\"autohide\":$autohide,\"items\":{\"wifi\":$(cc_flag "$cc" WiFi true),\"bluetooth\":$(cc_flag "$cc" Bluetooth false),\"omniwm\":$(omniwm_icon)},\"modes\":$modes}"
    # Unchanged readings go out once a minute too, in case the value was cleared.
    [[ $reading == $last_menubar ]] && (( SECONDS - menubar_at < 60 )) && return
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

# Build the watch helper against the libimobiledevice found. It is built
# again when its source or either library changes (an upgrade moves them to
# a new Cellar path): the build records what it was built from in
# $HELPER.key. A failed build is not retried for the same key until the
# provider restarts, so installing the Command Line Tools later works after
# OmniWM restarts.
watch_helper() {
    local src=$HERE/watch-battery.c prefix=${BIN:h}
    local imd=$prefix/lib/libimobiledevice-1.0.dylib plist=$prefix/lib/libplist-2.0.dylib
    [[ -r $src && -e $imd && -e $plist && -r $prefix/include/libimobiledevice/companion_proxy.h ]] || return 1
    local key="$(zstat +mtime $src) ${imd:A} ${plist:A}"
    [[ -x $HELPER && -r $HELPER.key && "$(<$HELPER.key)" == $key ]] && return 0
    [[ -r $JOBS/watch-battery.failed && "$(<$JOBS/watch-battery.failed)" == $key ]] && return 1
    # Without the Command Line Tools, /usr/bin/clang would offer to install
    # them in a dialog: check first.
    xcode-select -p >/dev/null 2>&1 || return 1
    mkdir -p $CACHE || return 1
    if /usr/bin/clang -O2 -I$prefix/include -L$prefix/lib -limobiledevice-1.0 -lplist-2.0 \
        -o $HELPER.new $src >/dev/null 2>&1 && mv -f $HELPER.new $HELPER; then
        print -r -- $key >|$HELPER.key
        return 0
    fi
    rm -f $HELPER.new
    print -r -- $key >|$JOBS/watch-battery.failed
    return 1
}

# Watches paired with one iPhone, as JSON lines. $2: -n for Wi-Fi.
watches() {
    local id=$1 net=$2 udid name level charging
    local -a via=()
    [[ -n $net ]] && via=(-n)
    local out=$(BIN=$CACHE run watch-battery $via $id)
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
device() {
    local id=$1 net=$2
    local -a via=()
    [[ -n $net ]] && via=(-n)
    local battery=$(run ideviceinfo $via -u $id -q com.apple.mobile.battery)
    local level=${${(M)${(f)battery}:#BatteryCurrentCapacity: *}#*: }
    [[ $level == <-> ]] || return
    local charging=${${(M)${(f)battery}:#BatteryIsCharging: *}#*: }
    local name=$(run ideviceinfo $via -u $id -k DeviceName)
    local kind=$(run ideviceinfo $via -u $id -k DeviceClass)
    $JQ -cn --arg id $id --arg name "${name:-$kind}" --arg kind "$kind" --argjson level $level \
        --argjson charging $([[ $charging == true ]] && print true || print false) \
        '{id: $id, name: $name, kind: ($kind | ascii_downcase), level: $level, charging: $charging}'
}

# The idevices reading (runs in the background, see start_job).
idevices_read() {
    find_tools
    if [[ -z $BIN ]]; then
        print -r -- '{"error":"not-installed","devices":[]}'
        return
    fi
    local -A seen
    local -a found
    local id line paired=
    watch_helper && paired=1
    # USB first: it answers faster and also works without Wi-Fi sync.
    for id in ${(f)"$(run idevice_id -l)"}; do
        [[ -n $id && -z ${seen[$id]:-} ]] || continue
        line=$(device $id '') && [[ -n $line ]] && { found+=$line; seen[$id]=1 } || continue
        [[ -n $paired && $line == *'"kind":"iphone"'* ]] && found+=(${(f)"$(watches $id '')"})
    done
    for id in ${(f)"$(run idevice_id -n)"}; do
        [[ -n $id && -z ${seen[$id]:-} ]] || continue
        line=$(device $id -n) && [[ -n $line ]] && { found+=$line; seen[$id]=1 } || continue
        [[ -n $paired && $line == *'"kind":"iphone"'* ]] && found+=(${(f)"$(watches $id -n)"})
    done
    print -rl -- $found | $JQ -cs '{error: null, devices: .}'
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

# Run pods-control with --json for the remembered pair; always print one
# JSON object. A run over AIRPODS_TIMEOUT seconds is stopped (see timed), so
# a hung Bluetooth query cannot stall the reading.
pods() {
    find_pods
    if [[ -z $PODS ]]; then
        print -r -- '{"result":"error","error":"not-installed"}'
        return
    fi
    local -a target=()
    [[ -n $airpods_device ]] && target=(--device "$airpods_device")
    TOOL_TIMEOUT=$AIRPODS_TIMEOUT timed $AP_OUTPUT "$PODS" "${target[@]}" "$@" --json
    local out=$(<$AP_OUTPUT)
    if ! $JQ -e 'type == "object"' <<<"$out" >/dev/null 2>&1; then
        out='{"result":"error","error":"bad-output"}'
    fi
    print -r -- "$out"
}

# The mode reading, from pods-control's listening-mode list.
airpods_read() {
    $JQ -c '{device, mode: .listeningMode, modes: (.supportedListeningModes // []),
        error: (if .result == "ok" then null else (.error // "failed") end)}' <<<"$(pods listening-mode list)"
}

# Hand a mode reading ($1) to the component, and plan the next one.
airpods_state='{}'
airpods_apply() {
    $JQ -e 'type == "object"' <<<"$1" >/dev/null 2>&1 || return
    airpods_state=$1
    $JQ -cn --argjson s "$1" '["state", "mode", $s]'
    local wait
    case $($JQ -r '.error // empty' <<<"$1") in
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
    if [[ -n ${job_pid[airpods]:-} ]]; then
        kill ${job_pid[airpods]} 2>/dev/null
        [[ -r $JOBS/airpods.child ]] && kill $(<$JOBS/airpods.child) 2>/dev/null
        rm -f $JOBS/airpods.json $JOBS/airpods.child
        unset 'job_pid[airpods]'
    fi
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
    /usr/bin/sqlite3 -readonly "$@" "file:$CALENDAR_DB?mode=ro" "$sql"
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
    calendar_checked=1
}

meetings_refresh() {
    next_meetings=$(( SECONDS + MEETING_POLL ))
    if [[ ! -r $CALENDAR_DB ]]; then
        meeting_reading="{\"at\":$EPOCHSECONDS,\"meetings\":[]}"
        meeting_starts=()
        publish mullion.meetings "$meeting_reading"
        return
    fi
    [[ -n $calendar_checked ]] || calendar_filters
    local from=$(( EPOCHSECONDS - 900 - APPLE_EPOCH )) to=$(( EPOCHSECONDS + 36 * 3600 - APPLE_EPOCH ))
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
        where coalesce(oc.occurrence_start_date, oc.occurrence_date) between $from and $to$calendar_where" -json 2>/dev/null) || return
    local reading
    reading=$($JQ -c --argjson at $EPOCHSECONDS -f $HERE/meetings.jq <<<"${rows:-[]}") || return
    publish mullion.meetings "$reading"
    meeting_reading=$reading
    meeting_starts=(${(f)"$($JQ -r '.meetings[].start' <<<"$reading")"})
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
# runs only when a meeting is in that window, once for all due meetings: four
# lines each (start, finish, link, title on one line).
meetings_alert() {
    local start due=
    [[ -n $alerted_loaded ]] || alerted_load
    for start in $meeting_starts; do
        [[ $start == <-> ]] || continue
        (( start - EPOCHSECONDS <= ALERT_BEFORE && EPOCHSECONDS - start <= ALERT_AFTER )) && { due=1; break }
    done
    [[ -n $due ]] || return 0
    local finish url title key card=1 changed=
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

# Meetings already alerted, kept in a file for a day: "<start> <url>" lines.
ALERTED=$CACHE/alerted
alerted_loaded=
alerted_load() {
    alerted_loaded=1
    [[ -r $ALERTED ]] || return 0
    local line
    for line in ${(f)"$(<$ALERTED)"}; do
        [[ ${line%% *} == <-> ]] && (( EPOCHSECONDS - ${line%% *} < 86400 )) && alerted[$line]=1
    done
}

alerted_save() {
    local key
    local -a keep
    for key in ${(k)alerted}; do
        [[ ${alerted[$key]} == 1 && ${key%% *} == <-> ]] && (( EPOCHSECONDS - ${key%% *} < 86400 )) && keep+=$key
    done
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
        local err
        err=$("$CTL" shell trigger signpost alert "$($JQ -cn --arg title "$title" --arg detail "$detail" \
            --arg url "$url" --argjson start $start --argjson until $finish \
            '{title: $title, detail: $detail, url: $url, button: "Join", symbol: "video.fill",
              start: $start, until: $until}')" 2>&1 >/dev/null) && return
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
    refresh
    result "$id" true null
}

# Every reading that is due.
refresh() {
    collect_jobs
    menubar_refresh
    if (( SECONDS >= next_idevices )); then
        next_idevices=$(( SECONDS + DEVICE_POLL ))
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
stop() {
    local child
    (( ${#job_pid} )) && kill ${(v)job_pid} 2>/dev/null
    for child in $JOBS/*.child(N); do
        kill $(<$child) 2>/dev/null
    done
    "$CTL" shell set mullion.menubar '{"off":true}' >/dev/null 2>&1
    # Device batteries the helper no longer renews go too.
    "$CTL" shell set mullion.idevices '{"devices":[]}' >/dev/null 2>&1
    "$CTL" shell set mullion.logitech '{"devices":[]}' >/dev/null 2>&1
    exit 0
}

main() {
    trap stop TERM HUP INT
    # The menu bar first, so tiles settle before the slower battery reads.
    menubar_refresh
    refresh
    local line started
    while true; do
        line=
        started=$SECONDS
        if read -r -t $MENU_POLL line; then
            handle "$line"
            collect_jobs
        elif (( SECONDS - started < MENU_POLL - 0.5 )); then
            stop # stdin closed: OmniShell stopped the provider
        else
            refresh
        fi
    done
}

[[ $ZSH_EVAL_CONTEXT == toplevel ]] && main
