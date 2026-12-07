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
# libimobiledevice and OpenLogi are optional and looked up again now and then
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
meeting_reading='{"meetings":[]}'
typeset -a meeting_starts
typeset -A alerted job_pid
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

# Publish a reading ($1: shell value name) for the widgets, and as the
# provider's state under its last name part.
publish() {
    "$CTL" shell set $1 "$2" >/dev/null 2>&1
    $JQ -cn --arg k ${1#mullion.} --argjson v "$2" '["state", $k, $v]'
}

# Run a command with its output in a file ($1), stopping it after
# TOOL_TIMEOUT seconds. Waits by polling instead of a sleeping watchdog, so
# no stray sleep is left behind when the command ends first.
timed() {
    local out=$1
    shift
    "$@" >|$out 2>/dev/null &
    local pid=$! deadline=$(( SECONDS + TOOL_TIMEOUT ))
    # In a background reading, note the tool so stop() can end it too.
    [[ -n ${JOB_NAME:-} ]] && print -r -- $pid >|$JOBS/$JOB_NAME.child
    while kill -0 $pid 2>/dev/null; do
        if (( SECONDS >= deadline )); then
            kill $pid 2>/dev/null
            break
        fi
        zselect -t 5
    done
    wait $pid 2>/dev/null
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

# Publish the background readings that are done.
collect_jobs() {
    local name reading
    for name in idevices logitech; do
        [[ -s $JOBS/$name.json ]] || continue
        reading=$(<$JOBS/$name.json)
        rm -f $JOBS/$name.json
        $JQ -e 'type == "object"' <<<"$reading" >/dev/null 2>&1 && publish mullion.$name "$reading"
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
    [[ -n $BIN && -x $BIN/ideviceinfo ]] && return
    BIN=
    local dir
    for dir in /opt/homebrew/bin /usr/local/bin $HOME/.local/bin ${${commands[ideviceinfo]:-}:h}; do
        if [[ -x $dir/ideviceinfo && -x $dir/idevice_id ]]; then
            BIN=$dir
            return
        fi
    done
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
TOOL=
find_tool() {
    [[ -n $TOOL && -x $TOOL ]] && return
    TOOL=
    local candidate
    for candidate in /opt/homebrew/bin/openlogi /usr/local/bin/openlogi \
        /Applications/OpenLogi.app/Contents/MacOS/openlogi ${commands[openlogi]:-}; do
        if [[ -x $candidate ]]; then
            TOOL=$candidate
            return
        fi
    done
}

# The logitech reading (runs in the background, see start_job).
logitech_read() {
    find_tool
    if [[ -z $TOOL ]]; then
        print -r -- '{"error":"not-installed","devices":[]}'
        return
    fi
    timed $LG_OUTPUT "$TOOL" api devices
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
# runs only when a meeting is in that window.
meetings_alert() {
    local start due=
    [[ -n $alerted_loaded ]] || alerted_load
    for start in $meeting_starts; do
        [[ $start == <-> ]] || continue
        (( start - EPOCHSECONDS <= ALERT_BEFORE && EPOCHSECONDS - start <= ALERT_AFTER )) && { due=1; break }
    done
    [[ -n $due ]] || return 0
    local meeting key card=1 changed=
    for meeting in ${(f)"$($JQ -c --argjson now $EPOCHSECONDS --argjson before $ALERT_BEFORE \
        --argjson after $ALERT_AFTER --argjson quiet "$quiet" \
        '.meetings[] | select(.start - $now <= $before and $now - .start <= $after)
            | select((.calendar // "" | ascii_downcase) as $c | $quiet | index($c) | not)' \
        <<<"$meeting_reading" 2>/dev/null)"}; do
        key=$($JQ -r '"\(.start) \(.url)"' <<<"$meeting") || continue
        [[ ${alerted[$key]:-} == 1 ]] && { card=0; continue }
        meeting_alert "$meeting" "$key" $card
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

# One meeting's alert ($1: meeting, $2: its alerted key, $3: 1 to use
# Signpost's card). Signpost counts down to the start, opens the call from
# Join, and drops the alert when it ends.
meeting_alert() {
    local meeting=$1 key=$2 start finish url
    start=$($JQ -r '.start' <<<"$meeting")
    finish=$($JQ -r '.finish' <<<"$meeting")
    url=$($JQ -r '.url' <<<"$meeting")
    [[ $start == <-> && $finish == <-> ]] || return
    alerted[$key]=1
    (( finish > start )) || finish=$(( start + 600 ))
    local detail service
    detail="$(strftime %H:%M $start)–$(strftime %H:%M $finish)"
    service=$(call_service $url)
    [[ -n $service ]] && detail+=" · $service"
    if (( $3 )) && signpost_alerts; then
        local err
        err=$("$CTL" shell trigger signpost alert "$($JQ -c --arg detail "$detail" --argjson until $finish \
            '{title: (if .title == "" then "Meeting" else .title end), detail: $detail, url, button: "Join",
              symbol: "video.fill", start, until: $until}' <<<"$meeting")" 2>&1 >/dev/null) && return
        # Signpost not loaded: notify. Any other failure (OmniWM busy, a
        # timeout) may still have shown the card, so try Signpost again on
        # the next pass instead of notifying as well.
        if [[ $err != *not_found* ]]; then
            alerted[$key]=0
            return
        fi
    fi
    meetings_notify "$meeting" "$detail"
}

# terminal-notifier, looked up on every use so installing it later works
# without restarting OmniWM.
find_notifier() {
    local candidate
    for candidate in /opt/homebrew/bin/terminal-notifier /usr/local/bin/terminal-notifier \
        $HOME/.local/bin/terminal-notifier ${commands[terminal-notifier]:-}; do
        if [[ -x $candidate ]]; then
            print -r -- $candidate
            return
        fi
    done
    return 1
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

# Without Signpost, a macOS notification instead. With terminal-notifier
# installed, clicking it opens the call; otherwise it only tells.
meetings_notify() {
    local title url notifier
    title=$($JQ -r 'if .title == "" then "Meeting" else .title end' <<<"$1")
    url=$($JQ -r '.url' <<<"$1")
    if notifier=$(find_notifier); then
        "$notifier" -title "$(notifier_text "$title")" -message "$(notifier_text "$2")" \
            -open "$url" -sound default -group "mullion.meeting.$url" >/dev/null 2>&1 &!
    else
        osascript - "$title" "$2" >/dev/null 2>&1 <<'APPLESCRIPT' &!
on run argv
    display notification (item 2 of argv) with title (item 1 of argv) sound name "default"
end run
APPLESCRIPT
    fi
}

# An action from the component, ["action", id, name, value]: any asks for
# every reading now. The device readings arrive when they are done.
handle() {
    local id
    id=$($JQ -r 'select(type == "array" and .[0] == "action") | .[1] | tostring' <<<"$1" 2>/dev/null) || return
    [[ -n $id ]] || return
    next_idevices=0
    next_logitech=0
    next_meetings=0
    refresh
    $JQ -cn --arg id "$id" '["result", $id, true, null]'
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
