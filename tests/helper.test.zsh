#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Tests for the helper provider (styles/mullion/widgets/mullion-helper): call links
# (meetings.jq), the statusBar.showIcon parser (settings.awk), the
# Calendar query against a small database laid out like macOS Calendar's,
# when meeting alerts go out, call services, the device readings, background
# jobs and timeouts. Run: zsh tests/helper.test.zsh
# Needs /usr/bin/jq and /usr/bin/sqlite3 (macOS 15 and later).

source ${0:A:h}/lib.zsh

# ---- meetings.jq: call links ----

link_of() {
    /usr/bin/jq -r --argjson at 0 --argjson endless 900 -f $HELPER_DIR/meetings.jq \
        <<<"$(/usr/bin/jq -cn --arg t "$1" '[{start: 1, finish: 2, title: "m", text: $t}]')" \
        | /usr/bin/jq -r '.meetings[0].url // "none"'
}

check "meet" "$(link_of 'see https://meet.google.com/abc-defg-hij now')" "https://meet.google.com/abc-defg-hij"
check "zoom" "$(link_of 'https://zoom.us/j/123?pwd=x')" "https://zoom.us/j/123?pwd=x"
check "zoom subdomain" "$(link_of 'https://acme.zoom.us/j/123')" "https://acme.zoom.us/j/123"
check "zoom personal room" "$(link_of 'https://zoom.us/my/someone')" "https://zoom.us/my/someone"
check "zoom lookalike" "$(link_of 'https://evilzoom.us/j/123')" "none"
check "zoom suffix lookalike" "$(link_of 'https://zoom.us.evil.com/j/123')" "none"
check "zoom after lookalike" "$(link_of 'https://evilzoom.us/j/1 https://zoom.us/j/2')" "https://zoom.us/j/2"
check "teams classic" "$(link_of 'https://teams.microsoft.com/l/meetup-join/19%3a/0?context=x')" \
    "https://teams.microsoft.com/l/meetup-join/19%3a/0?context=x"
check "teams meet" "$(link_of 'https://teams.microsoft.com/meet/123?p=abc')" "https://teams.microsoft.com/meet/123?p=abc"
check "teams live" "$(link_of 'https://teams.live.com/meet/9876')" "https://teams.live.com/meet/9876"
check "teams cloud" "$(link_of 'https://teams.cloud.microsoft/meet/123?p=abc')" "https://teams.cloud.microsoft/meet/123?p=abc"
check "teams cloud classic" "$(link_of 'https://teams.cloud.microsoft/l/meetup-join/19%3a/0')" "https://teams.cloud.microsoft/l/meetup-join/19%3a/0"
check "teams cloud lookalike" "$(link_of 'https://teams.cloud.microsoft.evil.com/meet/1')" "none"
check "webex" "$(link_of 'https://acme.webex.com/acme/j.php?MTID=m12ab')" "https://acme.webex.com/acme/j.php?MTID=m12ab"
check "webex personal room" "$(link_of 'https://acme.webex.com/meet/some.one')" "https://acme.webex.com/meet/some.one"
check "webex web app" "$(link_of 'https://acme.webex.com/webappng/sites/acme/meeting/info/12ab')" "https://acme.webex.com/webappng/sites/acme/meeting/info/12ab"
check "webex help and dial-in" "$(link_of 'https://help.webex.com/article/1 https://acme.webex.com/acme/globalcallin.php?MTID=m1')" "none"
check "webex lookalike" "$(link_of 'https://evilwebex.com/meet/1 https://webex.com.evil.com/meet/1')" "none"
# Outlook Safe Links: the wrapped link, decoded once, held to the same hosts.
safe=https://eur01.safelinks.protection.outlook.com
check "safe link" "$(link_of "Join <$safe/?url=https%3A%2F%2Fteams.microsoft.com%2Fl%2Fmeetup-join%2F19%253ameeting_x%2540thread.v2%2F0%3Fcontext%3D%257b%2522Tid%2522%257d&data=05%7C01&reserved=0> now")" \
    "https://teams.microsoft.com/l/meetup-join/19%3ameeting_x%40thread.v2/0?context=%7b%22Tid%22%7d"
check "safe link in HTML" "$(link_of "<a href=\"$safe/?url=https%3A%2F%2Facme.zoom.us%2Fj%2F1%3Fpwd%3Dx%26from%3Daddon&amp;amp;data=05\">join</a>")" \
    "https://acme.zoom.us/j/1?pwd=x&from=addon"
check "safe link, url not first" "$(link_of "$safe/ap/t-1/?x=1&url=https%3A%2F%2Fzoom.us%2Fj%2F1&data=0")" "https://zoom.us/j/1"
check "safe link order" "$(link_of "$safe/?url=https%3A%2F%2Fzoom.us%2Fj%2F1&data=0 https://zoom.us/j/2")" "https://zoom.us/j/1"
check "safe link to a lookalike" "$(link_of "$safe/?url=https%3A%2F%2Fevilzoom.us%2Fj%2F1&data=0")" "none"
check "safe link lookalike" "$(link_of 'https://safelinks.protection.outlook.com.evil.com/?url=https%3A%2F%2Fzoom.us%2Fj%2F1')" "none"
check "safe link keeps unsafe escapes" "$(link_of "$safe/?url=https%3A%2F%2Fzoom.us%2Fj%2F1%3Fa%3D%22%3C%0A%20b&data=0")" "https://zoom.us/j/1?a=%22%3C%0A%20b"
check "html escapes" "$(link_of '<a href="https://zoom.us/j/1?a=1&amp;b=2">join</a>')" "https://zoom.us/j/1?a=1&b=2"
check "trailing punctuation" "$(link_of 'Join (https://zoom.us/j/1).')" "https://zoom.us/j/1"
check "no link" "$(link_of 'Lunch at the usual place')" "none"
# Anyone can send an invite, so no text may hold the reading up: a link too
# long to be one is skipped, and only the start of a huge text is read.
zmodload zsh/datetime
huge() { # $1: name, $2: perl that prints the text, $3: the link wanted
    typeset -F began=$EPOCHREALTIME
    local got
    perl -e "$2; print ' https://zoom.us/j/2'" >|$WORK/huge
    /usr/bin/jq -Rsc '[{start: 1, finish: 2, title: "m", text: .}]' $WORK/huge >|$WORK/huge.json
    got=$(perl -e 'alarm 10; exec @ARGV' /usr/bin/jq -r --argjson at 0 --argjson endless 900 \
        -f $HELPER_DIR/meetings.jq $WORK/huge.json 2>/dev/null | /usr/bin/jq -r '.meetings[0].url // "none"')
    check "huge: $1" "$got" "$3"
    check "huge: $1, quickly" "$(( EPOCHREALTIME - began < 10 ))" "1"
}
huge "escapes" "print '$safe/?url=', '%41' x 33000" "https://zoom.us/j/2"
huge "punctuation" "print 'https://zoom.us/j/1', ')' x 50000, 'x'" "https://zoom.us/j/2"
huge "safe links in one" "print '$safe/?x=1&' x 20000" "https://zoom.us/j/2"
huge "many safe links" "print '$safe/?url=https://a.example/ ' x 20000" "none"

# The rows reach back 12 hours: finished meetings go, running ones stay.
kept_at() {
    /usr/bin/jq -r --argjson at 1000 --argjson endless 900 -f $HELPER_DIR/meetings.jq \
        <<<"[{\"start\": $1, \"finish\": $2, \"title\": \"m\", \"text\": \"https://zoom.us/j/1\"}]" \
        | /usr/bin/jq -r '.meetings | length'
}
check "running meeting kept" "$(kept_at 0 2000)" "1"
check "finished meeting dropped" "$(kept_at 0 900)" "0"
check "endless meeting kept briefly" "$(kept_at 500 500)" "1"
check "endless meeting dropped later" "$(kept_at 50 50)" "0"
# The ENDLESS window is only for a meeting without a valid end: one whose
# end has passed is over, however recently it started.
check "ended meeting not kept by the endless window" "$(kept_at 500 900)" "0"
check "end before start counts as none" "$(kept_at 500 400)" "1"
check "missing end counts as none" "$(/usr/bin/jq -r --argjson at 1000 --argjson endless 900 -f $HELPER_DIR/meetings.jq \
    <<<'[{"start": 500, "title": "m", "text": "https://zoom.us/j/1"}]' | /usr/bin/jq '.meetings | length')" "1"

# OmniWM refuses a shell value over 4,096 bytes and keeps the old one: the
# reading stays within the budget (3,800 bytes) with whole meetings, those
# running first, then the soonest.
many=$(/usr/bin/jq -cn '[range(0; 200) as $i | {start: (2000 + $i * 60), finish: (2000 + $i * 60 + 1800),
    title: "Weekly sync with the platform team \($i)", calendar: "Work",
    text: "https://acme.zoom.us/j/8\($i)123456789?pwd=AbCdEfGhIjKlMnOpQrStUvWxYz012345.1"}]
    + [{start: 500, finish: 5000, title: "Running", calendar: "Work", text: "https://zoom.us/j/99"}]')
reading=$(/usr/bin/jq -c --argjson at 1000 --argjson endless 900 -f $HELPER_DIR/meetings.jq <<<"$many")
check "many: under the limit" "$(( $(print -rn -- "$reading" | wc -c) <= 3800 ))" "1"
check "many: some kept" "$(( $(/usr/bin/jq '.meetings | length' <<<"$reading") >= 10 ))" "1"
check "many: running kept" "$(/usr/bin/jq -r '.meetings[0].title' <<<"$reading")" "Running"
check "many: the soonest" "$(/usr/bin/jq -r '[.meetings[1:][] | .start] | . == ([range(0; length)] | map(2000 + . * 60))' <<<"$reading")" "true"
check "many: whole entries" "$(/usr/bin/jq -r '[.meetings[1:][] | .url | test("pwd=[A-Za-z0-9]{32}\\.1$")] | all' <<<"$reading")" "true"
# Multi-byte titles count by their UTF-8 bytes.
wide=$(/usr/bin/jq -cn '[range(0; 100) as $i | {start: (2000 + $i), finish: 9000, title: ("会議" * 20),
    text: "https://zoom.us/j/\($i)"}]')
reading=$(/usr/bin/jq -c --argjson at 1000 --argjson endless 900 -f $HELPER_DIR/meetings.jq <<<"$wide")
check "many: UTF-8 bytes" "$(( $(print -rn -- "$reading" | wc -c) <= 3800 ))" "1"
# A stranger's invite with a huge title or calendar name cannot fill the
# budget and push a real meeting out.
long=$(/usr/bin/jq -cn '[{start: 1500, finish: 9000, title: ("x" * 3600), calendar: ("c" * 3600), text: "https://zoom.us/j/1"},
    {start: 2000, finish: 9000, title: "Real", calendar: "Work", text: "https://zoom.us/j/2"}]')
reading=$(/usr/bin/jq -c --argjson at 1000 --argjson endless 900 -f $HELPER_DIR/meetings.jq <<<"$long")
check "long title: cut" "$(/usr/bin/jq -r '.meetings[0] | "\(.title | length) \(.calendar | length)"' <<<"$reading")" "200 200"
check "long title: real meeting kept" "$(/usr/bin/jq -r '.meetings[1].title' <<<"$reading")" "Real"

# Every meeting keeps its event identifier (item) and calendar, so the
# panel matches each event by its own identifier. Meetings with the same
# start and title go in whole or not at all.
pair='[{"start": 2000, "finish": 3000, "title": "Sync", "calendar": "Work", "item": "A", "text": "https://zoom.us/j/1"},
    {"start": 2000, "finish": 3000, "title": "Sync", "calendar": "Home", "item": "B", "text": "https://zoom.us/j/2"},
    {"start": 2500, "finish": 3000, "title": "Solo", "calendar": "Work", "item": "C", "text": "https://zoom.us/j/3"}]'
check "item: kept for a pair" "$(/usr/bin/jq -c --argjson at 1000 --argjson endless 900 -f $HELPER_DIR/meetings.jq <<<"$pair" \
    | /usr/bin/jq -c '[.meetings[] | .item // "-"]')" '["A","B","C"]'
check "item: a pair whole or not at all" "$(/usr/bin/jq -c --argjson at 1000 --argjson endless 900 --argjson budget 180 \
    -f $HELPER_DIR/meetings.jq <<<"$pair" | /usr/bin/jq -c '[.meetings[].title]')" '["Solo"]'
# The same invite in two calendars, one link: each event stays, with its
# calendar and identifier (the quiet-calendar filter and Join need both).
twice='[{"start": 2000, "finish": 3000, "title": "Sync", "calendar": "Holidays", "item": "A", "text": "https://zoom.us/j/1"},
    {"start": 2000, "finish": 3000, "title": "Sync", "calendar": "Work", "item": "B", "text": "https://zoom.us/j/1"},
    {"start": 2000, "finish": 3000, "title": "Sync", "calendar": "Work", "text": "https://zoom.us/j/1"}]'
check "item: an invite in two calendars" "$(/usr/bin/jq -c --argjson at 1000 --argjson endless 900 -f $HELPER_DIR/meetings.jq <<<"$twice" \
    | /usr/bin/jq -c '[.meetings[] | "\(.calendar):\(.item // "-")"] | sort')" '["Holidays:A","Work:-","Work:B"]'

# ---- settings.awk: whether OmniWM's menu bar item shows ----

icon_of() {
    print -r -- "$1" >|$WORK/settings.luau
    awk -f $HELPER_DIR/settings.awk $WORK/settings.luau | sed -n 's/^statusbar	//p'
}

check "icon default" "$(icon_of 'return { gaps = 4 }')" "true"
check "icon multi-line" "$(icon_of $'statusBar = {\n    showIcon = false,\n}')" "false"
check "icon one line" "$(icon_of $'return {\n  statusBar = { showIcon = false },\n}')" "false"
check "icon nested" "$(icon_of $'statusBar = {\n  menu = { showIcon = false },\n  showIcon = true,\n}')" "true"
check "icon after nested" "$(icon_of $'statusBar = {\n  menu = { a = 1 },\n  showIcon = false,\n}')" "false"
check "icon comment" "$(icon_of $'statusBar = {\n  -- showIcon = false,\n}')" "true"
check "icon -- in a string" "$(icon_of $'statusBar = { title = "a--b", showIcon = false }')" "false"
check "icon comment after a string" "$(icon_of $'statusBar = { title = "x" } -- showIcon = false')" "true"
check "icon other table" "$(icon_of $'statusBar = { showIcon = true }\nother = { showIcon = false }')" "true"
# Strings are read whole: a brace or quote inside one does not end the table.
check "icon brace in a string" "$(icon_of $'statusBar = {\n  title = "a } b",\n  showIcon = false,\n}')" "false"
check "icon brace in single quotes" "$(icon_of $'statusBar = { title = \'{{\', showIcon = false }')" "false"
check "icon escaped quote" "$(icon_of $'statusBar = { title = "a \\" }", showIcon = false }')" "false"
check "icon long string" "$(icon_of $'statusBar = { title = [[ } ]], showIcon = false }')" "false"
check "icon block comment" "$(icon_of $'statusBar = { --[[ }\n showIcon = true ]] showIcon = false }')" "false"
check "icon commented-out table" "$(icon_of $'--[==[\nstatusBar = { showIcon = false }\n]==]\nstatusBar = { showIcon = true }')" "true"
check "icon last one counts" "$(icon_of $'statusBar = { showIcon = false, showIcon = true }')" "true"
check "icon a field of another" "$(icon_of $'statusBar = { menu.showIcon = false }')" "true"
# enabled = false removes the item, whatever showIcon says.
check "item turned off" "$(icon_of $'statusBar = {\n  showIcon = true,\n  enabled = false,\n}')" "false"
check "item turned on again" "$(icon_of $'statusBar = { enabled = false, enabled = true }')" "true"
check "item enabled of a nested table" "$(icon_of $'statusBar = { menu = { enabled = false } }')" "true"
# Without its icon the item still shows a workspace name, pills or the layout.
check "item: name, no icon" "$(icon_of $'statusBar = { showIcon = false, showWorkspaceName = true }')" "true"
check "item: pills, no icon" "$(icon_of $'statusBar = { showIcon = false, pillStyle = true }')" "true"
check "item: layout, no icon" "$(icon_of $'statusBar = { showIcon = false, showLayout = true }')" "true"
check "item: name off, no icon" "$(icon_of $'statusBar = { showIcon = false, showWorkspaceName = false }')" "false"
check "item: pills but off" "$(icon_of $'statusBar = { pillStyle = true, enabled = false }')" "false"

# ---- settings.awk: the calendars hidden in OmniWM (shell.luau) ----

hidden_of() {
    print -r -- "$1" >|$WORK/shell.luau
    awk -v only=calendars -f $HELPER_DIR/settings.awk $WORK/shell.luau | paste -sd, -
}
check "hidden: none" "$(hidden_of 'return { profile = "mullion" }')" ""
check "hidden: listed" "$(hidden_of $'return {\n    hiddenCalendars = {\n        "A-1",\n        "B-2",\n    },\n    profile = "mullion",\n}')" "A-1,B-2"
check "hidden: commented out" "$(hidden_of $'return {\n    -- hiddenCalendars = { "A-1" },\n    hiddenCalendars = { --[[ "B-2", ]] "C-3" },\n}')" "C-3"
check "hidden: only at the top level" "$(hidden_of 'return { profiles = { mullion = { hiddenCalendars = { "A-1" } } } }')" ""
check "hidden: nothing after the list" "$(hidden_of 'return { hiddenCalendars = { "A-1" }, weather = { "B-2" }, profile = "x" }')" "A-1"

# ---- The provider itself, sourced ----

export HOME=$WORK/home
mkdir -p $HOME
OMNIWM_PROVIDER_OPTIONS='{}'
source $HELPER_DIR/provider.zsh
check "PATH: system folders only" "$PATH" "/usr/bin:/bin:/usr/sbin:/sbin"
# Sourcing set its own EXIT trap; clean up both folders.
trap 'rm -rf $JOBS $WORK' EXIT
[[ $HERE == $HELPER_DIR ]] || { print "FAIL sourcing: HERE is $HERE"; exit 1 }
real_meeting_card=$functions[meeting_card]
# No live widget: OmniWM answers the toggle "not_found".
no_card() { meeting_card() { print -r -- 'error: not_found' >|$JOBS/trigger.out; return 1 } }
real_meetings_notify=$functions[meetings_notify]

# ---- The files the provider loads: checked by their SHA-256 ----

# The hashes in provider.zsh are the files' own: after editing one of
# them, run just pin.
for name in ${(k)SOURCE_SHA256}; do
    check "hash of $name" "$(/usr/bin/shasum -a 256 $HELPER_DIR/$name | cut -d' ' -f1)" "$SOURCE_SHA256[$name]"
done
check "verified" "$(verify_sources)" ""
verify_sources
check "copies used" "$(source_ok meetings.jq && source_path meetings.jq)" "$JOBS/src/meetings.jq"
# A changed file is reported and not used.
mkdir -p $WORK/changed
cp $HELPER_DIR/*.(zsh|awk|jq) $WORK/changed/
print '# changed' >>$WORK/changed/meetings.jq
check "changed file reported" "$(HERE=$WORK/changed verify_sources)" \
    '["state","error","meetings.jq is not the file this helper was approved with: reinstall Mullion"]'
HERE=$WORK/changed verify_sources >/dev/null
check "changed file not used" "$(source_ok meetings.jq || print no)" "no"
# The temporary folder's path may hold spaces.
# (macOS's mktemp by its path: another one first in PATH reads -t otherwise.)
mkdir -p "$WORK/with space"
check "temporary folder with a space" "$(zsh -c '/usr/bin/mktemp() { command /usr/bin/mktemp -d "$work/with space/XXXXXX" }
    work=$2; source "$1"; print -r -- $+functions[hyper_start]' zsh $HELPER_DIR/provider.zsh $WORK 2>&1)" "1"
# just pin: a stale hash is told (just install stops on it), then updated.
mkdir -p $WORK/pin
cp $HELPER_DIR/*.(zsh|awk|jq) $WORK/pin/
print '# changed' >>$WORK/pin/airpods.zsh
HELPER_DIR=$WORK/pin sh $ROOT/tools/pin.sh check 2>/dev/null
check "pin: stale one told" "$?" "1"
HELPER_DIR=$WORK/pin sh $ROOT/tools/pin.sh
check "pin: updated" "$(HELPER_DIR=$WORK/pin sh $ROOT/tools/pin.sh check 2>&1; print $?)" "0"
# A changed part (.zsh) is never run: the helper says so and ends.
mkdir -p $WORK/part
cp $HELPER_DIR/*.(zsh|awk|jq) $WORK/part/
print -r -- 'print ran >>$HOME/ran' >>$WORK/part/airpods.zsh
out=$(zsh $WORK/part/provider.zsh </dev/null 2>&1)
check "changed part: ends" "$?" "1"
check "changed part reported" "$out" \
    '["state","error","airpods.zsh is not the file this helper was approved with: reinstall Mullion"]'
check "changed part not run" "$([[ -e $HOME/ran ]] && print ran || print no)" "no"
# Run as OmniWM does, by its first line: the user's .zshenv is not read, as
# anything it prints would end up in the protocol.
print -r -- 'print from zshenv' >|$HOME/.zshenv
check "the user's .zshenv not read" "$(env -u ZDOTDIR $WORK/part/provider.zsh </dev/null 2>/dev/null)" "$out"
rm $HOME/.zshenv
check "unchanged file used" "$(source_ok settings.awk && print yes)" "yes"
verify_sources

# omniwmctl stand-in: records what it is asked.
CALLS=$WORK/calls
fake_ctl $CALLS
CTL=$WORK/omniwmctl

# Calendar database, as macOS lays it out (the tables and columns used).
calendar_db() { # $1: file, $2: "full" or "old" (no status, all_day or attendees)
    local extra='' uuid=''
    [[ $2 == full ]] && uuid=', UUID text' extra=', all_day integer, status integer, self_attendee_id integer, calendar_id integer, UUID text'
    /usr/bin/sqlite3 $1 "
        create table CalendarItem (ROWID integer primary key, summary text, start_date real, end_date real,
            conference_url text, conference_url_detected text, url text, description text, location_id integer$extra);
        create table OccurrenceCache (event_id integer, occurrence_date real, occurrence_start_date real);
        create table Location (ROWID integer primary key, title text);
        create table Participant (ROWID integer primary key, status integer);
        create table Calendar (ROWID integer primary key, title text$uuid);"
}

now=$EPOCHSECONDS
soon=$(( now + 30 - APPLE_EPOCH )) # starts in 30 s, Core Data time
add_event() { # db id title text extra-columns extra-values
    /usr/bin/sqlite3 $1 "insert into CalendarItem (ROWID, summary, start_date, end_date, description$5)
        values ($2, '$3', $soon, $soon + 1800, '$4'$6);
        insert into OccurrenceCache values ($2, $soon, $soon);"
}

DB=$WORK/full.sqlitedb
calendar_db $DB full
/usr/bin/sqlite3 $DB "insert into Participant values (1, 3), (2, 2);
    insert into Calendar values (1, 'Work', 'CAL-W'), (2, 'Holidays', 'CAL-H');"
add_event $DB 1 'Standup' 'https://zoom.us/j/1' ', status, calendar_id, UUID' ", 1, 1, 'U1'"
add_event $DB 2 'Cancelled' 'https://zoom.us/j/2' ', status' ', 3'
add_event $DB 3 'Declined' 'https://zoom.us/j/3' ', self_attendee_id' ', 1'
add_event $DB 4 'Accepted' 'https://zoom.us/j/4' ', self_attendee_id' ', 2'
add_event $DB 5 'Holiday' 'https://zoom.us/j/5' ', all_day' ', 1'
add_event $DB 6 'Phish' 'https://evilzoom.us/j/6' '' ''
add_event $DB 7 'Standup' 'https://zoom.us/j/7' ', calendar_id, UUID' ", 2, 'U7'"

CALENDAR_DB=$DB
calendar_checked=
: >|$CALLS
meetings_refresh >/dev/null
check "meetings kept" "$($JQ -r '[.meetings[] | "\(.title)@\(.calendar)"] | sort | join(",")' <<<"$meeting_reading")" \
    "Accepted@,Standup@Holidays,Standup@Work"
check "meetings published" "$(grep -c 'shell set mullion.meetings' $CALLS)" "1"
# The query's rows (titles, links, descriptions) do not stay on disk.
check "meetings rows removed" "$(print -l $JOBS/calendar.*(N))" ""
# Meetings keep their event identifiers (EKCalendarItem.calendarItemIdentifier,
# the UUID column).
check "meetings items" "$($JQ -c '[.meetings[] | select(.title == "Standup") | .item] | sort' <<<"$meeting_reading")" '["U1","U7"]'
check "meetings no item without an identifier" "$($JQ -c '[.meetings[] | select(.title == "Accepted") | has("item")]' <<<"$meeting_reading")" '[false]'

# Queried only when the database changed, or once the reading was last
# sent MEETING_REQUERY seconds ago; an unchanged reading is not sent again
# before then, so no widget redraws for it.
calendar_queries() { grep -c . $WORK/sqlite-calls 2>/dev/null || print 0 }
real_calendar_sql=$functions[calendar_sql]
calendar_sql() { print -r -- query >>$WORK/sqlite-calls; eval "$real_calendar_sql" }
rm -f $WORK/sqlite-calls
: >|$CALLS
meetings_refresh >/dev/null
check "meetings: unchanged, not queried" "$(calendar_queries) $(grep -c 'mullion.meetings' $CALLS)" "0 0"
print -rn x >>$DB-wal
meetings_refresh >/dev/null
check "meetings: log changed, queried" "$(calendar_queries)" "1"
check "meetings: same reading, not sent" "$(grep -c 'mullion.meetings' $CALLS)" "0"
sent_at[mullion.meetings]=$(( SECONDS - MEETING_REQUERY ))
meetings_refresh >/dev/null
check "meetings: due, queried and sent" "$(calendar_queries) $(grep -c 'mullion.meetings' $CALLS)" "2 1"
rm -f $DB-wal
functions[calendar_sql]=$real_calendar_sql

# Calendars hidden in OmniWM's settings: their meetings leave the reading,
# and with it the alerts, at the next pass; events without a calendar stay.
SHELL_LUAU=$HOME/.config/omniwm/shell/shell.luau
mkdir -p ${SHELL_LUAU:h}
titles() { $JQ -r '[.meetings[] | "\(.title)@\(.calendar)"] | sort | join(",")' <<<"$meeting_reading" }
print -r -- 'return { hiddenCalendars = { "CAL-H" } }' >|$SHELL_LUAU
meetings_refresh >/dev/null
check "hidden calendar: left out" "$(titles)" "Accepted@,Standup@Work"
check "hidden calendar: no alert" "${#meeting_starts}" "2"
print -r -- "return { hiddenCalendars = { \"it's\", \"CAL-W\" } }" >|$SHELL_LUAU
meetings_refresh >/dev/null
check "hidden calendar: a quote in an identifier" "$(titles)" "Accepted@,Standup@Holidays"
rm $SHELL_LUAU
meetings_refresh >/dev/null
check "hidden calendar: shown again" "$(titles)" "Accepted@,Standup@Holidays,Standup@Work"

# OmniWM refusing the reading (over its limit, say): the panel must not
# keep the last one it took, so an error reading replaces it, and the
# provider's log says why.
print -r -- '#!/bin/sh
printf "%s\n" "$*" >> '${(qq)CALLS}'
case "$4" in *Standup*) exit 1 ;; esac' >|$WORK/omniwmctl-refuses
chmod +x $WORK/omniwmctl-refuses
CTL=$WORK/omniwmctl-refuses
: >|$CALLS
meetings_key= sent_at=()
logged=$(meetings_refresh 2>&1 >/dev/null)
check "refused: error published" "$(grep 'shell set mullion.meetings' $CALLS | tail -1 | sed 's/.*mullion.meetings //' | $JQ -c '{error, meetings}')" \
    '{"error":"query-failed","meetings":[]}'
check "refused: logged" "$(grep -c 'did not take the meetings reading' <<<"$logged")" "1"
check "refused: alerts still read it" "$($JQ '.meetings | length' <<<"$meeting_reading")" "3"
# An omniwmctl that was stopped (OmniWM busy, past LOOP_TIMEOUT) is no
# refusal: no error reading, nothing logged, and the next pass sends it.
print -r -- '#!/bin/sh
printf "%s\n" "$*" >> '${(qq)CALLS}'
case "$4" in *Standup*) exec sleep 10 ;; esac' >|$WORK/omniwmctl-busy
chmod +x $WORK/omniwmctl-busy
CTL=$WORK/omniwmctl-busy LOOP_TIMEOUT=1
: >|$CALLS
meetings_key= sent_at=()
meetings_refresh 2>|$WORK/busy-log >/dev/null
check "busy: no error published" "$(grep -c 'query-failed' $CALLS)" "0"
check "busy: not logged" "$(grep -c 'did not take' $WORK/busy-log)" "0"
CTL=$WORK/omniwmctl LOOP_TIMEOUT=2
: >|$CALLS
meetings_refresh >/dev/null
check "busy: sent at the next pass" "$(grep -c 'shell set mullion.meetings .*Standup' $CALLS)" "1"
CTL=$WORK/omniwmctl

# A jq that hangs on an invite is ended, and the error is told.
real_jq=$JQ saved_timeout=$CALENDAR_TIMEOUT
print -r -- '#!/bin/sh
case "$*" in *meetings.jq*) exec sleep 10 ;; esac
exec '${(qq)real_jq}' "$@"' >|$WORK/jq-hangs
chmod +x $WORK/jq-hangs
JQ=$WORK/jq-hangs CALENDAR_TIMEOUT=1 meetings_key= sent_at=()
: >|$CALLS
typeset -F began=$EPOCHREALTIME
meetings_refresh >/dev/null
check "hung jq: ended" "$(( EPOCHREALTIME - began < 5 ))" "1"
check "hung jq: error published" "$(grep -c 'mullion.meetings.*query-failed' $CALLS)" "1"
check "hung jq: rows removed" "$(print -l $JOBS/(calendar|meetings).*(N))" ""
JQ=$real_jq CALENDAR_TIMEOUT=$saved_timeout meetings_key=

# An older database without those columns still reads.
OLD=$WORK/old.sqlitedb
calendar_db $OLD old
add_event $OLD 1 'Standup' 'https://zoom.us/j/1' '' ''
print -r -- 'return { hiddenCalendars = { "CAL-H" } }' >|$SHELL_LUAU
CALENDAR_DB=$OLD
calendar_checked=
meetings_key=
meetings_refresh >/dev/null
check "old database" "$($JQ -r '[.meetings[].title] | join(",")' <<<"$meeting_reading")" "Standup"
rm $SHELL_LUAU

# A table's columns that could not be read (a locked database): no reading
# goes out without the filters, and they are read again at the next pass.
CALENDAR_DB=$DB
for table in Participant Calendar; do
    calendar_checked= meetings_key= sent_at=()
    calendar_sql() {
        [[ $1 == *"table_info('$table')"* ]] && { : >|$JOBS/calendar.err; return 5 }
        eval "$real_calendar_sql"
    }
    : >|$CALLS
    meetings_refresh >/dev/null
    check "$table locked: error published" "$(grep 'shell set mullion.meetings' $CALLS | sed 's/.*mullion.meetings //' | $JQ -c '{error, meetings}')" \
        '{"error":"query-failed","meetings":[]}'
    check "$table locked: rows removed" "$(print -l $JOBS/calendar.*(N))" ""
    functions[calendar_sql]=$real_calendar_sql
    meetings_refresh >/dev/null
    check "$table read again: filtered" "$($JQ -r '[.meetings[] | "\(.title)@\(.calendar)"] | sort | join(",")' <<<"$meeting_reading")" \
        "Accepted@,Standup@Holidays,Standup@Work"
done

# Alerts: once per meeting; one meeting card for all that are due, and a
# notification for each without the card.
CALENDAR_DB=$DB
calendar_checked=
meetings_key=
meetings_refresh >/dev/null
NOTES=$WORK/notes
meetings_notify() { print -r -- "notify $1" >>$NOTES }
functions[meeting_card]=$real_meeting_card
reset_alerts() { alerted=(); alert_tries=(); card_at=(); card_recheck=0; rm -f $ALERTED }
reset_alerts
: >|$CALLS
: >|$NOTES
meetings_alert
meetings_alert
check "card once" "$(grep -c 'shell trigger mullion-live alert' $CALLS)" "1"
check "card published first" "$(grep -E 'mullion.alert|trigger mullion-live' $CALLS | cut -d ' ' -f 1-3 | paste -sd, -)" \
    "shell set mullion.alert,shell trigger mullion-live"
# CARD_CHECK seconds later, one more trigger (the widget checks the panel
# opened), and no more after it.
check "card recheck planned" "$(( card_recheck > EPOCHSECONDS ))" "1"
card_recheck=$(( EPOCHSECONDS - 1 ))
meetings_alert
meetings_alert
check "card rechecked once" "$(grep -c 'shell trigger mullion-live alert' $CALLS)" "2"
check "card recheck done" "$card_recheck" "0"
check "card reading" "$(grep 'shell set mullion.alert' $CALLS | sed 's/^shell set mullion.alert //' | $JQ -r '[.title, .url, (.finish > .start)] | map(tostring) | join(" ")')" \
    "Accepted https://zoom.us/j/4 true"
# The others go with the card: the widget knows which are ignored and
# whether the card is on, so no notification goes past it.
check "card: the others" "$(grep 'shell set mullion.alert' $CALLS | head -1 | sed 's/^shell set mullion.alert //' | $JQ -r '[.others[].title] | join(",")')" \
    "Standup,Standup"
check "card: no notifications" "$(wc -l <$NOTES | tr -d ' ')" "0"
# What does not fit OmniWM's 4,096 bytes goes without its link.
: >|$CALLS
long=https://zoom.us/j/$(printf 'x%.0s' {1..1900})
meeting_card $now $(( now + 60 )) $long One "k 1" $now $(( now + 60 )) $long Two "k 2" $now $(( now + 60 )) '' "-Three" "k 3"
card=$(grep 'shell set mullion.alert' $CALLS | sed 's/^shell set mullion.alert //')
check "card: fits" "$(( ${#card} < 4096 ))" "1"
check "card: long link dropped" "$($JQ -r '[.others[] | .title + (if has("url") then "+" else "" end)] | join(",")' <<<"$card")" "Two,-Three+"

no_card
reset_alerts
: >|$NOTES
meetings_alert
check "notify without the card" "$(sort $NOTES | paste -sd, -)" "notify Accepted,notify Standup,notify Standup"

# No live widget: OmniWM answers "not_found", which omniwmctl prints on
# stdout: notify at once.
CTL=$WORK/omniwmctl-missing
print -r -- '#!/bin/sh
case "$*" in "shell trigger "*) echo "error: not_found"; exit 1 ;; esac' >|$CTL
chmod +x $CTL
functions[meeting_card]=$real_meeting_card
reset_alerts
: >|$NOTES
meetings_alert
check "card missing: notify" "$(sort $NOTES | paste -sd, -)" "notify Accepted,notify Standup,notify Standup"
check "card missing: not tried again" "${#alert_tries}" "0"

# Any other failure: the card's meeting gets no notification, and its card
# is tried again on the next pass.
print -r -- '#!/bin/sh
echo "error: timeout" >&2
exit 1' >|$CTL
reset_alerts
: >|$NOTES
meetings_alert
check "card busy: no notification" "$(sort $NOTES | paste -sd, -)" ""
alert_key $(( soon + APPLE_EPOCH )) https://zoom.us/j/4
card_key=$REPLY
check "card busy: tried again" "${alerted[$card_key]:-none}" "0"
# After CARD_TRIES passes it stops trying and notifies once.
meetings_alert
meetings_alert
meetings_alert
check "card busy: tries capped" "${alert_tries[$card_key]:-none}" "$CARD_TRIES"
check "card busy: notified at last" "$(sort $NOTES | paste -sd, -)" "notify Accepted,notify Standup,notify Standup"
check "card busy: done" "${alerted[$card_key]:-none}" "1"

# The publish goes through but the trigger times out: the next pass tries
# again with the same alert (its first `at`), so the widget, which opens
# each alert once, neither opens it twice nor brings back one answered.
print -r -- '#!/bin/sh
printf "%s\n" "$*" >> '${(qq)CALLS}'
case "$*" in "shell trigger "*) echo "error: timeout" >&2; exit 1 ;; esac' >|$CTL
reset_alerts
: >|$CALLS
: >|$NOTES
meetings_alert
check "trigger busy: first at kept" "${card_at[$card_key]:-none}" "$(grep 'shell set mullion.alert' $CALLS | sed 's/^shell set mullion.alert //' | $JQ -r .at)"
card_at[$card_key]=12345
meetings_alert
check "trigger busy: tried again" "$(grep -c 'shell trigger mullion-live alert' $CALLS)" "2"
check "trigger busy: same alert" "$(grep 'shell set mullion.alert' $CALLS | tail -1 | sed 's/^shell set mullion.alert //' | $JQ -r .at)" "12345"
check "trigger busy: no recheck" "$card_recheck" "0"
CTL=$WORK/omniwmctl
no_card

# Quiet calendars: no alert, but the meeting stays for its Join button.
quiet='["holidays"]'
reset_alerts
: >|$NOTES
meetings_alert
check "quiet calendar" "$(sort $NOTES | paste -sd, -)" "notify Accepted,notify Standup"
check "quiet calendar: outer spaces" "$($JQ -nc --argjson quiet "$quiet" "$LOUD"'[{calendar: " Holidays "}, {calendar: "Work"}] | map(loud | .calendar)')" '["Work"]'
# Any case, in any alphabet, and the whole name as it is written.
check "quiet calendar: any alphabet" "$($JQ -nc --argjson quiet '["übungen", "ДОМ", "Team (A.B)"]' "$LOUD"'
    [{calendar: "ÜBUNGEN"}, {calendar: "Дом"}, {calendar: "team (a.b)"}, {calendar: "Übungen 2"}, {calendar: "Team (AxB)"}, {}]
    | map(loud | .calendar)')" '["Übungen 2","Team (AxB)",null]'
quiet='[]'

# Alerts survive a restart: a fresh provider reads them back.
check "alerted saved" "$(wc -l <$ALERTED | tr -d ' ')" "2"
alerted=()
: >|$NOTES
meetings_alert
check "no alert after restart" "$(grep -c 'notify Accepted' $NOTES)" "0"
check "quiet meeting still due" "$(sort $NOTES | paste -sd, -)" "notify Standup"
alert_key 1 https://zoom.us/j/old
print -r -- "$REPLY" >>$ALERTED
# An older helper's line, with the link itself, is not read.
print -r -- "$now https://zoom.us/j/legacy" >>$ALERTED
alerted=()
alerted_load
check "old alerts dropped" "${alerted[$REPLY]:-none}" "none"
check "link lines not read" "${alerted[$now https://zoom.us/j/legacy]:-none}" "none"

# The file holds digests, never links (they carry passcodes), in a private
# folder and file. (Saving drops the older helper's line.)
alerted_save
check "alerted: no links on disk" "$(grep -c 'https\|zoom' $ALERTED)" "0"
check "alerted: digests" "$(grep -cvE '^[0-9]+ [0-9a-f]{64}$' $ALERTED)" "0"
check "alerted: private folder" "$(stat -f %Lp $CACHE)" "700"
check "alerted: private file" "$(stat -f %Lp $ALERTED)" "600"
check "alerted: no temporary files" "$(print -r -- $CACHE/alerted.*~*.lock(N))" ""
# A folder left open to others is made private again.
chmod 755 $CACHE
alerted_save
check "alerted: folder made private" "$(stat -f %Lp $CACHE)" "700"
check "digest: start and link" "$(alert_key 5 https://zoom.us/j/1; print -r -- $REPLY)" \
    "5 $(print -rn -- '5 https://zoom.us/j/1' | shasum -a 256 | cut -d' ' -f1)"

# Saving drops meetings over a day old from memory too, not only the file.
alert_key $(( now - 90000 )) 'https://zoom.us/j/[old]'; old_key=$REPLY
alert_key $now https://zoom.us/j/new; new_key=$REPLY
alert_key $now https://zoom.us/j/retry; retry_key=$REPLY
alerted=("$old_key" 1 "$new_key" 1 "$retry_key" 0)
alert_tries=("$old_key" 2 "$retry_key" 1)
alerted_save
kept_keys=($new_key $retry_key)
check "pruned alerted" "${(j:,:)${(@ok)alerted}}" "${(j:,:)${(@o)kept_keys}}"
check "pruned tries" "${(j:,:)${(@k)alert_tries}}" "$retry_key"
check "pruned file" "$(cat $ALERTED)" "$new_key"
check "pruned digests" "${alert_keys[$(( now - 90000 )) https://zoom.us/j/[old]]:-none}" "none"

# An invite in a quiet calendar and an audible one, with one link: the
# audible copy alerts, once, whichever copy comes first.
quiet='["holidays"]'
for order in '["Holidays","Work","Work"]' '["Work","Holidays","Work"]'; do
    meeting_reading=$($JQ -c --argjson at $now --argjson order "$order" '[$order | to_entries[]
        | {start: ($at + 30), finish: ($at + 1800), title: "Invite", calendar: .value, item: "I\(.key)",
           text: "https://zoom.us/j/42"}]' <<<null \
        | $JQ -c --argjson at $now --argjson endless $ENDLESS -f $HELPER_DIR/meetings.jq)
    reset_alerts
    : >|$NOTES
    meetings_due
    check "quiet copy of an invite: $order" "$(sort $NOTES | paste -sd, -)" "notify Invite"
done
quiet='[]'

# No meeting in the alert window: nothing happens, and jq is not run.
meeting_starts=("$(( now + 3600 )) $(( now + 4200 )) https://zoom.us/j/7")
alerted=()
: >|$NOTES
JQ=/nonexistent meetings_alert
check "quiet outside the window" "$(wc -l <$NOTES | tr -d ' ')" "0"

# A meeting whose end has passed gets no alert, though it started within
# ALERT_AFTER (the reading may be a minute old); one without an end still
# does, for ENDLESS seconds.
meeting_reading=$(/usr/bin/jq -c --argjson at $(( now - 60 )) --argjson endless $ENDLESS -f $HELPER_DIR/meetings.jq <<<"[
    {\"start\":$(( now - 30 )),\"finish\":$(( now - 5 )),\"title\":\"Short\",\"text\":\"https://zoom.us/j/8\"},
    {\"start\":$(( now - 30 )),\"finish\":$(( now - 30 )),\"title\":\"Open\",\"text\":\"https://zoom.us/j/9\"}]")
meeting_starts=("$(( now - 30 )) $(( now - 5 )) https://zoom.us/j/8" "$(( now - 30 )) $(( now + 870 )) https://zoom.us/j/9")
alerted=()
: >|$NOTES
meetings_alert
check "ended: no alert" "$(sort $NOTES | paste -sd, -)" "notify Open"
check "end from meetings.jq" "$($JQ -r '.meetings | map("\(.title) \(.end)") | sort | join(",")' <<<"$meeting_reading")" \
    "Open $(( now - 30 + ENDLESS )),Short $(( now - 5 ))"

# ---- Notifications: terminal-notifier's arguments ----

# terminal-notifier reads a value starting with one of [ ( { < " - as a
# list, a dictionary or a flag: a backslash keeps it text.
check "notifier text: flag" "$(notifier_text -x)" '\-x'
check "notifier text: list" "$(notifier_text '[a')" '\[a'
check "notifier text: dictionary" "$(notifier_text '{')" '\{'
check "notifier text: quote" "$(notifier_text '"q')" '\"q'
check "notifier text: plain" "$(notifier_text 'Standup - Team')" 'Standup - Team'

# The real meetings_notify, with a terminal-notifier stand-in that records
# its arguments one per line.
functions[meetings_notify]=$real_meetings_notify
saved_dirs=($TOOL_DIRS)
TN_ARGS=$WORK/tn-args
mkdir -p $WORK/tn
print -r -- '#!/bin/sh
printf "%s\n" "$@" > '${(qq)TN_ARGS}'.tmp && mv '${(qq)TN_ARGS}'.tmp '${(qq)TN_ARGS} >|$WORK/tn/terminal-notifier
chmod +x $WORK/tn/terminal-notifier
TOOL_DIRS=($WORK/tn)
meetings_notify '-Standup' https://zoom.us/j/5 '09:00–09:30 · Zoom'
for i in {1..100}; do [[ -e $TN_ARGS ]] && break; sleep 0.05; done
check "notify: arguments" "$(cat $TN_ARGS 2>&1)" '-title
\-Standup
-message
09:00–09:30 · Zoom
-open
https://zoom.us/j/5
-sound
default
-group
mullion.meeting.https://zoom.us/j/5'
TOOL_DIRS=($saved_dirs)

# The notification's times follow the user's clock, as macOS writes them;
# without an answer, the 24-hour clock.
saved_notify=$functions[meetings_notify]
meetings_notify() { noted_detail=$3 }
osascript() { print -r -- '9:00 AM–9:30 AM' }
meeting_notice 1796652000 1796653800 https://zoom.us/j/5 Standup
check "notify: the user's clock" "$noted_detail" '9:00 AM–9:30 AM · Zoom'
osascript() { return 1 }
meeting_notice 1796652000 1796653800 https://zoom.us/j/6 Standup
strftime -s from %H:%M 1796652000
strftime -s to %H:%M 1796653800
check "notify: no answer" "$noted_detail" "$from–$to · Zoom"
unfunction osascript
functions[meetings_notify]=$saved_notify

# ---- Call services: the same hosts as links.luau (tests/links.test.luau) ----

check "service meet" "$(call_service https://meet.google.com/abc-defg-hij; print -r -- $REPLY)" "Google Meet"
check "service zoom" "$(call_service https://zoom.us/j/1; print -r -- $REPLY)" "Zoom"
check "service zoom subdomain" "$(call_service 'https://acme.zoom.us/j/1?pwd=x'; print -r -- $REPLY)" "Zoom"
check "service zoom upper" "$(call_service https://ACME.ZOOM.US/j/1; print -r -- $REPLY)" "Zoom"
check "service teams" "$(call_service https://teams.microsoft.com/l/meetup-join/x; print -r -- $REPLY)" "Microsoft Teams"
check "service teams live" "$(call_service https://teams.live.com/meet/1; print -r -- $REPLY)" "Microsoft Teams"
check "service teams cloud" "$(call_service https://teams.cloud.microsoft/meet/1; print -r -- $REPLY)" "Microsoft Teams"
check "service webex" "$(call_service https://acme.webex.com/meet/1; print -r -- $REPLY)" "Webex"
check "service webex lookalike" "$(call_service https://evilwebex.com/meet/1; print -r -- $REPLY)" ""
check "service lookalike prefix" "$(call_service https://evilzoom.us/j/1; print -r -- $REPLY)" ""
check "service lookalike suffix" "$(call_service https://zoom.us.evil.com/j/1; print -r -- $REPLY)" ""

# ---- Device readings ----

# ---- mullion-helper: lookup, handshake and the idevices reading ----

# The helper, stood in for: capabilities prints $WORK/mh-caps-answer (each
# call noted in $WORK/mh-caps); idevices notes its arguments in
# $WORK/mh-args and lists an iPhone and its watch on USB while $WORK/usb
# exists, else on Wi-Fi; with $WORK/nolib it cannot load libimobiledevice,
# with $WORK/untrusted a device on USB doesn't trust this Mac. meetings notes
# its arguments, one a line, in $WORK/mh-meet and prints $WORK/mh-rows, or exits with the
# code in $WORK/mh-fails.
mkdir -p $WORK/mh
# The stand-ins are not signed: the signature check is tested on its own
# below, with the real one.
real_mh_signed=$functions[mh_signed]
mh_signed() { return 0 }
print -r -- '#!/bin/sh
case "$1" in
    capabilities) echo x >>'${(qq)WORK}'/mh-caps; cat '${(qq)WORK}'/mh-caps-answer ;;
    idevices)
        echo "$*" >>'${(qq)WORK}'/mh-args
        [ -e '${(qq)WORK}'/nolib ] && exit 69
        [ -e '${(qq)WORK}'/broken ] && exit 72
        on=network
        [ -e '${(qq)WORK}'/usb ] && on=usb
        [ "$3" = usb ] && [ -e '${(qq)WORK}'/untrusted ] && echo "{\"untrusted\":\"new\"}"
        if [ "$3" = "$on" ]; then
            echo "{\"id\":\"phone\",\"name\":\"My iPhone\",\"kind\":\"iphone\",\"level\":42,\"charging\":true}"
            echo "{\"id\":\"w1\",\"name\":\"My Watch\",\"kind\":\"watch\",\"level\":77,\"charging\":true}"
            echo "not json"
        fi ;;
    meetings)
        printf "%s\n" "$@" >>'${(qq)WORK}'/mh-meet
        [ -e '${(qq)WORK}'/mh-fails ] && exit "$(cat '${(qq)WORK}'/mh-fails)"
        cat '${(qq)WORK}'/mh-rows ;;
    *) exit 64 ;;
esac' >|$WORK/mh/stub1
print -r -- '#!/bin/sh
exec sleep 30' >|$WORK/mh/hang
chmod +x $WORK/mh/stub1 $WORK/mh/hang
cp $WORK/mh/stub1 $WORK/mh/stub2
cp $WORK/mh/stub1 $WORK/mh/stub3
cp $WORK/mh/stub1 $WORK/mh/stub4
cp $WORK/mh/stub1 $WORK/mh/stub5
ln -sf stub1 $WORK/mh/mullion-helper
TOOL_DIRS=($WORK/mh)
print -r -- '{"protocol":1,"version":"0.1.0","features":["watch-hyper","idevices"]}' >|$WORK/mh-caps-answer
: >|$WORK/mh-caps

check "mh: found" "$(mh_find && print -r -- ${(ok)mh_features})" "idevices watch-hyper"
mh_find
check "mh: path" "$MH" "${WORK:A}/mh/stub1"
mh_find
check "mh: asked once per binary" "$(wc -l <$WORK/mh-caps | tr -d ' ')" "2"
# brew upgrade: the link now resolves to another binary, asked again.
ln -sf stub2 $WORK/mh/mullion-helper
mh_find
check "mh: asked again after upgrade" "$(wc -l <$WORK/mh-caps | tr -d ' ')" "3"

# The idevices reading: USB first; a device unplugged from USB shows over
# Wi-Fi at the next reading, not once the Wi-Fi lines are WIFI_POLL
# seconds old. Watches stay out of the USB ids.
: >|$WORK/usb
: >|$WORK/mh-args
rm -f $JOBS/wifi.lines $JOBS/usb.ids
check "unplug: on USB" "$(idevices_read | $JQ -c '[.devices[].id]')" '["phone","w1"]'
check "mh: route" "$(head -1 $WORK/mh-args)" "idevices --route usb"
check "unplug: Wi-Fi skipped it" "$(cat $JOBS/wifi.lines)" ""
check "unplug: USB ids" "$(cat $JOBS/usb.ids)" "phone"
rm -f $WORK/usb
check "unplug: on Wi-Fi at once" "$(idevices_read | $JQ -c '[.devices[].id]')" '["phone","w1"]'
: >|$WORK/mh-args
check "unplug: Wi-Fi kept again" "$(idevices_read | $JQ -c '[.devices[].id]')" '["phone","w1"]'
check "unplug: Wi-Fi not asked again" "$(grep -c network $WORK/mh-args)" "0"
check "mh: reading" "$(idevices_read | $JQ -c '.devices[0]')" \
    '{"id":"phone","name":"My iPhone","kind":"iphone","level":42,"charging":true}'
# What is missing, for the Extras panel: the helper, its reading, or
# libimobiledevice.
: >|$WORK/nolib
check "mh: no libimobiledevice" "$(idevices_read)" '{"error":"no-library","devices":[]}'
rm -f $WORK/nolib
# mullion-helper-idevices missing beside it: reinstall, not libimobiledevice.
: >|$WORK/broken
check "mh: incomplete install" "$(idevices_read)" '{"error":"broken","devices":[]}'
rm -f $WORK/broken
check "mh: no idevices feature" "$(mh_features=(); idevices_read)" '{"error":"outdated","devices":[]}'
check "mh: not installed" "$(MH=; mh_features=(); idevices_read)" '{"error":"not-installed","devices":[]}'
# A device on USB that doesn't trust this Mac is said, not listed, and no
# longer said once it does.
: >|$WORK/usb
: >|$WORK/untrusted
check "mh: untrusted" "$(idevices_read | $JQ -c '[.untrusted, [.devices[].id]]')" '[true,["phone","w1"]]'
rm -f $WORK/untrusted
check "mh: trusted" "$(idevices_read | $JQ -c '[.untrusted, [.devices[].id]]')" '[null,["phone","w1"]]'
rm -f $WORK/usb
# One line that is not JSON (but starts like a device) drops only itself.
saved_on=$functions[devices_on]
devices_on() {
    [[ $1 == usb ]] || return 0
    print -r -- '{"id":"phone","name":"My iPhone","kind":"iphone","level":42,"charging":true}'
    print -r -- '{"id":"broken","name":"cut off'
}
rm -f $JOBS/wifi.lines $JOBS/usb.ids
check "mh: bad line skipped" "$(idevices_read | $JQ -c '[.devices[].id]')" '["phone"]'
functions[devices_on]=$saved_on

# A binary for another protocol: said once, and nothing of it used.
print -r -- '{"protocol":2,"version":"9.0.0","features":["idevices"]}' >|$WORK/mh-caps-answer
ln -sf stub3 $WORK/mh/mullion-helper
check "mh: protocol 2" "$(mh_find)" \
    '["state","error","mullion-helper 9.0.0 speaks protocol 2; this Mullion needs 1: upgrade both"]'
mh_find >/dev/null
check "mh: protocol 2 unused" "${#mh_features}" "0"
check "mh: protocol 2 said once" "$(mh_find)" ""
# A version with quotes, backslashes or control characters still makes
# valid JSON: they are left out.
print -r -- '{"protocol":2,"version":"9\"x\\y\n","features":[]}' >|$WORK/mh-caps-answer
ln -sf stub5 $WORK/mh/mullion-helper
reported=$(mh_find)
check "mh: odd version is JSON" "$($JQ -r '.[2]' <<<$reported 2>/dev/null)" \
    "mullion-helper 9xy speaks protocol 2; this Mullion needs 1: upgrade both"
check "report: escapes left out" "$(report $'a"b\\c\td')" '["state","error","abcd"]'
# Garbage, or no answer in time: not used, and asked again next time.
print -r -- 'garbage' >|$WORK/mh-caps-answer
ln -sf stub4 $WORK/mh/mullion-helper
mh_find
check "mh: garbage" "$? ${#mh_features} ${mh_key:-none}" "1 0 none"
ln -sf hang $WORK/mh/mullion-helper
started=$SECONDS
mh_find
check "mh: no answer" "$? ${#mh_features} ${mh_key:-none}" "1 0 none"
# The handshake runs in the provider's own loop: a binary that does not
# answer must not hold it for the usual TOOL_TIMEOUT.
check "mh: no answer, stopped soon" "$(( SECONDS - started < 4 ))" "1"
# Missing, then installed: found without a restart.
TOOL_DIRS=($WORK/none)
mh_find >|$WORK/mh-out
check "mh: missing" "$? ${MH:-none} ${#mh_features}" "1 none 0"
# The protocol error reported above goes with the binary.
check "mh: missing clears the error" "$(cat $WORK/mh-out)" '["state","error",null]'
TOOL_DIRS=($WORK/mh)
print -r -- '{"protocol":1,"version":"0.1.0","features":["watch-hyper","idevices"]}' >|$WORK/mh-caps-answer
ln -sf stub1 $WORK/mh/mullion-helper
mh_find
check "mh: installed later" "$? ${(ok)mh_features}" "0 idevices watch-hyper"
# A protocol error is taken back once a binary that speaks the protocol is
# found (OmniShell keeps a state until another comes), and only once.
print -r -- '{"protocol":2,"version":"9.0.0","features":["idevices"]}' >|$WORK/mh-caps-answer
ln -sf stub3 $WORK/mh/mullion-helper
mh_find >/dev/null
print -r -- '{"protocol":1,"version":"0.1.0","features":["watch-hyper","idevices"]}' >|$WORK/mh-caps-answer
ln -sf stub1 $WORK/mh/mullion-helper
mh_find >|$WORK/mh-out
check "mh: error cleared" "$? $(cat $WORK/mh-out)" '0 ["state","error",null]'
ln -sf stub2 $WORK/mh/mullion-helper
mh_find >|$WORK/mh-out
check "mh: cleared once" "$(cat $WORK/mh-out)" ""

# Only a binary signed by Mullion's Developer ID runs with OmniWM's
# permissions: a stand-in (a local build, say) is refused, said once, and
# never asked for its capabilities.
functions[mh_signed]=$real_mh_signed
ln -sf stub4 $WORK/mh/mullion-helper
: >|$WORK/mh-caps
mh_find >|$WORK/mh-out
check "mh unsigned: refused" "$? ${#mh_features}" "1 0"
check "mh unsigned: said" "$($JQ -r '.[2]' $WORK/mh-out)" \
    "mullion-helper at ${WORK:A}/mh/stub4 is not signed by Mullion: run brew reinstall olujicz/tap/mullion-helper"
check "mh unsigned: not run" "$(wc -l <$WORK/mh-caps | tr -d ' ')" "0"
check "mh unsigned: said once" "$(mh_find)" ""
check "mh unsigned: reading" "$(idevices_read)" '{"error":"unsigned","devices":[]}'
# A codesign stopped by MH_TIMEOUT is no refusal: checked again next time.
mh_signed() { return 143 }
ln -sf stub2 $WORK/mh/mullion-helper
mh_find >|$WORK/mh-out
check "mh codesign timeout: not used" "$? ${#mh_features} ${mh_key:-none} ${mh_unsigned:-no}" "1 0 none no"
check "mh codesign timeout: not said" "$(cat $WORK/mh-out)" ""
mh_signed() { return 0 }
print -r -- '{"protocol":1,"version":"0.1.0","features":["watch-hyper","idevices"]}' >|$WORK/mh-caps-answer
mh_find >|$WORK/mh-out
check "mh codesign timeout: checked again" "$? ${(ok)mh_features}" "0 idevices watch-hyper"
# A signed binary replaced in place (same path, as a copy over Homebrew's
# file does) is checked again at the next lookup, not trusted by its path.
mh_signed() { [[ ! -e $WORK/unsigned ]] }
ln -sf stub5 $WORK/mh/mullion-helper
print -r -- '{"protocol":1,"version":"0.1.0","features":["watch-hyper","idevices"]}' >|$WORK/mh-caps-answer
mh_find >/dev/null
check "mh in place: first accepted" "${#mh_features}" "2"
: >|$WORK/unsigned
print -r -- '# replaced' >>$WORK/mh/stub5
mh_find >|$WORK/mh-out
check "mh in place: replaced, refused" "$? ${#mh_features}" "1 0"
check "mh in place: said" "$($JQ -r '.[2]' $WORK/mh-out)" \
    "mullion-helper at ${WORK:A}/mh/stub5 is not signed by Mullion: run brew reinstall olujicz/tap/mullion-helper"
rm -f $WORK/unsigned
# Same size and time put back with touch: the change time still differs.
print -r -- '# fresh' >>$WORK/mh/stub5
mh_find >/dev/null
check "mh in place: accepted again" "${#mh_features}" "2"
: >|$WORK/unsigned
cp -p $WORK/mh/stub5 $WORK/stub5-was
sleep 1
sed 's/# replaced/# swapped!/' $WORK/stub5-was >$WORK/mh/stub5
touch -r $WORK/stub5-was $WORK/mh/stub5
mh_find >/dev/null
check "mh in place: same size and time, refused" "${#mh_features}" "0"
rm -f $WORK/unsigned
functions[mh_signed]=$real_mh_signed
# Signed by Apple, but not by Mullion's team: refused too.
check "mh signed by another: refused" "$(mh_signed /usr/bin/true && print used || print refused)" "refused"
# The released binary, where Homebrew installed it.
released=/opt/homebrew/opt/mullion-helper/bin/mullion-helper
if [[ -x $released ]]; then
    check "mh released: accepted" "$(mh_signed ${released:A}; print $?)" "0"
fi
mh_signed() { return 0 }
ln -sf stub1 $WORK/mh/mullion-helper
mh_find >/dev/null
# A changed file's error still holds, so it is reported again instead.
print -r -- '{"protocol":2,"version":"9.0.0","features":["idevices"]}' >|$WORK/mh-caps-answer
ln -sf stub3 $WORK/mh/mullion-helper
mh_find >/dev/null
source_state[meetings.jq]=bad
print -r -- '{"protocol":1,"version":"0.1.0","features":["watch-hyper","idevices"]}' >|$WORK/mh-caps-answer
ln -sf stub1 $WORK/mh/mullion-helper
mh_find >|$WORK/mh-out
check "mh: changed file still reported" "$(cat $WORK/mh-out)" \
    '["state","error","meetings.jq is not the file this helper was approved with: reinstall Mullion"]'
source_state[meetings.jq]=ok

# Meetings with mullion-helper meetings (EventKit, OmniWM's Calendars access)
# where macOS refuses Calendar's database.
meetings_sent() { grep 'shell set mullion.meetings' $CALLS | tail -1 | sed 's/.*mullion.meetings //' | $JQ -c '{error, titles: [.meetings[].title] | sort}' }
meetings_pass() { # a pass that has nothing kept from the one before
    : >|$CALLS
    rm -f $WORK/mh-meet
    meetings_key= sent_at=()
    meetings_refresh >/dev/null
}
saved_ctl=$CTL
CTL=$WORK/omniwmctl
start=$(( EPOCHSECONDS + 600 ))
print -r -- "[{\"start\":$start,\"finish\":$(( start + 1800 )),\"title\":\"Via EventKit\",\"calendar\":\"Work\",\"item\":\"E1\",\"text\":\"https://zoom.us/j/7\"}]" >|$WORK/mh-rows
CALENDAR_DB=$WORK/none.sqlitedb
meetings_pass
check "mh meetings: not offered, not asked" "$(meetings_sent) $([[ -e $WORK/mh-meet ]] && print asked)" '{"error":"no-access","titles":[]} '
print -r -- '{"protocol":1,"version":"0.2.0","features":["watch-hyper","idevices","meetings"]}' >|$WORK/mh-caps-answer
ln -sf stub2 $WORK/mh/mullion-helper
mh_find >/dev/null
print -r -- "return { hiddenCalendars = { \"it's\", \"CAL W\" } }" >|$SHELL_LUAU
calendar_checked=
meetings_pass
check "mh meetings: read without the database" "$(meetings_sent)" '{"error":null,"titles":["Via EventKit"]}'
check "mh meetings: may alert" "${#meeting_starts}" "1"
asked=("${(@f)$(<$WORK/mh-meet)}")
check "mh meetings: 48 hours" "$(( asked[5] - asked[3] ))" "172800"
check "mh meetings: hidden calendars" "${(j:|:)asked[6,-1]}" "--hide|it's|--hide|CAL W"
check "mh meetings: rows removed" "$(print -l $JOBS/calendar.*(N))" ""
meetings_refresh >/dev/null
check "mh meetings: asked at each pass" "$(grep -cx meetings $WORK/mh-meet)" "2"
# Late, not refused: the last reading still alerts.
print 1 >|$WORK/mh-fails
meetings_pass
check "mh meetings: failed" "$(meetings_sent) ${#meeting_starts}" '{"error":"query-failed","titles":[]} 1'
# But not for good, nor once a calendar was hidden: its meetings may be in there.
saved_starts=("${meeting_starts[@]}") saved_reading=$meeting_reading saved_read_at=$meetings_read_at
meetings_read_at=$(( SECONDS - MEETINGS_KEEP ))
meetings_pass
check "mh meetings: failing too long" "${#meeting_starts} $($JQ '.meetings | length' <<<$meeting_reading)" "0 0"
meeting_starts=("${saved_starts[@]}") meeting_reading=$saved_reading meetings_read_at=$saved_read_at
cp $SHELL_LUAU $WORK/shell-before
print -r -- "return { hiddenCalendars = { \"it's\", \"CAL W\", \"NEW\" } }" >|$SHELL_LUAU
meetings_pass
check "mh meetings: failing, a calendar hidden since" "${#meeting_starts} $($JQ '.meetings | length' <<<$meeting_reading)" "0 0"
meeting_starts=("${saved_starts[@]}") meeting_reading=$saved_reading
cp $WORK/shell-before $SHELL_LUAU
# Gone for a moment (brew upgrade), then for good.
saved_mh=$MH
MH=
meetings_pass
check "mh meetings: upgrading" "$(meetings_sent) ${#meeting_starts}" '{"error":"query-failed","titles":[]} 1'
saved_starts=("${meeting_starts[@]}")
mh_meetings_at=$(( SECONDS - MH_MEETINGS_GRACE ))
meetings_pass
check "mh meetings: removed" "$(meetings_sent) ${#meeting_starts}" '{"error":"no-access","titles":[]} 0'
MH=$saved_mh meeting_starts=("${saved_starts[@]}")
print 77 >|$WORK/mh-fails
meetings_pass
check "mh meetings: no Calendars access" "$(meetings_sent) ${#meeting_starts}" '{"error":"no-calendar","titles":[]} 0'
check "mh meetings: failed, no rows left" "$(print -l $JOBS/calendar.*(N))" ""
rm $WORK/mh-fails $SHELL_LUAU
# A database that opens is used, and mullion-helper is not asked, not even
# when a query fails; one that macOS refuses to open is not.
CALENDAR_DB=$DB calendar_checked=
meetings_pass
check "mh meetings: the database first" "$(meetings_sent) $([[ -e $WORK/mh-meet ]] && print asked)" \
    '{"error":null,"titles":["Accepted","Standup","Standup"]} '
CALENDAR_DB=$WORK/bad.sqlitedb calendar_checked=
print 'not a database' >|$CALENDAR_DB
meetings_pass
check "mh meetings: a failed query" "$(meetings_sent) $([[ -e $WORK/mh-meet ]] && print asked)" '{"error":"query-failed","titles":[]} '
# Nor when a database macOS allows cannot be opened for a moment: here its
# write-ahead log is on, but the side files are gone.
CALENDAR_DB=$DB calendar_checked=
meetings_pass
CALENDAR_DB=$WORK/wal.sqlitedb calendar_checked=
sqlite3 $CALENDAR_DB 'pragma journal_mode=wal; create table t(x);' >/dev/null
rm -f $CALENDAR_DB-wal $CALENDAR_DB-shm
meetings_pass
check "mh meetings: a database that fails to open" \
    "$(meetings_sent) $([[ -e $WORK/mh-meet ]] && print asked) $(( ${#meeting_starts} > 0 ))" '{"error":"query-failed","titles":[]}  1'
saved_error=$functions[meetings_error]
meetings_error() { print -r -- no-access }
meetings_pass
check "mh meetings: database refused" "$(meetings_sent)" '{"error":null,"titles":["Via EventKit"]}'
functions[meetings_error]=$saved_error
CALENDAR_DB=$DB calendar_checked= meetings_key= sent_at=()
CTL=$saved_ctl
print -r -- '{"protocol":1,"version":"0.1.0","features":["watch-hyper","idevices"]}' >|$WORK/mh-caps-answer
ln -sf stub1 $WORK/mh/mullion-helper
mh_find >/dev/null

# The Hyper watcher's pid counts only while its job runs: once it has
# exited, or for a pid that is not this shell's job (one the system handed
# out again), it is cleared and never signalled.
sleep 0.2 &
hyper_pid=$!
hyper_running
check "hyper: running" "$? ${hyper_pid:-cleared}" "0 $hyper_pid"
zselect -t 60
: # zsh reaps the job at the next command
hyper_running
check "hyper: exited, cleared" "$? ${hyper_pid:-cleared}" "1 cleared"
hyper_pid=$$
hyper_running
check "hyper: not a job of ours" "${hyper_pid:-cleared}" "cleared"

# OpenLogi's answer, as its api devices command prints it.
lg=$WORK/lg/openlogi
mkdir -p $WORK/lg
print -r -- '#!/bin/sh
echo "{\"ok\":true,\"data\":{\"devices\":[
  {\"name\":\"MX Master\",\"kind\":\"mouse\",\"online\":true,\"battery\":{\"percentage\":55,\"status\":\"charging\"}},
  {\"name\":\"MX Keys\",\"online\":true,\"battery\":{\"level\":\"low\"}},
  {\"name\":\"Old\",\"online\":false,\"battery\":{\"percentage\":10}},
  {\"name\":\"Odd\",\"online\":true,\"battery\":{\"level\":\"strange\"}}]}}"' >|$lg
chmod +x $lg
check "logitech" "$(TOOL_DIRS=($WORK/lg); logitech_read)" \
    '{"error":null,"devices":[{"name":"MX Master","kind":"mouse","level":55,"charging":true},{"name":"MX Keys","kind":"other","level":15,"charging":false}]}'
print -r -- '#!/bin/sh
echo "{\"ok\":false}"' >|$lg
check "logitech not running" "$(TOOL_DIRS=($WORK/lg); logitech_read)" '{"error":"not-running","devices":[]}'

# ---- Menu bar reading ----

flag_of() { cc_flag "$@"; print -r -- $REPLY }
check "cc flag on" "$(flag_of $'    "NSStatusItem VisibleCC WiFi" = 1;' WiFi false)" "true"
check "cc flag true" "$(flag_of $'    "NSStatusItem VisibleCC WiFi" = true;' WiFi false)" "true"
check "cc flag off" "$(flag_of $'    "NSStatusItem VisibleCC WiFi" = 0;' WiFi true)" "false"
check "cc flag false" "$(flag_of $'    "NSStatusItem VisibleCC WiFi" = false;' WiFi true)" "false"
check "cc flag missing" "$(flag_of '' Bluetooth false)" "false"
check "cc flag missing, on by default" "$(flag_of '' WiFi true)" "true"
check "cc flag other item" "$(flag_of $'    "NSStatusItem VisibleCC Bluetooth" = 1;' WiFi true)" "true"
check "cc flag among others" "$(flag_of $'{\n    "NSStatusItem VisibleCC Bluetooth" = 0;\n    "NSStatusItem VisibleCC WiFi" = 1;\n}' Bluetooth true)" "false"

# file_key: modification time and size, empty for a missing file.
print -rn -- 12345 >|$WORK/keyed
zstat -A key_stat +mtime -- $WORK/keyed
check "file key" "$(file_key $WORK/keyed; print -r -- $REPLY)" "$key_stat[1] 5"
# Pinned to the same time, so a second passing between the writes cannot
# change the key too.
print -rn -- 123456 >|$WORK/keyed
touch -mt "$(strftime '%Y%m%d%H%M.%S' $key_stat[1])" $WORK/keyed
check "file key: size changes it" "$(file_key $WORK/keyed; print -r -- $REPLY)" "$key_stat[1] 6"
check "file key: missing" "$(file_key $WORK/nothing; print -r -- ${REPLY:-empty})" "empty"

# ---- Background jobs ----

slow_read() { print -r -- '{"error":null,"devices":[]}' }
: >|$CALLS
start_job idevices slow_read
wait
collect_jobs >/dev/null
check "job published" "$(grep -c 'shell set mullion.idevices' $CALLS)" "1"
collect_jobs >/dev/null
check "job published once" "$(grep -c 'shell set mullion.idevices' $CALLS)" "1"
check "job stamped" "$(grep 'shell set mullion.idevices' $CALLS | grep -c '"at":')" "1"
# The same reading again is not sent until DEVICE_KEEP seconds have passed;
# a changed one is sent at once.
start_job idevices slow_read
wait
collect_jobs >/dev/null
check "job unchanged, not sent" "$(grep -c 'shell set mullion.idevices' $CALLS)" "1"
sent_at[mullion.idevices]=$(( SECONDS - DEVICE_KEEP ))
start_job idevices slow_read
wait
collect_jobs >/dev/null
check "job unchanged, sent to stay fresh" "$(grep -c 'shell set mullion.idevices' $CALLS)" "2"
changed_read() { print -r -- '{"error":"not-installed","devices":[]}' }
start_job idevices changed_read
wait
collect_jobs >/dev/null
check "job changed, sent" "$(grep -c 'shell set mullion.idevices' $CALLS)" "3"

# A stopping provider ends the tool a background reading is waiting on.
hung_read() { timed $WORK/hung sleep 7 }
start_job idevices hung_read
zselect -t 30
# The tool is running, so the check below tests stop, not a tool that
# never started.
check "stop: tool started" "$(ps -axo pgid=,command= | awk -v g=$(ps -o pgid= -p $$ | tr -d ' ') '$1 == g && $2 == "sleep" && $3 == "7"' | wc -l | tr -d ' ')" "1"
( stop ) # in a subshell: stop exits
zselect -t 20
check "stop ends tools" "$(ps -axo pgid=,command= | awk -v g=$(ps -o pgid= -p $$ | tr -d ' ') '$1 == g && $2 == "sleep" && $3 == "7"' | wc -l | tr -d ' ')" "0"
: >|$CALLS
( stop )
check "stop clears devices" "$(grep -c 'shell set mullion.\(idevices\|logitech\) {"devices":\[\]}' $CALLS)" "2"

# ---- Timeouts ----

TOOL_TIMEOUT=1
typeset -F started=$SECONDS
timed $WORK/out sleep 5
# Stopped by SIGTERM (143): the tool did run, and the time limit ended it.
check "timeout: tool ran and was stopped" "$?" "143"
check "timeout stops the tool" "$(( SECONDS - started < 4 ))" "1"
# A tool that ignores SIGTERM is killed a second later.
print -r -- '#!/bin/zsh
trap "" TERM
exec sleep 6' >|$WORK/stubborn
chmod +x $WORK/stubborn
started=$SECONDS
timed $WORK/out $WORK/stubborn
check "stubborn tool killed" "$(( SECONDS - started < 5 ))" "1"

# A background reading's tool note is gone once the tool ends, so stop()
# never signals a pid the system has handed out again.
JOB_NAME=done timed $WORK/out true
check "tool note removed" "$(print -r -- $JOBS/done.child(N))" ""

# ---- AirPods: each pods-control run has its own output ----

# A background reading stopped by an action ignores SIGTERM and writes late,
# during its second of grace, while the action's own run is under way: the
# action still reads only its own answer.
print -r -- '#!/bin/sh
trap "" TERM
case "$*" in
    *"listening-mode list"*)
        sleep 0.3
        echo "{\"result\":\"error\",\"error\":\"late output of the stopped reading\"}" ;;
    *"listening-mode set"*)
        sleep 0.6
        echo "{\"result\":\"ok\"}" ;;
esac' >|$WORK/pods-late
chmod +x $WORK/pods-late
mkdir -p $WORK/late
ln -s $WORK/pods-late $WORK/late/pods-control
saved_dirs=($TOOL_DIRS)
TOOL_DIRS=($WORK/late)
airpods_start
zselect -t 10
check "airpods: late write, reading running" "$(job_running airpods && print yes)" "yes"
check "airpods: late write, action's answer" "$(airpods_action s1 airpods-set off '' | $JQ -c '.[2]')" "true"
stop_job airpods
TOOL_DIRS=($saved_dirs)

finish helper
