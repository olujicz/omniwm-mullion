# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# The helper's meeting reading from Calendar rows (sqlite3 -json, see
# meetings_refresh in provider.zsh): [{start, finish, title, calendar, item,
# text}] in, {at, meetings: [{start, finish, end, title, calendar, url,
# item?}]} out, $at being now and $endless how long a meeting without an end
# counts as on (seconds, ENDLESS in provider.zsh). end is when the meeting is
# over (see ends below), which the provider's alerts read rather than work
# out again. Two
# meetings at the same time with the same title both stay when their links
# differ; only then do they keep item (the event's identifier), so the
# calendar panel can tell them apart (links.luau).
#
# url: the first Google Meet, Zoom or Teams link in the text. Hosts are
# matched whole, so a lookalike (evilzoom.us, zoom.us.example.com) is no
# link. Links in HTML notes lose their &amp; escapes, and punctuation that
# ends a sentence after a link is not part of it. Meetings without a link are
# left out, and so are finished ones: the rows reach back 12 hours, so a
# meeting that is still on keeps its link. A meeting without a valid end
# (finish missing or not after start) counts as on for $endless seconds
# after it starts; one with an end is over at that end.
#
# OmniWM refuses a shell value over 4,096 bytes (UTF-8) and keeps the old
# one, so the reading is kept within $ARGS.named.budget bytes (3,800 when
# not given, leaving headroom): whole meetings are added, those running
# first and then the soonest, and any that would not fit is left out. Those
# sharing a start and title go in together or not at all, so a lone one
# left is never another event's. At most 50 meetings either way.

def call_link:
  [scan("https://(?:meet\\.google\\.com/[a-z]{3}-[a-z]{4}-[a-z]{3}(?![a-z])|(?:[a-z0-9-]+\\.)*zoom\\.us/(?:j|my|w)/[^\\s<>\"']+|teams\\.microsoft\\.com/(?:l/meetup-join|meet)/[^\\s<>\"']+|teams\\.live\\.com/meet/[^\\s<>\"']+)"; "i")]
  | map(gsub("&amp;"; "&") | sub("[).,;:!?\\]]+$"; ""))
  | .[0];

# When a meeting is over: its end, or $endless after its start without one.
def ends:
  if (.finish | type) == "number" and .finish > .start then .finish else .start + $endless end;

($ARGS.named.budget // 3800) as $budget
| {at: $at, meetings: []} as $empty
| ([(. // [])[] | select(.start | type == "number")
    | {start, finish, end: ends, title: (.title // ""), calendar: (.calendar // ""),
       item: (.item // "" | tostring), url: ((.text // "") | call_link)}
    | select(.url != null and .end > $at)]
  | unique_by([.start, .title, .url])
  | group_by([.start, .title])
  | map(if length > 1 then . else map(del(.item)) end | map(if .item == "" then del(.item) else . end))
  | sort_by(if .[0].start <= $at then 0 else 1 end, .[0].start)
  | reduce .[] as $group ({size: ($empty | tojson | utf8bytelength), count: 0, list: []};
      ($group | map(tojson | utf8bytelength + 1) | add) as $n
      | if .size + $n <= $budget and .count + ($group | length) <= 50
        then .size += $n | .count += ($group | length) | .list += $group else . end)
  | .list | sort_by(.start)) as $meetings
| $empty | .meetings = $meetings
