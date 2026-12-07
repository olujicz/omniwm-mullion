# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Prints OmniWM's statusBar.showIcon from settings.luau: "false" when the
# statusBar table sets it to false, else "true". Follows the braces from
# statusBar's own, so the table may sit on one line or hold nested tables;
# only showIcon directly inside it counts. Luau comments are skipped.
# Used by provider.zsh (omniwm_icon); tested in tests/helper.test.zsh.

function scan(text,    i, c) {
    for (i = 1; i <= length(text); i++) {
        c = substr(text, i, 1)
        if (c == "{") {
            depth++
        } else if (c == "}") {
            depth--
            if (depth == 0) {
                done = 1
                return
            }
        } else if (depth == 1 && substr(text, i) ~ /^showIcon[[:space:]]*=[[:space:]]*false([^A-Za-z0-9_]|$)/ \
            && (i == 1 || substr(text, i - 1, 1) !~ /[A-Za-z0-9_.]/)) {
            hidden = 1
        }
    }
}

BEGIN { inside = 0; depth = 0; hidden = 0; done = 0 }

{
    sub(/--.*/, "")
    if (!inside) {
        if (match($0, /(^|[^A-Za-z0-9_.])statusBar[[:space:]]*=[[:space:]]*\{/)) {
            inside = 1
            scan(substr($0, RSTART + RLENGTH - 1))
        }
    } else {
        scan($0)
    }
    if (done) exit
}

END { print (hidden ? "false" : "true") }
