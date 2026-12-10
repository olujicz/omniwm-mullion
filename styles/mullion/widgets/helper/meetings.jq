# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# The helper's meeting reading from Calendar rows (sqlite3 -json, see
# meetings_refresh in provider.zsh): [{start, finish, title, calendar, text}]
# in, {at, meetings: [{start, finish, title, calendar, url}]} out, $at being
# now and $endless how long a meeting without an end counts as on (seconds,
# ENDLESS in provider.zsh, which its alerts use too). Two meetings at the
# same time with the same title both stay when their links differ.
#
# url: the first Google Meet, Zoom or Teams link in the text. Hosts are
# matched whole, so a lookalike (evilzoom.us, zoom.us.example.com) is no
# link. Links in HTML notes lose their &amp; escapes, and punctuation that
# ends a sentence after a link is not part of it. Meetings without a link are
# left out, and so are finished ones: the rows reach back 12 hours, so a
# meeting that is still on keeps its link (one without an end counts as on
# for $endless seconds after it starts). At most 50 meetings, the soonest,
# so the reading stays well under OmniShell's limits.

def call_link:
  [scan("https://(?:meet\\.google\\.com/[a-z]{3}-[a-z]{4}-[a-z]{3}(?![a-z])|(?:[a-z0-9-]+\\.)*zoom\\.us/(?:j|my|w)/[^\\s<>\"']+|teams\\.microsoft\\.com/(?:l/meetup-join|meet)/[^\\s<>\"']+|teams\\.live\\.com/meet/[^\\s<>\"']+)"; "i")]
  | map(gsub("&amp;"; "&") | sub("[).,;:!?\\]]+$"; ""))
  | .[0];

{at: $at, meetings: ([(. // [])[]
  | {start, finish, title: (.title // ""), calendar: (.calendar // ""), url: ((.text // "") | call_link)}
  | select(.url != null and (.finish > $at or .start > $at - $endless))]
  | unique_by([.start, .title, .url]) | sort_by(.start) | .[:50])}
