#!/bin/sh
# Checks a style folder: the syntax of its zsh providers, its Luau code with
# luau-lsp, and its strings/en.luau against the text the code shows.
#
# With OmniWM installed, the Luau code is type-checked the way OmniShell
# loads it: laid over OmniWM's default style, so requires such as ../lib/skin
# resolve, against OmniWM's omniwm.d.luau. Without OmniWM only syntax is
# checked. The Luau checks are skipped with a warning when luau-lsp is not
# installed, the strings check when OmniWM or python3 is missing.
#
# OMNIWM_SHELL overrides the shell folder (default ~/.config/omniwm/shell),
# OMNIWM_APP the app (default /Applications/OmniWM.app).
style=${1:?usage: check.sh <style folder>}
shell=${OMNIWM_SHELL:-$HOME/.config/omniwm/shell}
app=${OMNIWM_APP:-/Applications/OmniWM.app}
tools=$(dirname "$0")
status=0

# find fails when the check fails for any of them; paths may hold spaces.
# shellcheck disable=SC2016 # $f and $s belong to the inner sh
find "$style" -name '*.zsh' -exec sh -c 's=0; for f; do zsh -n "$f" || s=1; done; exit $s' sh {} + || status=1

# Strings: only with OmniWM's own strings to compare against. python3 is
# probed with xcode-select so a Mac without developer tools gets no prompt.
resources="$app/Contents/Resources/OmniWM_OmniWM.bundle/Contents/Resources"
if [ -f "$resources/en.lproj/Shell.strings" ] && xcode-select -p >/dev/null 2>&1; then
    python3 "$tools/check_strings.py" "$style" "$resources" || status=1
else
    echo "check: strings skipped (needs $app and python3)"
fi

if ! command -v luau-lsp >/dev/null 2>&1; then
    echo "check: Luau skipped (luau-lsp not installed)"
    exit $status
fi

files=$(cd "$style" && find . -name '*.luau' | sed 's|^\./||' | sort)

if [ ! -f "$shell/omniwm.d.luau" ] || [ ! -d "$shell/default" ]; then
    errors=$(cd "$style" && printf '%s\n' "$files" | xargs luau-lsp analyze --platform=standard 2>&1 \
        | grep 'SyntaxError')
    if [ -n "$errors" ]; then
        printf '%s\n' "$errors"
        exit 1
    fi
    [ $status -eq 0 ] && echo "check: ok (Luau syntax only: OmniWM's default style not found in $shell)"
    exit $status
fi

tree=$(mktemp -d)
trap 'rm -rf "$tree"' EXIT
cp -R "$shell/default/." "$tree/"
cp -R "$style/." "$tree/"
# Components require ../lib/... from widgets/<name>/; OmniShell resolves that
# to the style's lib/, so mirror it for the checker.
[ -e "$tree/widgets/lib" ] || ln -s ../lib "$tree/widgets/lib"

output=$(cd "$tree" && printf '%s\n' "$files" \
    | xargs luau-lsp analyze --platform=standard --flag:LuauSolverV2=true \
        --definitions=@omniwm="$shell/omniwm.d.luau" 2>&1)

# luau-lsp exits non-zero for any diagnostic, including ones in OmniWM's own
# default files, so its status cannot tell a crash from a finding. Instead
# every line must be its banner or a diagnostic (with its indented detail);
# anything else, such as a crash or a bad flag, fails the check.
unexpected=$(printf '%s\n' "$output" | grep -v '^\[INFO\]' | grep -vE '^[^ ]+\([0-9]+,[0-9]+\): ' \
    | grep -vE '^([[:space:]]|$)')
if ! printf '%s\n' "$output" | grep -q '^\[INFO\] Loading definitions file'; then
    unexpected="${unexpected:-luau-lsp did not load omniwm.d.luau}"
fi
if [ -n "$unexpected" ]; then
    echo "check: luau-lsp did not run cleanly:"
    printf '%s\n' "$unexpected"
    exit 1
fi

# Report only the style's own files, and not the widget entry points
# (render, popout) that OmniShell calls but nothing in the file does, nor
# writes to the widget globals omniwm.d.luau declares (interval, spanIslands).
report=$(printf '%s\n' "$output" \
    | grep -E "^($(printf '%s\n' "$files" | sed 's/[.]/[.]/g' | paste -sd '|' -))\(" \
    | grep -vE "FunctionUnused: Function '(render|popout)' is never used" \
    | grep -vE "BuiltinGlobalWrite: Built-in global '(interval|spanIslands)' is overwritten")
if [ -n "$report" ]; then
    printf '%s\n' "$report"
    exit 1
fi
[ $status -eq 0 ] && echo "check: ok (types and strings checked against $shell and $app)"
exit $status
