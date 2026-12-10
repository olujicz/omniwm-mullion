# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Prints OmniWM's statusBar.showIcon from settings.luau: "false" when the
# first statusBar = { } table sets it to false (the last showIcon in it
# counts), else "true". Follows the braces from statusBar's own, so the
# table may sit on one line or hold nested tables; only showIcon directly
# inside it counts. Strings and comments are read as Luau reads them, so a
# brace or -- inside a string, or anything in a comment, counts for
# nothing (as in shortcuts.awk).
# Used by provider.zsh (omniwm_icon); tested in tests/helper.test.zsh.

# ---- Luau tokens (the same in status-icon.awk and shortcuts.awk) ----
# Each line is split into tokens: tt[n] is "name" (a word or number),
# "string" (tv[n] its text, from "", '' or `` quotes with \ escapes, or
# [[ ]] long brackets) or "punct" (one character). Comments (-- to the end
# of the line, or --[[ ]] long ones) and spaces are skipped, so a brace,
# quote or -- inside a string or comment counts for nothing. A long string
# or comment may run over several lines (long_close holds its end until it
# is found).

function token(type, value) {
    ntok++
    tt[ntok] = type
    tv[ntok] = value
}

# The level of a long bracket opening at i ([[ is 0, [=[ is 1, ...), or -1.
function long_level(line, i,    j) {
    if (substr(line, i, 1) != "[") return -1
    j = i + 1
    while (substr(line, j, 1) == "=") j++
    return substr(line, j, 1) == "[" ? j - i - 1 : -1
}

# A long string or comment opening at i; returns where the line goes on,
# or 0 when it runs past the line.
function long_open(line, i, level, comment,    ending, body, j) {
    ending = "]"
    for (j = 0; j < level; j++) ending = ending "="
    ending = ending "]"
    body = substr(line, i + level + 2)
    j = index(body, ending)
    if (!j) {
        long_close = ending
        long_comment = comment
        long_text = body == "" ? "" : body "\n"
        return 0
    }
    if (!comment) token("string", substr(body, 1, j - 1))
    return i + level + 2 + j - 1 + length(ending)
}

function lex(line,    i, n, c, d, j, q, v, level) {
    i = 1
    n = length(line)
    if (long_close != "") {
        j = index(line, long_close)
        if (!j) {
            if (!long_comment) long_text = long_text line "\n"
            return
        }
        if (!long_comment) token("string", long_text substr(line, 1, j - 1))
        i = j + length(long_close)
        long_close = ""
    }
    while (i <= n) {
        c = substr(line, i, 1)
        if (c == " " || c == "\t" || c == "\r" || c == "\f") {
            i++
        } else if (c == "-" && substr(line, i + 1, 1) == "-") {
            level = long_level(line, i + 2)
            if (level < 0) return
            i = long_open(line, i + 2, level, 1)
            if (!i) return
        } else if (c == "[" && (level = long_level(line, i)) >= 0) {
            i = long_open(line, i, level, 0)
            if (!i) return
        } else if (c == "\"" || c == "'" || c == "`") {
            v = ""
            for (i++; i <= n; i++) {
                d = substr(line, i, 1)
                if (d == "\\") {
                    i++
                    v = v substr(line, i, 1)
                } else if (d == c) {
                    i++
                    break
                } else {
                    v = v d
                }
            }
            token("string", v)
        } else if (c ~ /[A-Za-z0-9_]/) {
            for (j = i + 1; j <= n && substr(line, j, 1) ~ /[A-Za-z0-9_]/; j++) {}
            token("name", substr(line, i, j - i))
            i = j
        } else {
            token("punct", c)
            i++
        }
    }
}

function is(k, p) {
    return tt[k] == "punct" && tv[k] == p
}

# Token k is the name s, not a field of something else (x.s or x:s).
function key(k, s) {
    return tt[k] == "name" && tv[k] == s && !(k > 1 && (is(k - 1, ".") || is(k - 1, ":")))
}

{ lex($0) }

END {
    hidden = 0
    for (k = 1; k <= ntok; k++) {
        if (key(k, "statusBar") && is(k + 1, "=") && is(k + 2, "{")) break
    }
    depth = 0
    for (k += 2; k <= ntok; k++) {
        if (is(k, "{")) {
            depth++
        } else if (is(k, "}")) {
            if (--depth == 0) break
        } else if (depth == 1 && key(k, "showIcon") && is(k + 1, "=") && tt[k + 2] == "name") {
            if (tv[k + 2] == "false") hidden = 1
            else if (tv[k + 2] == "true") hidden = 0
        }
    }
    print (hidden ? "false" : "true")
}
