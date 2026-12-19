#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Switches Mullion between frosted auto-hide and docked over-wallpaper mode
# in ~/.config/omniwm/shell/shell.luau (or $OMNIWM_SHELL_CONFIG):
#   tools/autohide.sh on      autoHide = true, transparentBackground = false,
#                             backgroundOpacity = 0.05
#   tools/autohide.sh off     docked over-wallpaper mode (removes those keys)
#   tools/autohide.sh toggle  switches between on and off
#   tools/autohide.sh status  prints on, off, or custom
set -eu

usage() {
    echo "usage: tools/autohide.sh on|off|toggle|status" >&2
    exit 2
}

mode=${1:-}
case "$mode" in
on|off|toggle|status) ;;
*) usage ;;
esac
[ $# -eq 1 ] || usage

config=${OMNIWM_SHELL_CONFIG:-"$HOME/.config/omniwm/shell/shell.luau"}
python=$(command -v python3 || true)
[ -n "$python" ] || { echo "autohide: python3 is required" >&2; exit 1; }

result=$("$python" - "$mode" "$config" <<'PY'
import os
import re
import shutil
import sys
import tempfile

# A shell.luau that is a link (dotfiles) stays one: the file it points to is
# rewritten, with its permissions.
mode, path = sys.argv[1], os.path.realpath(sys.argv[2])

MANAGED_KEYS = ("autoHide", "transparentBackground", "backgroundOpacity")
ON_ENTRIES = (
    ("autoHide", "true"),
    ("transparentBackground", "false"),
    ("backgroundOpacity", "0.05"),
)


def scan_lua_tokens(src: str):
    """Yield (kind, start, end, text) skipping Lua comments and strings."""
    i, n = 0, len(src)
    while i < n:
        ch = src[i]
        # Comment: --[[ ... ]] or -- ...
        if ch == "-" and i + 1 < n and src[i + 1] == "-":
            if i + 2 < n and src[i + 2] == "[":
                m = re.match(r"\[(=*)\[", src[i + 2 :])
                if m:
                    close = "]" + m.group(1) + "]"
                    end = src.find(close, i + 2 + len(m.group(0)))
                    i = n if end == -1 else end + len(close)
                    continue
            end = src.find("\n", i + 2)
            i = n if end == -1 else end + 1
            continue
        # Quoted string
        if ch in ('"', "'"):
            q = ch
            j = i + 1
            while j < n:
                if src[j] == "\\" and j + 1 < n:
                    j += 2
                elif src[j] == q:
                    j += 1
                    break
                else:
                    j += 1
            yield ("str", i, j, src[i:j])
            i = j
            continue
        # Long string [[ ... ]]
        if ch == "[":
            m = re.match(r"\[(=*)\[", src[i:])
            if m:
                close = "]" + m.group(1) + "]"
                end = src.find(close, i + len(m.group(0)))
                j = n if end == -1 else end + len(close)
                yield ("str", i, j, src[i:j])
                i = j
                continue
        if ch in "{}[]=,:;()":
            yield ("sym", i, i + 1, ch)
            i += 1
            continue
        if ch.isalpha() or ch == "_":
            j = i + 1
            while j < n and (src[j].isalnum() or src[j] == "_"):
                j += 1
            yield ("ident", i, j, src[i:j])
            i = j
            continue
        if ch.isdigit() or (ch == "." and i + 1 < n and src[i + 1].isdigit()):
            j = i + 1
            while j < n and (src[j].isalnum() or src[j] == "."):
                j += 1
            yield ("num", i, j, src[i:j])
            i = j
            continue
        i += 1


def find_matching_brace(tokens, open_idx: int) -> int:
    depth = 0
    for idx in range(open_idx, len(tokens)):
        if tokens[idx][3] == "{":
            depth += 1
        elif tokens[idx][3] == "}":
            depth -= 1
            if depth == 0:
                return idx
    raise ValueError("unbalanced braces in shell.luau")


def find_table_field(tokens, open_idx: int, close_idx: int, name: str):
    """Return (key_idx, eq_idx, val_open_idx, val_close_idx) for a direct table field."""
    depth = 0
    idx = open_idx + 1
    while idx < close_idx:
        kind, _, _, text = tokens[idx]
        if text == "{":
            depth += 1
        elif text == "}":
            depth -= 1
        elif depth == 0 and kind == "ident" and text == name:
            if idx + 2 < close_idx and tokens[idx + 1][3] == "=":
                val_start = idx + 2
                if tokens[val_start][3] == "{":
                    val_end = find_matching_brace(tokens, val_start)
                else:
                    val_end = val_start
                return (idx, idx + 1, val_start, val_end)
        idx += 1
    return None


def find_root_table(tokens):
    for idx, (kind, _, _, text) in enumerate(tokens):
        if kind == "ident" and text == "return":
            if idx + 1 < len(tokens) and tokens[idx + 1][3] == "{":
                return (idx + 1, find_matching_brace(tokens, idx + 1))
    return None


def read_managed(src: str, tokens, wb_open: int, wb_close: int):
    found = {}
    for key in MANAGED_KEYS:
        field = find_table_field(tokens, wb_open, wb_close, key)
        if field is not None:
            found[key] = tokens[field[2]][3]
    return found


def detect_status(src: str) -> str:
    if not src.strip():
        return "off"
    tokens = list(scan_lua_tokens(src))
    root = find_root_table(tokens)
    if not root:
        return "off"
    profiles = find_table_field(tokens, root[0], root[1], "profiles")
    if not profiles or tokens[profiles[2]][3] != "{":
        return "off"
    mullion = find_table_field(tokens, profiles[2], profiles[3], "mullion")
    if not mullion or tokens[mullion[2]][3] != "{":
        return "off"
    wb = find_table_field(tokens, mullion[2], mullion[3], "workspaceBar")
    if not wb or tokens[wb[2]][3] != "{":
        return "off"
    found = read_managed(src, tokens, wb[2], wb[3])
    if (
        found.get("autoHide") == "true"
        and found.get("transparentBackground") == "false"
    ):
        return "on"
    if not found or (
        found.get("autoHide") in (None, "false")
        and found.get("transparentBackground") in (None, "true")
        and "backgroundOpacity" not in found
    ):
        return "off"
    return "custom"


def line_indent(src: str, pos: int) -> str:
    line_start = src.rfind("\n", 0, pos) + 1
    m = re.match(r"[ \t]*", src[line_start:pos])
    return m.group(0) if m else ""


def edit_workspace_bar_body(body: str, indent: str, target: str) -> str:
    """Remove MANAGED_KEYS entries from a workspaceBar body, and add ON_ENTRIES if target=='on'."""
    # Parse direct key=value entries inside a synthetic "{ " + body + " }"
    wrapped = "{" + body + "}"
    tokens = list(scan_lua_tokens(wrapped))
    open_i, close_i = 0, len(tokens) - 1

    removals = []
    for key in MANAGED_KEYS:
        field = find_table_field(tokens, open_i, close_i, key)
        if field is None:
            continue
        k_start = tokens[field[0]][1] - 1  # offset back into body
        v_end = tokens[field[3]][2] - 1
        # Consume trailing comma / semicolon
        after = v_end
        while after < len(body) and body[after] in " \t":
            after += 1
        if after < len(body) and body[after] in ",;":
            after += 1
        # If the entry sits alone on its line, remove the whole line
        line_start = body.rfind("\n", 0, k_start)
        line_end = body.find("\n", after)
        before_on_line = body[(line_start + 1 if line_start != -1 else 0) : k_start]
        after_on_line = body[after : (line_end if line_end != -1 else len(body))]
        if before_on_line.strip() == "" and after_on_line.strip() == "":
            start = line_start + 1 if line_start != -1 else 0
            end = line_end + 1 if line_end != -1 else len(body)
            removals.append((start, end))
        else:
            # Inline entry: strip trailing spaces too
            while after < len(body) and body[after] in " \t":
                after += 1
            removals.append((k_start, after))

    out = body
    for start, end in sorted(removals, reverse=True):
        out = out[:start] + out[end:]

    if target == "on":
        item_indent = indent + "    "
        lines = "".join(f"{item_indent}{k} = {v},\n" for k, v in ON_ENTRIES)
        stripped = out.strip()
        if not stripped:
            return "\n" + lines + indent
        if "\n" not in out:
            # Convert single-line non-empty table to multi-line cleanly
            inner = stripped.rstrip(",; \t")
            return f"\n{lines}{item_indent}{inner},\n{indent}"
        # Multi-line table: insert right after the opening newline
        if out.startswith("\n"):
            return "\n" + lines + out[1:]
        return "\n" + lines + out

    # target == "off"
    if not out.strip():
        return ""
    return out


# Where the managed keys live in shell.luau.
PATH_KEYS = ("profiles", "mullion", "workspaceBar")


def nested_block(keys, indent: str) -> str:
    """keys = { ... } nested, holding ON_ENTRIES, at indent, ending with "},"."""
    lines = [f"{indent}{'    ' * depth}{key} = {{" for depth, key in enumerate(keys)]
    inner = indent + "    " * len(keys)
    lines += [f"{inner}{k} = {v}," for k, v in ON_ENTRIES]
    lines += [f"{indent}{'    ' * depth}}}," for depth in reversed(range(len(keys)))]
    return "\n" + "\n".join(lines)


def apply_mode(src: str, target: str) -> str:
    if not src.strip():
        if target == "off":
            return src
        return 'return {\n    profile = "mullion",' + nested_block(PATH_KEYS, "    ") + "\n}\n"

    tokens = list(scan_lua_tokens(src))
    root = find_root_table(tokens)
    if not root:
        raise ValueError("shell.luau has no top-level 'return { ... }' table")

    # Walk down profiles.mullion.workspaceBar; the first table missing is
    # added (on) with the rest of the path inside it.
    open_idx, close_idx, line_at = root[0], root[1], tokens[root[0]][1]
    for depth, key in enumerate(PATH_KEYS):
        field = find_table_field(tokens, open_idx, close_idx, key)
        if not field:
            if target == "off":
                return src
            insert_pos = tokens[open_idx][2]
            indent = line_indent(src, line_at) + "    "
            return src[:insert_pos] + nested_block(PATH_KEYS[depth:], indent) + src[insert_pos:]
        if tokens[field[2]][3] != "{":
            raise ValueError(f"{'.'.join(PATH_KEYS[: depth + 1])} in shell.luau is not a table")
        open_idx, close_idx, line_at = field[2], field[3], tokens[field[0]][1]

    wb_open_end = tokens[open_idx][2]
    wb_close_start = tokens[close_idx][1]
    new_body = edit_workspace_bar_body(src[wb_open_end:wb_close_start], line_indent(src, line_at), target)
    return src[:wb_open_end] + new_body + src[wb_close_start:]


src = ""
if os.path.exists(path):
    with open(path, "r", encoding="utf-8") as fh:
        src = fh.read()

current = detect_status(src)
if mode == "status":
    print(current)
    sys.exit(0)

target = ("off" if current == "on" else "on") if mode == "toggle" else mode
updated = apply_mode(src, target)

# Validate balanced braces on the updated Lua source before writing.
if updated.strip():
    check_tokens = list(scan_lua_tokens(updated))
    root = find_root_table(check_tokens)
    if not root:
        raise ValueError("updated shell.luau lost its top-level return table")

if updated != src or (target == "on" and not os.path.exists(path)):
    parent = os.path.dirname(os.path.abspath(path))
    os.makedirs(parent, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix=".shell-autohide-", dir=parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(updated)
        if os.path.exists(path):
            shutil.copymode(path, tmp)
        os.replace(tmp, path)
    except Exception:
        if os.path.exists(tmp):
            os.unlink(tmp)
        raise

print(target)
PY
)

case "$mode" in
status)
    echo "$result"
    ;;
on|off|toggle)
    if [ "$result" = "on" ]; then
        echo "autohide: on (frosted auto-hide in $config)"
    else
        echo "autohide: off (docked over-wallpaper mode in $config)"
    fi
    ;;
esac
