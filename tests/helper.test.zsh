#!/bin/zsh
# Tests for the helper provider (styles/mullion/widgets/helper): call links
# (meetings.jq), the statusBar.showIcon parser (status-icon.awk), the
# Calendar query against a small database laid out like macOS Calendar's,
# when meeting alerts go out, call services, the device readings, background
# jobs and timeouts. Run: zsh tests/helper.test.zsh
# Needs /usr/bin/jq and /usr/bin/sqlite3 (macOS 15 and later).

setopt no_unset pipe_fail
ROOT=${0:A:h:h}
HELPER_DIR=$ROOT/styles/mullion/widgets/helper
WORK=$(mktemp -d -t mullion-test) || exit 1
trap 'rm -rf $WORK' EXIT
failures=0

check() { # name got want
    if [[ $2 != $3 ]]; then
        (( failures++ ))
        print -r -- "FAIL $1: got [$2], want [$3]"
    fi
}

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
check "html escapes" "$(link_of '<a href="https://zoom.us/j/1?a=1&amp;b=2">join</a>')" "https://zoom.us/j/1?a=1&b=2"
check "trailing punctuation" "$(link_of 'Join (https://zoom.us/j/1).')" "https://zoom.us/j/1"
check "no link" "$(link_of 'Lunch at the usual place')" "none"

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

# ---- status-icon.awk: statusBar.showIcon ----

icon_of() {
    print -r -- "$1" >|$WORK/settings.luau
    awk -f $HELPER_DIR/status-icon.awk $WORK/settings.luau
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

# ---- The provider itself, sourced ----

export HOME=$WORK/home
mkdir -p $HOME
OMNIWM_PROVIDER_OPTIONS='{}'
source $HELPER_DIR/provider.zsh
[[ $HERE == $HELPER_DIR ]] || { print "FAIL sourcing: HERE is $HERE"; exit 1 }

# ---- The files the provider loads: checked by their SHA-256 ----

# The hashes in provider.zsh are the files' own: after editing one of
# them, update SOURCE_SHA256.
for name in ${(k)SOURCE_SHA256}; do
    check "hash of $name" "$(/usr/bin/shasum -a 256 $HELPER_DIR/$name | cut -d' ' -f1)" "$SOURCE_SHA256[$name]"
done
check "verified" "$(verify_sources)" ""
verify_sources
check "copies used" "$(source_ok meetings.jq && source_path meetings.jq)" "$JOBS/src/meetings.jq"
# A changed file is reported and not used.
mkdir -p $WORK/changed
cp $HELPER_DIR/*.(awk|jq) $WORK/changed/
print '# changed' >>$WORK/changed/meetings.jq
check "changed file reported" "$(HERE=$WORK/changed verify_sources)" \
    '["state","error","meetings.jq is not the file this helper was approved with: reinstall Mullion"]'
HERE=$WORK/changed verify_sources >/dev/null
check "changed file not used" "$(source_ok meetings.jq || print no)" "no"
check "unchanged file used" "$(source_ok status-icon.awk && print yes)" "yes"
verify_sources

# omniwmctl stand-in: records what it is asked.
CALLS=$WORK/calls
print -r -- '#!/bin/sh
printf "%s\n" "$*" >> '$CALLS > $WORK/omniwmctl
chmod +x $WORK/omniwmctl
CTL=$WORK/omniwmctl

# Calendar database, as macOS lays it out (the tables and columns used).
calendar_db() { # $1: file, $2: "full" or "old" (no status, all_day or attendees)
    local extra=''
    [[ $2 == full ]] && extra=', all_day integer, status integer, self_attendee_id integer, calendar_id integer'
    /usr/bin/sqlite3 $1 "
        create table CalendarItem (ROWID integer primary key, summary text, start_date real, end_date real,
            conference_url text, conference_url_detected text, url text, description text, location_id integer$extra);
        create table OccurrenceCache (event_id integer, occurrence_date real, occurrence_start_date real);
        create table Location (ROWID integer primary key, title text);
        create table Participant (ROWID integer primary key, status integer);
        create table Calendar (ROWID integer primary key, title text);"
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
    insert into Calendar values (1, 'Work'), (2, 'Holidays');"
add_event $DB 1 'Standup' 'https://zoom.us/j/1' ', status, calendar_id' ', 1, 1'
add_event $DB 2 'Cancelled' 'https://zoom.us/j/2' ', status' ', 3'
add_event $DB 3 'Declined' 'https://zoom.us/j/3' ', self_attendee_id' ', 1'
add_event $DB 4 'Accepted' 'https://zoom.us/j/4' ', self_attendee_id' ', 2'
add_event $DB 5 'Holiday' 'https://zoom.us/j/5' ', all_day' ', 1'
add_event $DB 6 'Phish' 'https://evilzoom.us/j/6' '' ''
add_event $DB 7 'Standup' 'https://zoom.us/j/7' ', calendar_id' ', 2'

CALENDAR_DB=$DB
calendar_checked=
: >|$CALLS
meetings_refresh >/dev/null
check "meetings kept" "$($JQ -r '[.meetings[] | "\(.title)@\(.calendar)"] | sort | join(",")' <<<"$meeting_reading")" \
    "Accepted@,Standup@Holidays,Standup@Work"
check "meetings published" "$(grep -c 'shell set mullion.meetings' $CALLS)" "1"

# An older database without those columns still reads.
OLD=$WORK/old.sqlitedb
calendar_db $OLD old
add_event $OLD 1 'Standup' 'https://zoom.us/j/1' '' ''
CALENDAR_DB=$OLD
calendar_checked=
meetings_refresh >/dev/null
check "old database" "$($JQ -r '[.meetings[].title] | join(",")' <<<"$meeting_reading")" "Standup"

# Alerts: once per meeting; Signpost's card for the first, a notification
# for others at the same time, and a notification when Signpost is missing.
CALENDAR_DB=$DB
calendar_checked=
meetings_refresh >/dev/null
NOTES=$WORK/notes
meetings_notify() { print -r -- "notify $1" >>$NOTES }
signpost_alerts() { return 0 }
reset_alerts() { alerted=(); alert_tries=(); rm -f $ALERTED }
reset_alerts
: >|$CALLS
: >|$NOTES
meetings_alert
meetings_alert
check "card once" "$(grep -c 'shell trigger signpost alert' $CALLS)" "1"
check "notification once" "$(wc -l <$NOTES | tr -d ' ')" "2"

signpost_alerts() { return 1 }
reset_alerts
: >|$NOTES
meetings_alert
check "notify without Signpost" "$(sort $NOTES | paste -sd, -)" "notify Accepted,notify Standup,notify Standup"

# Signpost loaded but not answering "not_found" (an old OmniWM): notify.
CTL=$WORK/omniwmctl-missing
print -r -- '#!/bin/sh
echo "error: not_found" >&2
exit 1' >|$CTL
chmod +x $CTL
signpost_alerts() { return 0 }
reset_alerts
: >|$NOTES
meetings_alert
check "signpost missing: notify" "$(sort $NOTES | paste -sd, -)" "notify Accepted,notify Standup,notify Standup"

# Any other failure: the card's meeting gets no notification, and its card
# is tried again on the next pass.
print -r -- '#!/bin/sh
echo "error: timeout" >&2
exit 1' >|$CTL
reset_alerts
: >|$NOTES
meetings_alert
check "signpost busy: no notification" "$(sort $NOTES | paste -sd, -)" "notify Standup,notify Standup"
check "signpost busy: tried again" "${alerted[$(( soon + APPLE_EPOCH )) https://zoom.us/j/4]:-none}" "0"
# After SIGNPOST_TRIES passes it stops trying and notifies once.
meetings_alert
meetings_alert
meetings_alert
check "signpost busy: tries capped" "${alert_tries[$(( soon + APPLE_EPOCH )) https://zoom.us/j/4]:-none}" "$SIGNPOST_TRIES"
check "signpost busy: notified at last" "$(sort $NOTES | paste -sd, -)" "notify Accepted,notify Standup,notify Standup"
check "signpost busy: done" "${alerted[$(( soon + APPLE_EPOCH )) https://zoom.us/j/4]:-none}" "1"
CTL=$WORK/omniwmctl
signpost_alerts() { return 1 }

# Quiet calendars: no alert, but the meeting stays for its Join button.
quiet='["holidays"]'
reset_alerts
: >|$NOTES
meetings_alert
check "quiet calendar" "$(sort $NOTES | paste -sd, -)" "notify Accepted,notify Standup"
quiet='[]'

# Alerts survive a restart: a fresh provider reads them back.
check "alerted saved" "$(wc -l <$ALERTED | tr -d ' ')" "2"
alerted=()
: >|$NOTES
meetings_alert
check "no alert after restart" "$(grep -c 'notify Accepted' $NOTES)" "0"
check "quiet meeting still due" "$(sort $NOTES | paste -sd, -)" "notify Standup"
print -r -- "1 https://zoom.us/j/old" >>$ALERTED
alerted=()
alerted_load
check "old alerts dropped" "${alerted[1 https://zoom.us/j/old]:-none}" "none"

# Saving drops meetings over a day old from memory too, not only the file.
alerted=("$(( now - 90000 )) https://zoom.us/j/[old]" 1 "$now https://zoom.us/j/new" 1 "$now https://zoom.us/j/retry" 0)
alert_tries=("$(( now - 90000 )) https://zoom.us/j/[old]" 2 "$now https://zoom.us/j/retry" 1)
alerted_save
check "pruned alerted" "${(j:,:)${(@ok)alerted}}" "$now https://zoom.us/j/new,$now https://zoom.us/j/retry"
check "pruned tries" "${(j:,:)${(@k)alert_tries}}" "$now https://zoom.us/j/retry"
check "pruned file" "$(cat $ALERTED)" "$now https://zoom.us/j/new"

# No meeting in the alert window: nothing happens, and jq is not run.
meeting_starts=($(( now + 3600 )))
alerted=()
: >|$NOTES
JQ=/nonexistent meetings_alert
check "quiet outside the window" "$(wc -l <$NOTES | tr -d ' ')" "0"

# ---- Call services: the same hosts as links.luau (tests/links.test.luau) ----

check "service meet" "$(call_service https://meet.google.com/abc-defg-hij)" "Google Meet"
check "service zoom" "$(call_service https://zoom.us/j/1)" "Zoom"
check "service zoom subdomain" "$(call_service 'https://acme.zoom.us/j/1?pwd=x')" "Zoom"
check "service zoom upper" "$(call_service https://ACME.ZOOM.US/j/1)" "Zoom"
check "service teams" "$(call_service https://teams.microsoft.com/l/meetup-join/x)" "Microsoft Teams"
check "service teams live" "$(call_service https://teams.live.com/meet/1)" "Microsoft Teams"
check "service lookalike prefix" "$(call_service https://evilzoom.us/j/1)" ""
check "service lookalike suffix" "$(call_service https://zoom.us.evil.com/j/1)" ""

# ---- Device readings ----

# ---- mullion-helper: lookup, handshake and the idevices reading ----

# The helper, stood in for: capabilities prints $WORK/mh-caps-answer (each
# call noted in $WORK/mh-caps); idevices notes its arguments in
# $WORK/mh-args and lists an iPhone and its watch on USB while $WORK/usb
# exists, else on Wi-Fi; with $WORK/nolib it cannot load libimobiledevice.
TOOL_USE_PATH=
mkdir -p $WORK/mh
print -r -- '#!/bin/sh
case "$1" in
    capabilities) echo x >>'$WORK'/mh-caps; cat '$WORK'/mh-caps-answer ;;
    idevices)
        echo "$*" >>'$WORK'/mh-args
        [ -e '$WORK'/nolib ] && exit 69
        on=network
        [ -e '$WORK'/usb ] && on=usb
        if [ "$3" = "$on" ]; then
            echo "{\"id\":\"phone\",\"name\":\"My iPhone\",\"kind\":\"iphone\",\"level\":42,\"charging\":true}"
            echo "{\"id\":\"w1\",\"name\":\"My Watch\",\"kind\":\"watch\",\"level\":77,\"charging\":true}"
            echo "not json"
        fi ;;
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
check "mh: path" "$MH" "$WORK/mh/mullion-helper"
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
# Without libimobiledevice, or without the helper: not installed.
: >|$WORK/nolib
check "mh: no libimobiledevice" "$(idevices_read)" '{"error":"not-installed","devices":[]}'
rm -f $WORK/nolib
check "mh: no idevices feature" "$(mh_features=(); idevices_read)" '{"error":"not-installed","devices":[]}'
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
mh_find
check "mh: missing" "$? ${MH:-none} ${#mh_features}" "1 none 0"
TOOL_DIRS=($WORK/mh)
print -r -- '{"protocol":1,"version":"0.1.0","features":["watch-hyper","idevices"]}' >|$WORK/mh-caps-answer
ln -sf stub1 $WORK/mh/mullion-helper
mh_find
check "mh: installed later" "$? ${(ok)mh_features}" "0 idevices watch-hyper"

# OpenLogi's answer, as its api devices command prints it.
OPENLOGI=$WORK/openlogi
print -r -- '#!/bin/sh
echo "{\"ok\":true,\"data\":{\"devices\":[
  {\"name\":\"MX Master\",\"kind\":\"mouse\",\"online\":true,\"battery\":{\"percentage\":55,\"status\":\"charging\"}},
  {\"name\":\"MX Keys\",\"online\":true,\"battery\":{\"level\":\"low\"}},
  {\"name\":\"Old\",\"online\":false,\"battery\":{\"percentage\":10}},
  {\"name\":\"Odd\",\"online\":true,\"battery\":{\"level\":\"strange\"}}]}}"' >|$OPENLOGI
chmod +x $OPENLOGI
check "logitech" "$(logitech_read)" \
    '{"error":null,"devices":[{"name":"MX Master","kind":"mouse","level":55,"charging":true},{"name":"MX Keys","kind":"other","level":15,"charging":false}]}'
print -r -- '#!/bin/sh
echo "{\"ok\":false}"' >|$OPENLOGI
check "logitech not running" "$(logitech_read)" '{"error":"not-running","devices":[]}'

# ---- Menu bar reading ----

check "cc flag on" "$(cc_flag $'    "NSStatusItem VisibleCC WiFi" = 1;' WiFi false)" "true"
check "cc flag off" "$(cc_flag $'    "NSStatusItem VisibleCC WiFi" = 0;' WiFi true)" "false"
check "cc flag missing" "$(cc_flag '' Bluetooth false)" "false"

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
# The old watchdog left its sleep running, adopted by launchd but still in
# this process group.
group=$(ps -o pgid= -p $$ | tr -d ' ')
check "no stray sleep" "$(ps -axo pgid=,command= | awk -v g=$group '$1 == g && $2 == "sleep" && $3 == "5"' | wc -l | tr -d ' ')" "0"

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

if (( failures )); then
    print -r -- "helper: $failures failed"
    exit 1
fi
print "helper: ok"
