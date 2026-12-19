#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Tests for tools/autohide.sh: switching Mullion between frosted auto-hide
# (on: autoHide = true, transparentBackground = false, backgroundOpacity = 0.05)
# and docked over-wallpaper mode (off) while preserving every other key,
# comment and profile section in shell.luau.
# Run: zsh tests/autohide.test.zsh

source ${0:A:h}/lib.zsh

export OMNIWM_SHELL_CONFIG=$WORK/shell.luau
run() { sh $ROOT/tools/autohide.sh "$@" }

# ---- missing file: status is off, off leaves it absent, on creates it ----
check "missing: status" "$(run status)" "off"
run off >/dev/null
check "missing: off creates nothing" "$([[ -e $OMNIWM_SHELL_CONFIG ]] && echo yes || echo no)" "no"
run on >/dev/null
check "created: file exists" "$([[ -f $OMNIWM_SHELL_CONFIG ]] && echo yes || echo no)" "yes"
check "created: status is on" "$(run status)" "on"
check "created: autoHide" "$(grep -c 'autoHide = true,' $OMNIWM_SHELL_CONFIG)" "1"
check "created: transparentBackground" "$(grep -c 'transparentBackground = false,' $OMNIWM_SHELL_CONFIG)" "1"
check "created: backgroundOpacity" "$(grep -c 'backgroundOpacity = 0.05,' $OMNIWM_SHELL_CONFIG)" "1"

# ---- existing shell.luau: preserves other workspaceBar keys and sections ----
cat >|$OMNIWM_SHELL_CONFIG <<'LUA'
-- Mullion user config
return {
    profile = "mullion",
    profiles = {
        mullion = {
            workspaceBar = {
                position = "right",
                revealModifier = "controlOptionCommandShift",
            },
            monitorBarOverrides = {
                { id = "M1", height = 48, autoHide = false },
            },
            widgets = {
                clock = { date = true },
            },
        },
    },
}
LUA

check "existing: initial status off" "$(run status)" "off"
run on >/dev/null
check "existing on: status" "$(run status)" "on"
check "existing on: keeps position" "$(grep -c 'position = "right",' $OMNIWM_SHELL_CONFIG)" "1"
check "existing on: keeps revealModifier" "$(grep -c 'revealModifier = "controlOptionCommandShift",' $OMNIWM_SHELL_CONFIG)" "1"
check "existing on: keeps monitorBarOverrides untouched" "$(grep -c 'autoHide = false' $OMNIWM_SHELL_CONFIG)" "1"
check "existing on: keeps widgets" "$(grep -c 'clock = { date = true }' $OMNIWM_SHELL_CONFIG)" "1"
check "existing on: keeps comment" "$(grep -c '^-- Mullion user config$' $OMNIWM_SHELL_CONFIG)" "1"

# ---- toggle: on -> off -> on ----
run toggle >/dev/null
check "toggle off: status" "$(run status)" "off"
check "toggle off: removes autoHide" "$(grep -c 'autoHide = true' $OMNIWM_SHELL_CONFIG || true)" "0"
check "toggle off: removes transparentBackground" "$(grep -c 'transparentBackground' $OMNIWM_SHELL_CONFIG || true)" "0"
check "toggle off: removes backgroundOpacity" "$(grep -c 'backgroundOpacity' $OMNIWM_SHELL_CONFIG || true)" "0"
check "toggle off: keeps position" "$(grep -c 'position = "right",' $OMNIWM_SHELL_CONFIG)" "1"
check "toggle off: keeps revealModifier" "$(grep -c 'revealModifier = "controlOptionCommandShift",' $OMNIWM_SHELL_CONFIG)" "1"
check "toggle off: keeps monitorBarOverrides" "$(grep -c 'autoHide = false' $OMNIWM_SHELL_CONFIG)" "1"

run toggle >/dev/null
check "toggle back on: status" "$(run status)" "on"

# ---- single-line workspaceBar table ----
cat >|$OMNIWM_SHELL_CONFIG <<'LUA'
return {
    profiles = { mullion = { workspaceBar = { position = "right" } } },
}
LUA
run on >/dev/null
check "inline table on: status" "$(run status)" "on"
check "inline table on: keeps position" "$(grep -c 'position = "right"' $OMNIWM_SHELL_CONFIG)" "1"
run off >/dev/null
check "inline table off: status" "$(run status)" "off"
check "inline table off: keeps position" "$(grep -c 'position = "right"' $OMNIWM_SHELL_CONFIG)" "1"

# ---- missing workspaceBar block inside profiles.mullion ----
cat >|$OMNIWM_SHELL_CONFIG <<'LUA'
return {
    profile = "mullion",
    profiles = {
        mullion = {
            widgets = { clock = { date = true } },
        },
    },
}
LUA
check "no workspaceBar: status off" "$(run status)" "off"
run on >/dev/null
check "no workspaceBar on: status on" "$(run status)" "on"
check "no workspaceBar on: keeps widgets" "$(grep -c 'widgets = { clock = { date = true } }' $OMNIWM_SHELL_CONFIG)" "1"

# ---- custom combination detected, toggle moves it to on ----
cat >|$OMNIWM_SHELL_CONFIG <<'LUA'
return {
    profiles = {
        mullion = {
            workspaceBar = {
                autoHide = true,
            },
        },
    },
}
LUA
check "custom: status" "$(run status)" "custom"
run toggle >/dev/null
check "custom toggle: status on" "$(run status)" "on"
check "custom toggle: sets transparentBackground" "$(grep -c 'transparentBackground = false,' $OMNIWM_SHELL_CONFIG)" "1"
check "custom toggle: sets backgroundOpacity" "$(grep -c 'backgroundOpacity = 0.05,' $OMNIWM_SHELL_CONFIG)" "1"

# ---- one-line table with ";" separators stays valid Lua ----
print -r -- 'return { profiles = { mullion = { workspaceBar = { position = "left"; } } } }' >|$OMNIWM_SHELL_CONFIG
run on >/dev/null
check "semicolon: no stray separator" "$(grep -c ';,' $OMNIWM_SHELL_CONFIG)" "0"
check "semicolon: key kept" "$(grep -c 'position = "left",' $OMNIWM_SHELL_CONFIG)" "1"

# ---- a linked shell.luau (dotfiles) stays a link, with its permissions ----
mv $OMNIWM_SHELL_CONFIG $WORK/dotfile.luau
chmod 644 $WORK/dotfile.luau
ln -s $WORK/dotfile.luau $OMNIWM_SHELL_CONFIG
run off >/dev/null
check "link: kept" "$([[ -L $OMNIWM_SHELL_CONFIG ]] && echo yes || echo no)" "yes"
check "link: its file changed" "$(grep -c autoHide $WORK/dotfile.luau)" "0"
check "link: permissions kept" "$(stat -f %Lp $WORK/dotfile.luau)" "644"

# ---- bad usage exits 2 ----
if run bogus 2>/dev/null; then
    check "bad usage: fails" "ok" "fail"
else
    check "bad usage: exit code" "$?" "2"
fi

finish "autohide"
