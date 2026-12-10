# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Prints OmniWM's statusBar.showIcon from settings.luau: "false" when the
# statusBar table sets it to false, else "true". Follows the braces from
# statusBar's own, so the table may sit on one line or hold nested tables;
# only showIcon directly inside it counts. Luau -- comments are skipped,
# but not a -- inside a quoted string (as shortcuts.awk does).
# Used by provider.zsh (omniwm_icon); tested in tests/helper.test.zsh.

# The line without its -- comment; a -- inside a quoted string stays.
function uncomment(line,    i, c, q) {
    q = ""
    for (i = 1; i <= length(line); i++) {
        c = substr(line, i, 1)
        if (q != "") {
            if (c == "\\") i++
            else if (c == q) q = ""
        } else if (c == "\"" || c == "'") {
            q = c
        } else if (c == "-" && substr(line, i + 1, 1) == "-") {
            return substr(line, 1, i - 1)
        }
    }
    return line
}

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
    $0 = uncomment($0)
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
