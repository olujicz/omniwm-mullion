# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Reads what the helper needs from OmniWM's settings.luau, one line each,
# tab-separated:
#   statusbar <true|false>  whether OmniWM's menu bar item shows (one line)
#   hyper <modifiers>       the first hyperKeyModifiers = "..." (at most one)
#   hint <id> <key>         the key of toggleScratchpad.<id>: its binding's
#                           last part after a +, unless it is Unassigned or
#                           does not hold Hyper (by name, or each of its
#                           modifiers): hints show while Hyper is held
#
# With -v only=calendars it reads shell.luau instead: the identifiers in its
# top-level hiddenCalendars list, one a line and nothing else.
#
# statusbar comes from the first statusBar = { } table: "false" when
# enabled = false (OmniWM removes the item), or when the item has nothing to
# draw (showIcon = false with no workspace name, pills or layout), else
# "true". The last value of a key counts; unset keys take OmniWM's defaults
# (enabled and showIcon on, the rest off). Only keys directly inside the
# table count, which may sit on one line or hold nested tables.
#
# A hotkey is one { } table, on one line or several, with its id and binding
# in either order.
#
# Strings and comments are read as Luau reads them: either quote, with \
# escapes, or [[ ]]; a brace or -- inside a string, or anything in a
# comment, counts for nothing.
# Used by provider.zsh (settings_read) and meetings.zsh (calendars_hidden);
# tested in tests/helper.test.zsh (statusbar and calendars) and
# tests/provider.test.zsh (hyper and hints).

# ---- Luau tokens ----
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

# Text that fits in a tab-separated line.
function plain(s) {
    return s !~ /[\t\n\r]/
}

# The statusbar line.
function statusbar(    k, depth, on, shown) {
    on["enabled"] = 1
    on["showIcon"] = 1
    for (k = 1; k <= ntok; k++) {
        if (key(k, "statusBar") && is(k + 1, "=") && is(k + 2, "{")) break
    }
    depth = 0
    for (k += 2; k <= ntok; k++) {
        if (is(k, "{")) {
            depth++
        } else if (is(k, "}")) {
            if (--depth == 0) break
        } else if (depth == 1 && tt[k] == "name" && key(k, tv[k]) && is(k + 1, "=") && tt[k + 2] == "name") {
            if (tv[k + 2] == "false") on[tv[k]] = 0
            else if (tv[k + 2] == "true") on[tv[k]] = 1
        }
    }
    shown = on["enabled"] && (on["showIcon"] || on["showWorkspaceName"] || on["pillStyle"] || on["showLayout"])
    print "statusbar\t" (shown ? "true" : "false")
}

# Sets has[] to the modifiers in s, such as "Hyper+Left Shift", as OmniWM reads
# them: in any case, with or without a side. A binding's key lands there too.
function modifiers(s, has,    n, i, part) {
    split("", has)
    s = tolower(s)
    gsub(/[ -]/, "", s)
    n = split(s, part, "+")
    for (i = 1; i <= n; i++) {
        sub(/^(left|right)/, "", part[i])
        has[part[i]] = 1
    }
}

# Whether binding s holds Hyper, the modifiers in hyper.
function holds_hyper(s, hyper,    has, want, m) {
    modifiers(s, has)
    if ("hyper" in has) return 1
    modifiers(hyper, want)
    for (m in want) if (!(m in has)) return 0
    return 1
}

# The hyper and hint lines. hyperKeyModifiers may follow the hotkeys, so the
# hints wait for the end.
function shortcuts(    k, depth, hyper, id, b, s, n, hint, bound) {
    depth = 0
    hyper = ""
    n = 0
    for (k = 1; k <= ntok; k++) {
        if (is(k, "{")) {
            depth++
            id[depth] = ""
            b[depth] = ""
        } else if (is(k, "}")) {
            if (depth > 0) {
                s = b[depth]
                if (id[depth] != "" && s != "" && s != "Unassigned") {
                    n++
                    hint[n] = id[depth]
                    bound[n] = s
                }
                depth--
            }
        } else if (tt[k + 2] == "string" && is(k + 1, "=") && plain(tv[k + 2])) {
            if (hyper == "" && key(k, "hyperKeyModifiers")) {
                print "hyper\t" tv[k + 2]
                hyper = tv[k + 2]
            } else if (depth > 0 && key(k, "binding")) {
                b[depth] = tv[k + 2]
            } else if (depth > 0 && key(k, "id") && tv[k + 2] ~ /^toggleScratchpad\.[0-9]+$/) {
                s = tv[k + 2]
                sub(/^toggleScratchpad\./, "", s)
                id[depth] = s
            }
        }
    }
    # OmniWM's default.
    if (hyper == "") hyper = "Control+Option+Shift+Command"
    for (k = 1; k <= n; k++) {
        s = bound[k]
        if (!holds_hyper(s, hyper)) continue
        sub(/.*\+/, "", s)
        if (s != "") print "hint\t" hint[k] "\t" s
    }
}

# The identifiers in hiddenCalendars, directly inside the file's one table.
function calendars(    k, depth, list) {
    depth = 0
    for (k = 1; k <= ntok; k++) {
        if (is(k, "{")) {
            depth++
            if (depth == 2) list = is(k - 1, "=") && key(k - 2, "hiddenCalendars")
        } else if (is(k, "}")) {
            depth--
        } else if (depth == 2 && list && tt[k] == "string" && plain(tv[k])) {
            print tv[k]
        }
    }
}

END {
    if (only == "calendars") {
        calendars()
        exit
    }
    statusbar()
    shortcuts()
}
