# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# The helper's meeting reading from Calendar rows (sqlite3 -json, see
# meetings_refresh in meetings.zsh): [{start, finish, title, calendar, item,
# text}] in, {at, meetings: [{start, finish, end, title, calendar, url,
# item?}]} out, $at being now and $endless how long a meeting without an end
# counts as on (seconds, ENDLESS in meetings.zsh). end is when the meeting is
# over (see ends below), which the provider's alerts read rather than work
# out again. Every
# event keeps its calendar and item (the event's identifier; left out when
# the database has none), even the same invite in two calendars with one
# link, so the calendar panel matches each event by its own identifier
# (links.luau) and the provider filters quiet calendars per event before it
# puts alerts together.
#
# url: the first Google Meet, Zoom, Teams or Webex link in the text. Hosts
# are matched whole, so a lookalike (evilzoom.us, zoom.us.example.com) is no
# link. A link Outlook rewrote (Safe Links) counts as the one it wraps. Links in HTML notes lose their &amp; escapes, and punctuation that
# ends a sentence after a link is not part of it. Meetings without a link are
# left out, and so are finished ones: the rows reach back 12 hours, so a
# meeting that is still on keeps its link. A meeting without a valid end
# (finish missing or not after start) counts as on for $endless seconds
# after it starts; one with an end is over at that end.
#
# OmniWM refuses a shell value over 4,096 bytes (UTF-8) and keeps the old
# one, so the reading is kept within $ARGS.named.budget bytes (the provider
# passes VALUE_BUDGET; 3,800 when not given, leaving headroom): whole meetings are added, those running
# first and then the soonest, and any that would not fit is left out. Those
# sharing a start and title go in together or not at all, so a lone one
# left is never another event's. At most 50 meetings either way.

# Percent escapes decoded once, only to the characters a link can hold: any
# other (a space, a quote, < or >, a control character) stays escaped.
def unescape:
  def digit: ascii_downcase | explode[0] | if . > 57 then . - 87 else . - 48 end;
  gsub("%(?<a>[0-9a-f])(?<b>[0-9a-f])"; . as $hex
    | ((.a | digit) * 16 + (.b | digit)) as $code
    | if $code > 32 and $code < 127 and ([34, 39, 60, 62] | index($code) | not)
      then [$code] | implode else "%" + $hex.a + $hex.b end; "i");

# Outlook Safe Links (https://eur01.safelinks.protection.outlook.com/?url=…)
# replaced by the link in their url parameter.
def unwrap:
  if test("safelinks"; "i") then
    gsub("https://(?:[a-z0-9-]+\\.)+safelinks\\.protection\\.outlook\\.com/[^\\s<>\"'?]*\\?(?:[^\\s<>\"']*?&(?:amp;)?)?url=(?<target>[^\\s<>\"'&]+)[^\\s<>\"']*";
      .target | unescape; "i")
  else . end;

# Anyone can send an invite, and the patterns here slow down with the square
# of a link's length. So what is too long to be a link is dropped, and of the
# rest only the start is read (a conference link comes before the notes): few
# enough crafted invites cannot keep the reading past CALENDAR_TIMEOUT.
def readable:
  gsub("[^\\s<>\"']{2001,}"; " ") | .[0:20000];

def call_link:
  readable | unwrap
  | [scan("https://(?:meet\\.google\\.com/[a-z]{3}-[a-z]{4}-[a-z]{3}(?![a-z])|(?:[a-z0-9-]+\\.)*zoom\\.us/(?:j|my|w)/[^\\s<>\"']+|teams\\.(?:microsoft\\.com|cloud\\.microsoft)/(?:l/meetup-join|meet)/[^\\s<>\"']+|teams\\.live\\.com/meet/[^\\s<>\"']+|(?:[a-z0-9-]+\\.)*webex\\.com/(?:(?:[a-z0-9._-]+/)?j\\.php\\?MTID=|(?:meet|join|m)/|(?:webappng|wbxmjs/joinservice)/sites/[^/\\s<>\"']+/meeting/)[^\\s<>\"']+)"; "i")]
  | map(gsub("&amp;"; "&") | sub("[).,;:!?\\]]+$"; ""))
  | .[0];

# When a meeting is over: its end, or $endless after its start without one.
def ends:
  if (.finish | type) == "number" and .finish > .start then .finish else .start + $endless end;

($ARGS.named.budget // 3800) as $budget
| {at: $at, meetings: []} as $empty
| ([(. // [])[] | select(.start | type == "number")
    | {start, finish, end: ends, title: (.title // "" | tostring | .[0:200]),
       calendar: (.calendar // "" | tostring | .[0:200]),
       item: (.item // "" | tostring), url: ((.text // "") | call_link)}
    | select(.url != null and .end > $at)]
  | unique_by([.start, .title, .url, .calendar, .item])
  | map(if .item == "" then del(.item) else . end)
  | group_by([.start, .title])
  | sort_by(if .[0].start <= $at then 0 else 1 end, .[0].start)
  | reduce .[] as $group ({size: ($empty | tojson | utf8bytelength), count: 0, list: []};
      ($group | map(tojson | utf8bytelength + 1) | add) as $n
      | if .size + $n <= $budget and .count + ($group | length) <= 50
        then .size += $n | .count += ($group | length) | .list += $group else . end)
  | .list | sort_by(.start)) as $meetings
| $empty | .meetings = $meetings
