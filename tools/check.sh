#!/bin/sh
# Checks every .luau file under the given style folder with luau-lsp, and the
# syntax of its zsh providers and Swift helpers.
#
# With OmniWM installed, it type-checks the style the way OmniShell loads it:
# the style laid over OmniWM's default style, so requires such as
# ../lib/skin resolve, against OmniWM's omniwm.d.luau. Without OmniWM it only
# checks syntax. Skipped with a warning when luau-lsp is not installed.
#
# OMNIWM_SHELL overrides the shell folder (default ~/.config/omniwm/shell).
style=${1:?usage: check.sh <style folder>}
shell=${OMNIWM_SHELL:-$HOME/.config/omniwm/shell}

# Provider scripts and helpers: a syntax check is all they need here.
for script in $(find "$style" -name '*.zsh'); do
    zsh -n "$script" || exit 1
done
if [ -x /usr/bin/swiftc ]; then
    for source in $(find "$style" -name '*.swift'); do
        /usr/bin/swiftc -parse "$source" || exit 1
    done
fi

if ! command -v luau-lsp >/dev/null 2>&1; then
    echo "check: skipped (luau-lsp not installed)"
    exit 0
fi

files=$(cd "$style" && find . -name '*.luau' | sed 's|^\./||' | sort)

if [ ! -f "$shell/omniwm.d.luau" ] || [ ! -d "$shell/default" ]; then
    errors=$(cd "$style" && printf '%s\n' "$files" | xargs luau-lsp analyze --platform=standard 2>&1 \
        | grep 'SyntaxError')
    if [ -n "$errors" ]; then
        printf '%s\n' "$errors"
        exit 1
    fi
    echo "check: ok (syntax only: OmniWM's default style not found in $shell)"
    exit 0
fi

tree=$(mktemp -d)
trap 'rm -rf "$tree"' EXIT
cp -R "$shell/default/." "$tree/"
cp -R "$style/." "$tree/"
# Components require ../lib/... from widgets/<name>/; OmniShell resolves that
# to the style's lib/, so mirror it for the checker.
[ -e "$tree/widgets/lib" ] || ln -s ../lib "$tree/widgets/lib"

# Report only the style's own files, and not the widget entry points
# (render, popout) that OmniShell calls but nothing in the file does.
report=$(cd "$tree" && printf '%s\n' "$files" \
    | xargs luau-lsp analyze --platform=standard --definitions=@omniwm="$shell/omniwm.d.luau" 2>&1 \
    | grep -v '^\[INFO\]' \
    | grep -E "^($(printf '%s\n' "$files" | sed 's/[.]/[.]/g' | paste -sd '|' -))\(" \
    | grep -vE "FunctionUnused: Function '(render|popout)' is never used")
if [ -n "$report" ]; then
    printf '%s\n' "$report"
    exit 1
fi
echo "check: ok (types checked against $shell)"
