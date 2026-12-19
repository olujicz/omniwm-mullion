#!/bin/sh
# shellcheck shell=sh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Puts the installed style in a state to check by hand, without waiting for
# a real one:
#   tools/scenario.sh alert   a Google Meet meeting in 2 minutes ($TITLE,
#                             "Scenario meeting" by default): publishes
#                             it as the helper would (mullion.alert) and
#                             opens the meeting card in the Live panel
#   tools/scenario.sh clear   takes the meeting away again
# Start or pause music yourself to try both cases. The card goes away on its
# own 3 minutes after "alert" (links.ALERT_FRESH).
set -eu
tool=scenario
# shellcheck source=tools/lib.sh
. "$(dirname "$0")/lib.sh"

case "${1:-}" in
alert)
    now=$(date +%s)
    ctl shell set mullion.alert "{\"at\":$now,\"title\":\"${TITLE:-Scenario meeting}\",\"start\":$((now + 120)),\"finish\":$((now + 1800)),\"url\":\"https://meet.google.com/aaa-bbbb-ccc\"}" >/dev/null
    ctl shell trigger live alert >/dev/null
    echo "Meeting card published: check it in the Live panel."
    ;;
clear)
    # "ignored: no_change" (exit 1) when there was none: fine.
    ctl shell unset mullion.alert >/dev/null || true
    echo "Meeting cleared."
    ;;
*)
    echo "usage: tools/scenario.sh alert|clear" >&2
    exit 2
    ;;
esac
