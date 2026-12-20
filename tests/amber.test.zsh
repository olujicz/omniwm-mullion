#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Amber ("warning") means "needs attention", never "a mode is on". Night Shift
# is a mode: in Control Center it lights up in the accent like Dark Mode and
# Dim Inactive Windows, so the only amber left there is the low battery. The
# states that do need attention stay amber: Keep Awake, Secure Input, Wi-Fi
# off or disconnected, OmniWM's paused shortcuts, and the OmniWM icon while
# Secure Input pauses its shortcuts. Low Power Mode stays amber as macOS shows it. The keyboard
# layout keycap is always neutral.
# A lint of the Luau source, not a behaviour test: the tints are read from
# the code as written. Run by just test, or: zsh tests/amber.test.zsh

source ${0:A:h}/lib.zsh

# Every file read below. Checked here, in this shell: code() runs in
# command substitutions, where a failure count would be lost.
for file in lib/mullion/control-center.luau widgets/live/init.luau widgets/omniwm/init.luau \
    lib/mullion/pills.luau lib/mullion/batteries-panel.luau widgets/controls/init.luau; do
    [[ -f $STYLE/$file ]] && continue
    print -r -- "FAIL missing $file"
    exit 1
done

code() { # file: its lines with comments cut off
    sed -E 's/--.*$//' $STYLE/$1
}

# Control Center: the battery takes its colour from power.tint (amber when
# low; control-center.test.luau checks the levels), and nothing else there is
# amber in any form ("warning", "warning/0.3", a constant named for it, or
# orange). Night Shift sets no tint, so it takes the accent.
cc=$(code lib/mullion/control-center.luau)
check "control-center battery tint" "$(print -r -- $cc | grep -c 'tint = power\.tint(level, charging)')" "1"
check "control-center night shift present" "$(print -r -- $cc | grep -c 'key = "night-shift"')" "1"
check "control-center amber outside low battery" "$(print -r -- $cc | grep -n -i -E 'warning|amber|orange')" ""
check "night shift tinted" "$(print -r -- $cc | grep -i -E 'night' | grep -c -E 'tint|error|success|#[0-9A-Fa-f]')" "0"

# Kept amber: each needs attention.
for key in awake secure-input; do
    # The closing line of the statusProps({ ... }) call that holds the key.
    got=$(code widgets/live/init.luau | awk -v key="key = \"$key\"," '
        /statusProps\(\{/ { on = 1; has = 0 }
        on && index($0, key) { has = 1 }
        on && /}, "/ { if (has) { print; exit } on = 0 }' | grep -c '}, "warning", "alert", ctx)')
    check "live $key amber" "$got" "1"
done
got=$(code widgets/omniwm/init.luau | grep -c 'color = if locked then "warning"')
check "omniwm locked amber" "$got" "1"
got=$(code lib/mullion/pills.luau | grep -c 'tint = if mode == "paused" then "warning"')
check "paused shortcuts amber" "$got" "1"
# Low Power Mode: a mode, but amber as macOS shows it (the owner's call).
got=$(code lib/mullion/batteries-panel.luau | grep -c 'cell("leaf.fill", "On", "Low Power", "warning")')
check "low power amber" "$got" "1"

# The keyboard layout keycap: neutral border and symbol colour, no status tint.
check "layout keycap present" "$(code widgets/controls/init.luau | grep -c 'local layout = ctx.data.inputSource')" "2"
layout=$(code widgets/controls/init.luau | awk '/local layout = ctx.data.inputSource/ { on = 1 } on { print } on && /^end/ { exit }' | grep -c -E 'warning|success|error|accent|tint|#[0-9A-Fa-f]')
check "layout keycap tinted" "$layout" "0"

finish amber
