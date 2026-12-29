#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Tests for tools/check.sh's count of the Luau files OmniWM loads with a
# widget: its settings.luau, style.luau and component.manifest.luau are
# metadata and do not count, as in OmniWM's ShellWidgetSourceLoader. Also for
# its source lints and its Luau pass.
# Run: zsh tests/check.test.zsh

source ${0:A:h}/lib.zsh
# Without luau-lsp on PATH, so only the file count runs.
export PATH=/usr/bin:/bin OMNIWM_SHELL=$WORK/shell

# 60 default lib files and 1 of the style's, then a widget of 3 code files:
# 64, the most OmniWM loads.
mkdir -p $OMNIWM_SHELL/default/lib $WORK/style/lib $WORK/style/widgets/w
for n in {1..60}; do : >$OMNIWM_SHELL/default/lib/d$n.luau; done
: >$WORK/style/lib/s.luau
for f in init one two settings style component.manifest; do : >$WORK/style/widgets/w/$f.luau; done
check "metadata not counted" "$(sh $ROOT/tools/check.sh $WORK/style | grep -c 'Luau files')" "0"
: >$WORK/style/widgets/w/three.luau
check "65 refused" "$(sh $ROOT/tools/check.sh $WORK/style | grep -c 'loads 65 Luau files')" "1"

# ---- Names used on look must be defined ----
# Set in lib/look.luau, lib/mullion/palette.luau or OmniWM's skin.luau.
mkdir -p $WORK/style/lib/mullion
print -r -- 'look.fromSkin = 1' >|$OMNIWM_SHELL/default/lib/skin.luau
print -r -- 'local hooks = { fromLook = 1 }' >|$WORK/style/lib/look.luau
print -r -- 'hooks.fromPalette = 1' >|$WORK/style/lib/mullion/palette.luau
print -rl -- 'f(look.fromSkin, L.fromLook, look.fromPalette) -- look.comment' 'f("lib/look.luau")' >|$WORK/style/widgets/w/one.luau
check "look: defined names" "$(sh $ROOT/tools/check.sh $WORK/style | grep -c 'is not defined')" "0"
print -r -- 'if look.fromLok == 1 then f(L.fromSkni) end' >|$WORK/style/widgets/w/two.luau
look=$(sh $ROOT/tools/check.sh $WORK/style; print "exit $?")
check "look: misspelled names" "$(print -r -- $look | grep 'is not defined' | sed 's/.*: //')" \
    $'look.fromLok is not defined\nlook.fromSkni is not defined'
check "look: misspelled name fails" "${look##*$'\n'}" "exit 1"

# ---- Timers and saves go through lib/mullion/service.luau ----
rm $OMNIWM_SHELL/default/lib/d{1..9}.luau # under the file limit again
print -r -- 'f(omniwm.after, omniwm.store.set)' >|$WORK/style/lib/mullion/service.luau
print -rl -- 'f(omniwm.store.get("a")) -- not omniwm.after' '-- nor omniwm.store.set' >|$WORK/style/widgets/w/two.luau
check "service: allowed" "$(sh $ROOT/tools/check.sh $WORK/style; print "exit $?")" \
    $'check: Luau skipped (luau-lsp not installed)\nexit 0'
print -rl -- 'omniwm.after(1, f)' 'omniwm.store.set("a", 1) -- save' 'local later = omniwm.after' >|$WORK/style/widgets/w/two.luau
service=$(sh $ROOT/tools/check.sh $WORK/style; print "exit $?")
check "service: direct calls" "$(print -r -- $service | grep -c '^\./widgets/w/two.luau:')" "3"
check "service: direct call fails" "${service##*$'\n'}" "exit 1"

# ---- The Luau pass, with a fake luau-lsp ----
# It prints $LSP_OUT after its banner (the one OmniWM's definitions give, or
# the notice without them), and fails
# like the real one does on any diagnostic. Its first $LSP_HANGS runs hang;
# it notes the folder of each run in $LSP_RUNS.
mkdir -p $WORK/bin $WORK/tmp
export LSP_RUNS=$WORK/runs LSP_HANGS=0
print -r -- '#!/bin/sh
pwd >>"$LSP_RUNS"
[ $(($(wc -l <"$LSP_RUNS"))) -gt "$LSP_HANGS" ] || exec sleep 30
case "$*" in
*--definitions*) echo "[INFO] Loading definitions file: x" ;;
*) echo "[WARN] No definitions file provided by client" ;;
esac
printf "%s" "$LSP_OUT"
[ -z "${LSP_CRASH:-}" ] || kill -SEGV $$
exit 1' >|$WORK/bin/luau-lsp
chmod +x $WORK/bin/luau-lsp
rm -rf $OMNIWM_SHELL $WORK/style
mkdir -p $OMNIWM_SHELL/default/widgets $WORK/style/widgets/w $WORK/tests $WORK/flex/r
: >|$OMNIWM_SHELL/omniwm.d.luau
: >|$WORK/style/style.luau
: >|$WORK/style/widgets/w/init.luau
: >|$WORK/tests/a.luau
print -rl -- 'return {' '    kind = "flex",' '}' >|$WORK/flex/r/package.luau
: >|$WORK/flex/r/init.luau
: >|$WORK/config.d.luau
# $1: what luau-lsp prints; the rest: check.sh's arguments. Its output and
# exit code, last.
luau() {
    local out=$1
    shift
    PATH=$WORK/bin:/usr/bin:/bin TMPDIR=$WORK/tmp LSP_OUT=$out OMNIWM_CONFIG_DEFINITIONS=$WORK/config.d.luau \
        sh $ROOT/tools/check.sh "$@" 2>&1
    print "exit $?"
}
nl=$'\n'
check "types: clean" "$(luau '' $WORK/style | tail -2)" \
    "check: ok (types checked against $OMNIWM_SHELL, and 0 default files against the style's libs)${nl}exit 0"
check "types: own diagnostic" "$(luau "widgets/w/init.luau(1,1): TypeError: bad${nl}" $WORK/style)" \
    "widgets/w/init.luau(1,1): TypeError: bad${nl}exit 1"
check "types: entry point not reported" \
    "$(luau "widgets/w/init.luau(2,1): FunctionUnused: Function 'render' is never used${nl}" $WORK/style | tail -1)" "exit 0"
check "types: default file not reported" "$(luau "lib/x.luau(1,1): TypeError: x${nl}" $WORK/style | tail -1)" "exit 0"
check "types: a crash fails" "$(luau "Segmentation fault${nl}" $WORK/style | head -2)" \
    "check: luau-lsp did not run cleanly:${nl}Segmentation fault"
check "types: a silent crash fails" "$(LSP_CRASH=1 luau '' $WORK/style | head -2)" \
    "check: luau-lsp did not run cleanly:${nl}luau-lsp ended by signal 11"
check "tests: clean" "$(luau '' $WORK/style $WORK/tests | grep -c 'types and tests checked')" "1"
check "tests: own diagnostic" "$(luau "tests/a.luau(1,1): TypeError: x${nl}" $WORK/style $WORK/tests)" \
    "tests/a.luau(1,1): TypeError: x${nl}exit 1"
check "flex: clean" "$(luau '' $WORK/flex | head -1)" \
    "check: ok (Flex recipes type-checked in strict mode against $WORK/config.d.luau)"
check "flex: own diagnostic" "$(luau "r/init.luau(1,1): TypeError: x${nl}" $WORK/flex)" \
    "r/init.luau(1,1): TypeError: x${nl}exit 1"
# A run that hangs is tried again in a copy with another name.
: >|$LSP_RUNS
check "hang: tried again" "$(LSP_TIMEOUT=1 LSP_HANGS=2 luau '' $WORK/style | tail -1)" "exit 0"
check "hang: each time in another folder" "$(sort -u $LSP_RUNS | wc -l | tr -d ' ')" "3"
: >|$LSP_RUNS
check "hang: a finding after it still fails" \
    "$(LSP_TIMEOUT=1 LSP_HANGS=1 luau "widgets/w/init.luau(1,1): TypeError: bad${nl}" $WORK/style | tail -2)" \
    "widgets/w/init.luau(1,1): TypeError: bad${nl}exit 1"
: >|$LSP_RUNS
check "hang: gives up" "$(LSP_TIMEOUT=1 LSP_HANGS=99 luau '' $WORK/style | grep -c 'trying another\|did not run cleanly\|^exit 1')" "6"
# The recipes are checked in place, so there is no other folder to try.
: >|$LSP_RUNS
check "hang: flex fails" "$(LSP_TIMEOUT=1 LSP_HANGS=99 luau '' $WORK/flex | tail -1) $(wc -l <$LSP_RUNS | tr -d ' ')" "exit 1 1"
rm $OMNIWM_SHELL/omniwm.d.luau
check "syntax only: error" "$(luau "widgets/w/init.luau(1,1): SyntaxError: x${nl}" $WORK/style)" \
    "widgets/w/init.luau(1,1): SyntaxError: x${nl}exit 1"
check "syntax only: clean" "$(luau '' $WORK/style | tail -1)" "exit 0"
# The syntax-only pass needs no temporary folder: a failing mktemp is fine.
mkdir -p $WORK/nomktemp
print -r -- $'#!/bin/sh\nexit 1' >|$WORK/nomktemp/mktemp
chmod +x $WORK/nomktemp/mktemp
check "syntax only: no temporary folder" \
    "$(PATH=$WORK/nomktemp:$WORK/bin:/usr/bin:/bin LSP_OUT= sh $ROOT/tools/check.sh $WORK/style >/dev/null 2>&1; print $?)" "0"
check "temporary folders removed" "$(ls $WORK/tmp | wc -l | tr -d ' ')" "0"

finish check
