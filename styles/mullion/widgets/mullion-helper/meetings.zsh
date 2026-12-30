# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Meetings' call links from macOS Calendar, and their alerts.
#
# mullion.meetings, within MEETING_POLL seconds of a change in Calendar's
# database, else every MEETING_REQUERY seconds: the video-call link of each
# meeting still on or starting within 36 hours (one without an end counts as
# on for ENDLESS seconds after it starts), for the calendar panel's Join
# buttons. They are read from macOS Calendar's database (OmniWM's Full Disk
# Access covers this helper), or where macOS refuses that, with
# mullion-helper meetings (EventKit, with OmniWM's Calendars access). The
# database comes first: it also holds the conference links that EventKit
# does not give, and tells when it changed.
#   {"at": seconds, "meetings": [{start, finish, end, title, calendar, url}]}
#   When neither can be read, the reading says so, with no meetings:
#   {"at": seconds, "error": "no-access" | "no-calendar" | "query-failed",
#   "meetings": []}
#   no-access: OmniWM's Full Disk Access does not reach the helper, and there
#   is no mullion-helper that reads meetings;
#   no-calendar: there is one, but OmniWM has no full Calendars access either;
#   query-failed: the query, mullion-helper or meetings.jq failed.
#   start, finish: Unix seconds, as OmniWM's calendar events give them; end:
#   when the meeting is over (finish, or ENDLESS after start without a
#   valid finish, see meetings.jq). A
#   minute before each one starts, the helper shows Mullion's meeting card,
#   like a Calendar notification with Join, beside the Live Activity capsule
#   of the focused display (it publishes the meeting as mullion.alert and
#   asks the capsule to open its panel with "shell trigger mullion-live alert"; see
#   lib/mullion/meetings.luau), or when
#   OmniWM cannot show it, a macOS notification (click to join with
#   terminal-notifier). Others starting at the same time go out with it: the
#   card names them, and shows the next one once the first is ignored. url: see
#   meetings.jq (the running and soonest meetings that fit in VALUE_BUDGET
#   bytes, under OmniWM's 4,096-byte limit for a shell value; at most 50). item:
#   the event's identifier, so Join goes with that event alone (see
#   links.luau); each event is its own entry, the same invite in two
#   calendars included. Cancelled and all-day events, and
#   meetings you declined, are left out (see calendar_filters). calendar: the
#   calendar's name; meetings in the calendars named in the quietCalendars
#   option (a list of names, any case) keep their Join button but get no
#   alert: an invite in a quiet and another calendar still alerts, once.
#   Meetings in the calendars hidden in OmniWM's settings are left out of
#   the reading, and so get no alert either (calendars_hidden). Meetings
#   already alerted
#   are remembered for a day in $CACHE/alerted (a private folder; a digest
#   of each meeting's start and link, never the link, which often carries
#   the passcode), so a restart of the provider
#   (OmniWM restarts it when an option changes) does not alert again; the
#   file is read and written under a lock, so two helper instances (two bars
#   or profiles) alert each meeting once.
#
# One of the parts provider.zsh loads (SOURCE_SHA256 there): run just pin
# after editing it.

MEETING_POLL=60 # how often Calendar's database is checked for a change
MEETING_REQUERY=300 # queried again without a change, and the reading sent (links.luau STALE: 600)
MEETINGS_KEEP=600 # how long the last good reading may still alert when newer ones fail (as links.luau STALE)
ALERT_BEFORE=60
ALERT_AFTER=60
ALERT_KEEP=86400 # how long an alerted meeting is remembered
ENDLESS=900 # how long a meeting without an end counts as on (for meetings.jq)
CALENDAR_TIMEOUT=5 # sqlite3 waits up to 2 s for Calendar's lock itself
CARD_TRIES=3 # passes that try the meeting card before a notification
CARD_CHECK=8 # seconds after the meeting card before triggering it again (meeting_card)
meeting_reading='{"meetings":[]}'
typeset -a meeting_starts
typeset -A alerted alert_tries card_at
card_recheck=0
CALENDAR_DB="$HOME/Library/Group Containers/group.com.apple.calendar/Calendar.sqlitedb"
calendar_where=
calendar_join=
calendar_name="''"
calendar_item="''"
calendar_id=
calendar_checked=

# ---- Meeting links (macOS Calendar) ----

# Core Data dates count from 2001-01-01.
APPLE_EPOCH=978307200

# Query Calendar's database read-only ($1: SQL; the rest: sqlite3 options)
# into $JOBS/calendar.out, its errors into $JOBS/calendar.err; returns
# sqlite3's status. Callers read both with calendar_read, which removes
# them: the rows hold titles, links and descriptions (passcodes), which must
# not stay on disk. Within CALENDAR_TIMEOUT seconds (see timed): this runs
# in the loop, so a hung sqlite3 must not hold up actions and alerts.
calendar_sql() {
    local sql=$1
    shift
    # A busy timeout, so a moment's lock while Calendar writes is waited out
    # instead of reading as a failed query.
    TOOL_TIMEOUT=$CALENDAR_TIMEOUT TIMED_ERR=$JOBS/calendar.err timed $JOBS/calendar.out \
        /usr/bin/sqlite3 -readonly -cmd '.timeout 2000' "$@" "file:$CALENDAR_DB?mode=ro" "$sql"
}

# calendar_sql's output ($1: out or err) into REPLY; removes both files.
calendar_read() {
    REPLY=$(<$JOBS/calendar.$1)
    rm -f $JOBS/calendar.out $JOBS/calendar.err
}

# The columns of a table ($1) in Calendar's database, space-separated and
# with a space at each end; just "  " when there is no such table. Fails when
# they cannot be read.
calendar_columns() {
    local REPLY
    if ! calendar_sql "select group_concat(name, ' ') from pragma_table_info('$1')"; then
        calendar_read err
        return 1
    fi
    calendar_read out
    print -r -- " $REPLY "
}

# The conditions that leave out cancelled and all-day events and meetings
# you declined, for the columns this Calendar database has (Apple does not
# document it): CalendarItem.status 3 is cancelled and Participant.status 3
# is declined, as EKEventStatus and EKParticipantStatus number them. Read
# once per provider run.
calendar_filters() {
    local item participant calendar failed=
    item=$(calendar_columns CalendarItem) || failed=1
    participant=$(calendar_columns Participant) || failed=1
    calendar=$(calendar_columns Calendar) || failed=1
    calendar_where=
    calendar_join=
    calendar_name="''"
    calendar_item="''"
    calendar_id=
    # The event's identifier (EKCalendarItem.calendarItemIdentifier, which
    # OmniWM's calendar event ids start with), so Join goes with its own
    # event (links.luau).
    [[ $item == *' UUID '* ]] && calendar_item="coalesce(ci.UUID, '')"
    if [[ $item == *' calendar_id '* && $calendar == *' title '* ]]; then
        calendar_join="left join Calendar cal on cal.ROWID = ci.calendar_id"
        calendar_name="coalesce(cal.title, '')"
        [[ $calendar == *' UUID '* ]] && calendar_id="coalesce(cal.UUID, '')"
    fi
    [[ $item == *' all_day '* ]] && calendar_where+=" and coalesce(ci.all_day, 0) = 0"
    [[ $item == *' status '* ]] && calendar_where+=" and coalesce(ci.status, 0) != 3"
    if [[ $item == *' self_attendee_id '* && $participant == *' status '* ]]; then
        calendar_where+=" and not exists (select 1 from Participant p where p.ROWID = ci.self_attendee_id and p.status = 3)"
    fi
    # Only once every table's columns were read: a locked database at the
    # first read must not leave a filter out for the rest of the run.
    [[ -z $failed && $item == *[a-z]* ]] && calendar_checked=1
}

# The calendars hidden in OmniWM's settings (All styles > Calendars), into
# hidden_calendars. OmniWM keeps their EKCalendar.calendarIdentifier, the
# UUID column of Calendar's database, in the top-level hiddenCalendars of
# shell.luau. Its own calendar data leaves them out already, but the helper
# reads the meetings itself.
SHELL_CONFIG=${SETTINGS:h}/shell/shell.luau
typeset -a hidden_calendars
calendars_hidden() {
    hidden_calendars=()
    [[ -r $SHELL_CONFIG ]] && source_ok settings.awk || return 0
    hidden_calendars=(${(f)"$(awk -v only=calendars -f "$(source_path settings.awk)" $SHELL_CONFIG 2>/dev/null)"})
}

# A reading that says the meetings cannot be read ($1: no-access, no-calendar
# or query-failed). After a failed query, alerts go on from the last good
# reading for MEETINGS_KEEP seconds, unless a calendar was hidden since.
# Without access they stop at once: that is gone, not just late.
# meetings_read_at, meetings_read_hidden: when that reading was made, and the
# calendars hidden then.
meetings_read_at=0
typeset -a meetings_read_hidden
meetings_failed() {
    meetings_key=
    local -a newly_hidden=(${hidden_calendars:|meetings_read_hidden})
    if [[ $1 != query-failed ]] ||
        (( ${#newly_hidden} || SECONDS - meetings_read_at >= MEETINGS_KEEP )); then
        meeting_reading="{\"at\":$EPOCHSECONDS,\"meetings\":[]}"
        meeting_starts=()
    fi
    publish_kept mullion.meetings "{\"at\":$EPOCHSECONDS,\"error\":\"$1\",\"meetings\":[]}" \
        $MEETING_REQUERY "error $1"
}

# Calendar's database cannot be read: no-access when macOS refuses it (no
# Full Disk Access for the helper: "authorization denied") or it is not
# there, else query-failed. "unable to open database file" on its own is not
# a refusal: sqlite3 also says it when the write-ahead log's files are
# missing. $1: sqlite3's error output.
meetings_error() {
    if [[ ! -e $CALENDAR_DB || $1 == *(authoriz|ermission|not permitted)* ]]; then
        print -r -- no-access
    else
        print -r -- query-failed
    fi
}

# jq: the meetings that may alert ($quiet: the quietCalendars, trimmed);
# meetings in a quiet calendar are left out. Names match in any case with a
# regex, as jq's own ascii_downcase leaves letters such as Ü alone.
LOUD='def loud: select((.calendar // "" | gsub("^\\s+|\\s+$"; "")) as $c
    | any($quiet[]; gsub("(?<c>[\\[\\](){}.*+?^$|\\\\])"; "\\\(.c)") as $name | $c | test("\\A" + $name + "\\z"; "i")) | not);'

# The rows meetings.jq reads, [{start, finish, title, calendar, item, text}],
# of the meetings starting from $1 to $2 (Unix seconds), into
# $JOBS/calendar.out; on failure returns 1 with the error in REPLY.
# meetings_rows_db reads Calendar's database, meetings_rows_mh asks
# mullion-helper, which exits 77 without Calendars access. When one that
# answered in the last MH_MEETINGS_GRACE seconds cannot be asked (a brew
# upgrade, or a slow signature check of the new one), that is late, not
# refused. mh_meetings_at: when it last answered.
MH_MEETINGS_GRACE=300
mh_meetings_at=
meetings_rows_db() {
    REPLY=no-access
    [[ -r $CALENDAR_DB ]] || return 1
    [[ -n $calendar_checked ]] || calendar_filters
    local from=$(( $1 - APPLE_EPOCH )) to=$(( $2 - APPLE_EPOCH )) hidden= id
    if [[ -n $calendar_id ]] && (( ${#hidden_calendars} )); then
        local -a ids
        for id in $hidden_calendars; do
            ids+="'${id//\'/''}'"
        done
        hidden=" and $calendar_id not in (${(j:, :)ids})"
    fi
    # Occurrences, so repeating meetings count too, with the text a link can
    # be in. Read-only: Calendar keeps writing the database meanwhile.
    calendar_sql "
        select cast(coalesce(oc.occurrence_start_date, oc.occurrence_date) + $APPLE_EPOCH as integer) as start,
            cast(coalesce(oc.occurrence_start_date, oc.occurrence_date) + $APPLE_EPOCH
                + coalesce(ci.end_date - ci.start_date, 0) as integer) as finish,
            ci.summary as title,
            $calendar_name as calendar,
            $calendar_item as item,
            coalesce(ci.conference_url, '') || ' ' || coalesce(ci.conference_url_detected, '') || ' ' ||
            coalesce(ci.url, '') || ' ' || coalesce(l.title, '') || ' ' || coalesce(ci.description, '') as text
        from OccurrenceCache oc
        join CalendarItem ci on ci.ROWID = oc.event_id
        left join Location l on l.ROWID = ci.location_id
        $calendar_join
        where coalesce(oc.occurrence_start_date, oc.occurrence_date) between $from and $to$calendar_where$hidden" \
        -json
    if (( $? )); then
        calendar_read err
        REPLY=$(meetings_error "$REPLY")
        return 1
    fi
    # Without all the filters, declined meetings and quiet calendars would
    # alert: tried again at the next pass.
    if [[ -z $calendar_checked ]]; then
        calendar_read out
        REPLY=query-failed
        return 1
    fi
}
meetings_rows_mh() {
    if [[ -z $MH || -z ${mh_features[meetings]:-} ]]; then
        REPLY=no-access
        [[ -n $mh_meetings_at ]] && (( SECONDS - mh_meetings_at < MH_MEETINGS_GRACE )) &&
            REPLY=query-failed
        return 1
    fi
    local id result
    local -a hide
    for id in $hidden_calendars; do
        hide+=(--hide "$id")
    done
    TOOL_TIMEOUT=$CALENDAR_TIMEOUT TIMED_ERR=/dev/null timed $JOBS/calendar.out \
        "$MH" meetings --from $1 --to $2 $hide
    result=$?
    if (( ! result )); then
        mh_meetings_at=$SECONDS
        return 0
    fi
    calendar_read out
    REPLY=query-failed
    if (( result == 77 )); then
        REPLY=no-calendar
        mh_meetings_at=
    fi
    return 1
}

# Calendar's database is queried only when it changed (the database or its
# write-ahead log, where Calendar writes first), shell.luau did (the hidden
# calendars), or the reading was last sent MEETING_REQUERY seconds ago, and
# the reading is sent only when it changed or then (publish_kept): a meeting that ended may stay in the reading that
# long, but the widgets judge it by its end (links.luau) and meetings_due by
# the time now. meetings_key: the files' keys at the last good reading; a
# failed one is tried again at the next pass. So is one from mullion-helper:
# where the database cannot be read, its files need not tell of a change.
meetings_key=
meetings_refresh() {
    next_meetings=$(( SECONDS + MEETING_POLL ))
    local REPLY key
    file_key $CALENDAR_DB
    key=$REPLY
    file_key $CALENDAR_DB-wal
    key+=" / $REPLY"
    file_key $SHELL_CONFIG
    key+=" / $REPLY"
    [[ -n $meetings_key && $key == "$meetings_key" ]] &&
        (( SECONDS - ${sent_at[mullion.meetings]:-0} < MEETING_REQUERY )) && return
    if ! source_ok meetings.jq; then
        meetings_failed query-failed
        return
    fi
    calendars_hidden
    # From 12 hours back, so a meeting that is still on keeps its Join
    # button until it ends (meetings.jq drops the finished ones).
    local from=$(( EPOCHSECONDS - 12 * 3600 )) to=$(( EPOCHSECONDS + 36 * 3600 ))
    if ! meetings_rows_db $from $to; then
        # mullion-helper only where macOS refuses the database: when a query
        # fails (Calendar holds its lock, say), the next pass tries again,
        # rather than drop the links that only the database has.
        if [[ $REPLY != no-access ]] || ! meetings_rows_mh $from $to; then
            meetings_failed $REPLY
            return
        fi
        key=
    fi
    # sqlite3 prints nothing for no rows. Timed like sqlite3, as the texts are
    # other people's.
    [[ -s $JOBS/calendar.out ]] || print -r -- '[]' >|$JOBS/calendar.out
    local reading=
    TOOL_TIMEOUT=$CALENDAR_TIMEOUT TIMED_ERR=/dev/null timed $JOBS/meetings.out \
        $JQ -c --argjson at $EPOCHSECONDS --argjson endless $ENDLESS --argjson budget $VALUE_BUDGET \
        -f "$(source_path meetings.jq)" $JOBS/calendar.out && reading=$(<$JOBS/meetings.out)
    rm -f $JOBS/meetings.out
    calendar_read out
    if [[ -z $reading ]]; then
        meetings_failed query-failed
        return
    fi
    meeting_reading=$reading
    meetings_read_at=$SECONDS
    meetings_read_hidden=("${hidden_calendars[@]}")
    # meetings.jq keeps the reading under OmniWM's limit, but should OmniWM
    # still refuse it, the panel would go on showing the last reading it
    # took: replace that with an error, and say why in the provider's log.
    # An omniwmctl that was stopped (exit 128 and over: OmniWM busy) is not a
    # refusal; the next pass sends it again.
    if publish_kept mullion.meetings "$reading" $MEETING_REQUERY "${reading#\{\"at\":<->,}"; then
        meetings_key=$key
    elif (( $? < 128 )); then
        print -ru2 -- "mullion helper: OmniWM did not take the meetings reading (${#reading} characters)"
        meetings_failed query-failed
    fi
    # The meetings that may alert, "<start> <end> <link>" (meetings_due's
    # order): quiet calendars are left out.
    meeting_starts=(${(f)"$($JQ -r --argjson quiet "$quiet" "$LOUD"'
        .meetings[] | loud | "\(.start) \(.end) \(.url // "")"' <<<"$reading" 2>/dev/null)"})
}

# Alert once per meeting, from ALERT_BEFORE seconds before a meeting with a
# call until ALERT_AFTER seconds after it starts, unless it is over by then.
# alerted is keyed by start and a digest of start and link (see alert_key),
# so meetings starting at the same time are told apart. jq runs only
# when a meeting not yet alerted is in that window, once for all due
# meetings: four lines each (start, end, link, title on one line). The
# alerted file is read again and written under a lock meanwhile, so a second
# helper instance (another bar or profile) does not alert the same meeting.
# While the other instance holds the lock, this pass leaves the alerts to it
# and the next pass looks again; without a lock file to lock (an unwritable
# cache), the alerts go out unlocked.
meetings_alert() {
    local key start end rest due= REPLY
    # The meeting card's second trigger (meeting_card); a failure is left
    # alone, as the card may well show.
    if (( card_recheck && EPOCHSECONDS >= card_recheck )); then
        card_recheck=0
        TIMED_ERR=/dev/null ctl_run /dev/null shell trigger mullion-live alert
    fi
    for key in $meeting_starts; do
        start=${key%% *} rest=${key#* }
        end=${rest%% *}
        [[ $start == <-> && $end == <-> ]] || continue
        # Over already: meetings_due would skip it, so it is never alerted.
        (( end > EPOCHSECONDS )) || continue
        (( start - EPOCHSECONDS <= ALERT_BEFORE && EPOCHSECONDS - start <= ALERT_AFTER )) || continue
        alert_key $start "${rest#* }" || continue
        [[ ${alerted[$REPLY]:-} != 1 ]] && { due=1; break }
    done
    [[ -n $due ]] || return 0
    local lock=
    # flock needs the file to be there.
    [[ -e $ALERTED.lock ]] || { cache_dir && : >>$ALERTED.lock } 2>/dev/null
    if [[ -e $ALERTED.lock ]]; then
        zsystem flock -t 0.3 -i 0.05 -f lock $ALERTED.lock 2>/dev/null
        case $? in
            0) ;;
            2) return 0 ;; # held: the other instance is alerting
            *) lock= ;;
        esac
    fi
    alerted_load
    meetings_due
    [[ -n $lock ]] && zsystem flock -u $lock
    return 0
}

# The due meetings' alerts (see meetings_alert). A meeting is over at its
# end (meetings.jq works it out); the reading may be a minute old, so that
# is checked again here. The reading holds each event, so an invite in two
# calendars is there twice: quiet calendars are left out first, then each
# start and link alerts once, so the copy in an audible calendar still
# alerts. Those not alerted yet go out together (meetings_show).
meetings_due() {
    local start finish url title key REPLY
    local -a fields due
    fields=("${(@f)$($JQ -r --argjson now $EPOCHSECONDS --argjson before $ALERT_BEFORE \
        --argjson after $ALERT_AFTER --argjson quiet "$quiet" "$LOUD"'
        [.meetings[] | select(.start - $now <= $before and $now - .start <= $after) | loud
            | select(.end > $now)]
        | reduce .[] as $m ([]; if any(.[]; .start == $m.start and .url == $m.url) then . else . + [$m] end)
        | .[]
            | .start, .end, (.url // ""),
              (if (.title // "") == "" then "Meeting" else .title end | gsub("[\\r\\n\\t]"; " "))' \
        <<<"$meeting_reading" 2>/dev/null)}")
    while (( ${#fields} >= 4 )); do
        start=$fields[1] finish=$fields[2] url=$fields[3] title=$fields[4]
        fields=("${(@)fields[5,-1]}")
        alert_key $start "$url" || continue
        key=$REPLY
        [[ ${alerted[$key]:-} == 1 ]] || due+=($start $finish "$url" "$title" "$key")
    done
    (( ${#due} )) && meetings_show "${due[@]}" && alerted_save
}

# A meeting's key in alerted, alert_tries and the alerted file ($1: start,
# $2: link), in REPLY: "<start> <SHA-256 of start and link>", so the link,
# which often carries the passcode, is never written to disk. Each is
# worked out once per run (alert_keys).
typeset -A alert_keys
alert_key() {
    local plain="$1 $2" sum
    REPLY=${alert_keys[$plain]:-}
    [[ -n $REPLY ]] && return 0
    [[ $1 == <-> ]] || return 1
    sum=$(print -rn -- "$plain" | /usr/bin/shasum -a 256 2>/dev/null) || return 1
    sum=${sum%% *}
    [[ $sum =~ '^[0-9a-f]{64}$' ]] || return 1
    REPLY="$1 $sum"
    alert_keys[$plain]=$REPLY
}

# Meetings already alerted, kept in a file for a day: "<start> <digest>"
# lines (see alert_key), added to the ones this run remembers. Lines of any
# other form (an older helper's) are left out.
ALERTED=$CACHE/alerted
alerted_load() {
    [[ -r $ALERTED ]] || return 0
    local line
    for line in ${(f)"$(<$ALERTED)"}; do
        [[ $line =~ '^[0-9]+ [0-9a-f]{64}$' ]] && (( EPOCHSECONDS - ${line%% *} < ALERT_KEEP )) && alerted[$line]=1
    done
}

# Keeps only the entries of the associative array named $1 whose key starts
# with a start under ALERT_KEEP seconds old. The array is rebuilt rather
# than unset key by key, as unset would read brackets in a link as part of
# the subscript.
alerts_prune() {
    local key value
    local -a fresh
    for key value in "${(@Pkv)1}"; do
        [[ ${key%% *} == <-> ]] && (( EPOCHSECONDS - ${key%% *} < ALERT_KEEP )) && fresh+=("$key" "$value")
    done
    set -A $1 "${fresh[@]}"
}

# Meetings over a day old leave the file and this run's memory alike
# (alerted, alert_tries, card_at and alert_keys), so none grows for as long as the
# provider runs. The file is written privately (cache_write).
alerted_save() {
    local key REPLY
    local -a keep
    alerts_prune alerted
    alerts_prune alert_tries
    alerts_prune card_at
    alerts_prune alert_keys
    for key in ${(k)alerted}; do
        [[ ${alerted[$key]} == 1 ]] && keep+=$key
    done
    cache_write $ALERTED "${(F)keep}"$'\n'
    return 0
}

# The video service of a call link, by its host (as links.luau does), in
# REPLY; empty for any other host.
call_service() {
    local host=${${1:l}#https://}
    host=${host%%[/?#]*}
    case $host in
        meet.google.com) REPLY="Google Meet" ;;
        zoom.us|*.zoom.us) REPLY="Zoom" ;;
        teams.microsoft.com|teams.live.com|teams.cloud.microsoft) REPLY="Microsoft Teams" ;;
        webex.com|*.webex.com) REPLY="Webex" ;;
        *) REPLY= ;;
    esac
}

# The meeting card of the meetings due now ($@: start, end, link, title and
# alerted key of each): publishes the first as mullion.alert, the rest as
# its `others`, then triggers the live widget, which opens its panel for the
# card unless it is open already (meetings.openCard in
# lib/mullion/meetings.luau). The widget gets them all, as only it knows
# which were ignored and whether the card is on. The value stays under
# OmniWM's 4,096-byte limit: one of the others goes without its link, or not
# at all, when it would not fit. The alert keeps the `at` of its first try,
# so trying again neither opens the card twice nor brings back one answered.
# CARD_CHECK seconds later meetings_alert triggers once more, so the widget
# can check that the panel did open. OmniWM answers the trigger "not_found"
# (on stdout) when the live widget is not on the bar; meetings_show tells
# that apart from other failures. Fails without showing the card.
meeting_card() {
    local card key=$5
    local at=${card_at[$key]:-$EPOCHSECONDS}
    card_at[$key]=$at
    card=$(print -rl -- "$@" | $JQ -Rnc --argjson at $at --argjson budget $VALUE_BUDGET '
        def size: tojson | utf8bytelength;
        [inputs] as $in
        | [range(0; $in | length; 5) | {start: ($in[.] | tonumber), finish: ($in[. + 1] | tonumber),
            url: $in[. + 2], title: $in[. + 3][0:300]}] as $all
        | reduce $all[1:][] as $one ({at: $at} + $all[0];
            (.others += [$one]) as $whole | (.others += [$one | del(.url)]) as $bare
            | if ($whole | size) <= $budget then $whole elif ($bare | size) <= $budget then $bare else . end)') || return
    publish mullion.alert "$card" || return
    TIMED_ERR=$JOBS/trigger.err ctl_run $JOBS/trigger.out shell trigger mullion-live alert || return
    card_recheck=$(( EPOCHSECONDS + CARD_CHECK ))
}

# "14:30–15:00" or "2:30 PM–3:00 PM" into REPLY ($1: start, $2: end), as macOS
# writes times for the user, who may have chosen another clock than the
# region's. The 24-hour clock when macOS does not answer in time.
clock_range() {
    local from to
    REPLY=
    TOOL_TIMEOUT=$LOOP_TIMEOUT TIMED_ERR=/dev/null timed $JOBS/clock.out osascript -l JavaScript -e '
        function run(times) {
            ObjC.import("Foundation")
            return times.map(t => $.NSDateFormatter.localizedStringFromDateDateStyleTimeStyle(
                $.NSDate.dateWithTimeIntervalSince1970(Number(t)), 0, 1).js).join("–")
        }' $1 $2 && REPLY=$(<$JOBS/clock.out)
    rm -f $JOBS/clock.out
    [[ -n $REPLY ]] && return
    strftime -s from %H:%M $1
    strftime -s to %H:%M $2
    REPLY="$from–$to"
}

# The alert of the meetings due now ($@: as meeting_card takes them): the
# meeting card, else a notification for each. Fails when it is to be tried
# again on the next pass.
meetings_show() {
    local answer key first=$5 notify= start finish url title
    : >|$JOBS/trigger.out >|$JOBS/trigger.err
    if ! meeting_card "$@"; then
        answer=$(<$JOBS/trigger.out)$'\n'$(<$JOBS/trigger.err)
        # No Live Activity capsule: notify. Any other failure (OmniWM busy, a
        # timeout) may still have shown the card, so try again on the next
        # pass instead of notifying as well, up to CARD_TRIES passes: the
        # widget opens each alert once (meeting_card), and an OmniWM that
        # keeps failing still leaves a notification.
        if [[ $answer != *not_found* ]]; then
            alert_tries[$first]=$(( ${alert_tries[$first]:-0} + 1 ))
            if (( alert_tries[$first] < CARD_TRIES )); then
                alerted[$first]=0
                return 1
            fi
        fi
        notify=1
    fi
    for start finish url title key in "$@"; do
        alerted[$key]=1
        [[ -n $notify ]] && meeting_notice $start $finish "$url" "$title"
    done
    return 0
}

# One meeting's notification ($1: start, $2: end, as meetings.jq works it
# out, $3: link, $4: title).
meeting_notice() {
    local detail REPLY
    clock_range $1 $2
    detail=$REPLY
    call_service $3
    [[ -n $REPLY ]] && detail+=" · $REPLY"
    meetings_notify "$4" "$3" "$detail"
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

# Without the meeting card, a macOS notification instead ($1: title, $2:
# link, $3: detail). With terminal-notifier installed, clicking it opens the
# call; otherwise it only tells. terminal-notifier is looked up on every
# use, so installing it later works without restarting OmniWM.
meetings_notify() {
    local title=$1 url=$2 notifier
    if notifier=$(find_tool terminal-notifier); then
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
