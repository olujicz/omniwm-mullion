# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Reads the shortcut hints' settings from OmniWM's settings.luau, one line
# each, tab-separated:
#   hyper <modifiers>   the first hyperKeyModifiers = "..." (at most one line)
#   hint <id> <key>     the key of toggleScratchpad.<id>: its binding's last
#                       part after a +, unless the binding is Unassigned
# A hotkey is one { } table, on one line or several, with its id and
# binding in either order. Luau -- comments are skipped, but not a --
# inside a quoted string (as status-icon.awk does).
# Used by provider.zsh (shortcuts_read); tested in tests/provider.test.zsh.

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

BEGIN { hyper = 0; b = ""; id = "" }

{
    line = uncomment($0)
    if (!hyper && match(line, /hyperKeyModifiers[[:space:]]*=[[:space:]]*"[^"]*"/)) {
        s = substr(line, RSTART, RLENGTH)
        sub(/^[^"]*"/, "", s)
        sub(/"$/, "", s)
        print "hyper\t" s
        hyper = 1
    }
    if (line ~ /\{/) {
        b = ""; id = ""
    }
    if (line ~ /binding *= *"/) {
        s = line; sub(/.*binding *= *"/, "", s); sub(/".*/, "", s); b = s
    }
    if (line ~ /id *= *"toggleScratchpad\.[0-9]+"/) {
        s = line; sub(/.*toggleScratchpad\./, "", s); sub(/".*/, "", s); id = s
    }
    if (line ~ /\}/) {
        if (id != "" && b != "" && b != "Unassigned") {
            sub(/.*\+/, "", b)
            if (b != "") print "hint\t" id "\t" b
        }
        b = ""; id = ""
    }
}
