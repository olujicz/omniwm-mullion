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
#   so every tile shows again.
#
# mullion.idevices, every DEVICE_POLL seconds: the battery of every iPhone
# and iPad that libimobiledevice reaches (brew install libimobiledevice), over
# USB or Wi-Fi:
#   {"error": null | "not-installed", "devices": [{id, name, kind, level, charging}]}
#   A device must have trusted this Mac once over USB; for Wi-Fi, also turn
#   on "Show this iPhone when on Wi-Fi" in Finder. Apple Watches are read
#   through their paired iPhone (kind "watch") with watch-battery.c, built on
#   first use when the Xcode Command Line Tools are installed.
#
# mullion.logitech, every DEVICE_POLL seconds: the batteries of the Logitech
# devices OpenLogi (brew install --cask openlogi) sees, through its JSON API
# (openlogi api devices); the OpenLogi app must be running:
#   {"error": null | "not-installed" | "not-running", "devices": [{name, kind, level, charging}]}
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
#   meeting: others starting at the same time get a notification. url: the first
#   Google Meet, Zoom or Teams link in the event's conference link, URL,
#   location or notes; meetings without one are left out.
#
# libimobiledevice and OpenLogi are optional and looked up again now and then
# while missing, so installing them later works without restarting OmniWM.
# Protocol: JSON Lines over stdin/stdout, built and parsed with macOS's jq.

setopt no_unset pipe_fail
typeset -F SECONDS
zmodload zsh/datetime

JQ=/usr/bin/jq
MENU_POLL=3
DEVICE_POLL=60
MISSING_POLL=60 # a tool not installed or not running: look again now and then
TOOL_TIMEOUT=8
MEETING_POLL=60
ALERT_BEFORE=60
meeting_reading='{"meetings":[]}'
typeset -A alerted
CALENDAR_DB="$HOME/Library/Group Containers/group.com.apple.calendar/Calendar.sqlitedb"
ID_OUTPUT=$(mktemp -t mullion-idevices) || exit 1
LG_OUTPUT=$(mktemp -t mullion-logitech) || exit 1
trap 'rm -f $ID_OUTPUT $LG_OUTPUT' EXIT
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
next_idevices=0
next_logitech=0
next_meetings=0

# Publish a reading ($1: shell value name) for the widgets, and as the
# provider's state under its last name part.
publish() {
    "$CTL" shell set $1 "$2" >/dev/null 2>&1
    $JQ -cn --arg k ${1#mullion.} --argjson v "$2" '["state", $k, $v]'
}

# ---- Menu bar ----

# A defaults value as true or false; missing counts as the given default.
flag() {
    local value
    value=$(defaults read "$1" "$2" 2>/dev/null) || { print -r -- $3; return }
    [[ $value == 1 || $value == true ]] && print true || print false
}

# OmniWM's statusBar.showIcon, true unless set to false.
omniwm_icon() {
    [[ -r $SETTINGS ]] || { print true; return }
    awk '/^[[:space:]]*statusBar[[:space:]]*=[[:space:]]*\{/ { inside = 1; next }
         inside && /^[[:space:]]*\}/ { exit }
         inside && /showIcon[[:space:]]*=[[:space:]]*false/ { hidden = 1 }
         END { print (hidden ? "false" : "true") }' "$SETTINGS"
}

menubar_refresh() {
    local reading
    reading=$($JQ -cn \
        --argjson autohide $(flag NSGlobalDomain _HIHideMenuBar false) \
        --argjson wifi $(flag com.apple.controlcenter "NSStatusItem VisibleCC WiFi" true) \
        --argjson bluetooth $(flag com.apple.controlcenter "NSStatusItem VisibleCC Bluetooth" false) \
        --argjson omniwm $(omniwm_icon) \
        --argjson modes "$modes" \
        '{autohide: $autohide, items: {wifi: $wifi, bluetooth: $bluetooth, omniwm: $omniwm}, modes: $modes}') || return
    # Unchanged readings go out once a minute too, in case the value was cleared.
    [[ $reading == $last_menubar ]] && (( SECONDS - menubar_at < 60 )) && return
    last_menubar=$reading
    menubar_at=$SECONDS
    publish mullion.menubar "$($JQ -c --argjson at $EPOCHSECONDS '. + {at: $at}' <<<"$reading")"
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

# Build the watch helper against the libimobiledevice found, again whenever
# its source changes. A failed build is tried once per provider run, so
# installing the Command Line Tools later works after OmniWM restarts.
HELPER_TRIED=
watch_helper() {
    local src=$HERE/watch-battery.c prefix=${BIN:h}
    [[ -x $HELPER && ! $src -nt $HELPER ]] && return 0
    [[ -z $HELPER_TRIED ]] || return 1
    HELPER_TRIED=1
    # Without the Command Line Tools, /usr/bin/clang would offer to install
    # them in a dialog: check first.
    xcode-select -p >/dev/null 2>&1 || return 1
    [[ -r $src && -r $prefix/include/libimobiledevice/companion_proxy.h ]] || return 1
    mkdir -p $CACHE || return 1
    /usr/bin/clang -O2 -I$prefix/include -L$prefix/lib -limobiledevice-1.0 -lplist-2.0 \
        -o $HELPER.new $src >/dev/null 2>&1 && mv -f $HELPER.new $HELPER && return 0
    rm -f $HELPER.new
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

# Run a libimobiledevice tool; a run over TOOL_TIMEOUT seconds is stopped,
# so an iPhone that drops off Wi-Fi cannot stall the provider.
run() {
    "$BIN/$1" "${@:2}" >|$ID_OUTPUT 2>/dev/null &
    local pid=$!
    { sleep $TOOL_TIMEOUT; kill $pid; } >/dev/null 2>&1 &
    local killer=$!
    wait $pid 2>/dev/null
    kill $killer 2>/dev/null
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

idevices_refresh() {
    find_tools
    if [[ -z $BIN ]]; then
        next_idevices=$(( SECONDS + MISSING_POLL ))
        publish mullion.idevices '{"error":"not-installed","devices":[]}'
        return
    fi
    next_idevices=$(( SECONDS + DEVICE_POLL ))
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
    publish mullion.idevices "$(print -rl -- $found | $JQ -cs '{error: null, devices: .}')"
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

logitech_refresh() {
    find_tool
    if [[ -z $TOOL ]]; then
        next_logitech=$(( SECONDS + MISSING_POLL ))
        publish mullion.logitech '{"error":"not-installed","devices":[]}'
        return
    fi
    "$TOOL" api devices >|$LG_OUTPUT 2>/dev/null &
    local pid=$!
    { sleep $TOOL_TIMEOUT; kill $pid; } >/dev/null 2>&1 &
    local killer=$!
    wait $pid 2>/dev/null
    kill $killer 2>/dev/null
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
    if [[ $($JQ -r '.error // empty' <<<"$reading") == not-running ]]; then
        next_logitech=$(( SECONDS + MISSING_POLL ))
    else
        next_logitech=$(( SECONDS + DEVICE_POLL ))
    fi
    publish mullion.logitech "$reading"
}

# ---- Meeting links (macOS Calendar) ----

# Core Data dates count from 2001-01-01.
APPLE_EPOCH=978307200

meetings_refresh() {
    next_meetings=$(( SECONDS + MEETING_POLL ))
    [[ -r $CALENDAR_DB ]] || { publish mullion.meetings "{\"at\":$EPOCHSECONDS,\"meetings\":[]}"; return }
    local from=$(( EPOCHSECONDS - 900 - APPLE_EPOCH )) to=$(( EPOCHSECONDS + 36 * 3600 - APPLE_EPOCH ))
    # Occurrences, so repeating meetings count too, with the text a link can
    # be in. Read-only: Calendar keeps writing the database meanwhile.
    local rows
    rows=$(/usr/bin/sqlite3 -readonly -json "file:$CALENDAR_DB?mode=ro" "
        select cast(coalesce(oc.occurrence_start_date, oc.occurrence_date) + $APPLE_EPOCH as integer) as start,
            cast(coalesce(oc.occurrence_start_date, oc.occurrence_date) + $APPLE_EPOCH
                + coalesce(ci.end_date - ci.start_date, 0) as integer) as finish,
            ci.summary as title,
            coalesce(ci.conference_url, '') || ' ' || coalesce(ci.conference_url_detected, '') || ' ' ||
            coalesce(ci.url, '') || ' ' || coalesce(l.title, '') || ' ' || coalesce(ci.description, '') as text
        from OccurrenceCache oc
        join CalendarItem ci on ci.ROWID = oc.event_id
        left join Location l on l.ROWID = ci.location_id
        where coalesce(oc.occurrence_start_date, oc.occurrence_date) between $from and $to" 2>/dev/null) || return
    local reading
    reading=$($JQ -c --argjson at $EPOCHSECONDS '{at: $at, meetings: ([(. // [])[]
        | {start, finish, title: (.title // ""),
           url: ([(.text // "") | scan("https://(?:meet\\.google\\.com/[a-z]{3}-[a-z]{4}-[a-z]{3}|[a-z0-9.-]*zoom\\.us/j/[^\\s<>\"]+|teams\\.microsoft\\.com/l/meetup-join/[^\\s<>\"]+)")][0])}
        | select(.url != null)] | unique_by([.start, .title]) | sort_by(.start))}' <<<"${rows:-[]}") || return
    publish mullion.meetings "$reading"
    meeting_reading=$reading
}

# Whether the installed Signpost has the alert (0.8 and later). An older one
# answers the trigger as done without showing anything, so its exit code
# cannot tell.
signpost_alerts() {
    [[ -r $SIGNPOST_VERSION && $(<$SIGNPOST_VERSION) =~ 'return "([0-9.]+)"' ]] || return 1
    is-at-least 0.8.0 $match[1]
}

# Alert once per meeting, from ALERT_BEFORE seconds before a meeting with a
# call until a minute after it starts. alerted is keyed by start and link, so
# meetings starting at the same time each get one. Signpost's card holds one
# meeting: the first gets it, the others a notification.
meetings_alert() {
    local meeting key card=1
    for meeting in ${(f)"$($JQ -c --argjson now $EPOCHSECONDS --argjson before $ALERT_BEFORE \
        '.meetings[] | select(.start - $now <= $before and $now - .start <= 60)' \
        <<<"$meeting_reading" 2>/dev/null)"}; do
        key=$($JQ -r '"\(.start) \(.url)"' <<<"$meeting") || continue
        [[ ${alerted[$key]:-} == 1 ]] && { card=0; continue }
        meeting_alert "$meeting" "$key" $card
        card=0
    done
}

# One meeting's alert ($1: meeting, $2: its alerted key, $3: 1 to use
# Signpost's card). Signpost counts down to the start, opens the call from
# Join, and drops the alert when it ends.
meeting_alert() {
    local meeting=$1 key=$2 start finish
    start=$($JQ -r '.start' <<<"$meeting")
    finish=$($JQ -r '.finish' <<<"$meeting")
    [[ $start == <-> && $finish == <-> ]] || return
    alerted[$key]=1
    (( finish > start )) || finish=$(( start + 600 ))
    local detail service
    detail="$(strftime %H:%M $start)–$(strftime %H:%M $finish)"
    case $meeting in
        *meet.google.com*) service="Google Meet" ;;
        *zoom.us*) service="Zoom" ;;
        *teams.microsoft.com*) service="Microsoft Teams" ;;
        *) service= ;;
    esac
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
# every reading now.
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
    menubar_refresh
    (( SECONDS >= next_idevices )) && idevices_refresh
    (( SECONDS >= next_logitech )) && logitech_refresh
    (( SECONDS >= next_meetings )) && meetings_refresh
    meetings_alert
}

# Stopping: tell the widgets, so tiles do not stay hidden on a stale reading.
# OmniWM closes stdin, then sends SIGTERM: either way, say so first.
stop() {
    "$CTL" shell set mullion.menubar '{"off":true}' >/dev/null 2>&1
    exit 0
}
trap stop TERM HUP INT

# The menu bar first, so tiles settle before the slower battery reads.
menubar_refresh
refresh
while true; do
    local line=
    local started=$SECONDS
    if read -r -t $MENU_POLL line; then
        handle "$line"
    elif (( SECONDS - started < MENU_POLL - 0.5 )); then
        stop # stdin closed: OmniShell stopped the provider
    else
        refresh
    fi
done
