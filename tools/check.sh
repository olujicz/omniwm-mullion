#!/bin/sh
# Checks a style folder: the syntax of its zsh providers and that each
# provider program is executable, its C helpers with clang, its Luau code with
# luau-lsp, and its strings/en.luau against the text the code shows.
#
# With OmniWM's shell files at hand, the Luau code is type-checked the way
# OmniShell loads it: laid over OmniWM's default style, so requires such as
# ../lib/skin resolve, against OmniWM's omniwm.d.luau. A style lib named like
# one of the default style's replaces it for OmniWM's own widgets too, so the
# default files that require such a lib are checked against the style's copy
# as well. Without those shell files only syntax is checked. Each check is
# skipped with a warning when its tool is missing: luau-lsp, clang with the
# libimobiledevice headers, or OmniWM's strings and python3.
#
# OMNIWM_SHELL overrides the shell folder (default ~/.config/omniwm/shell),
# OMNIWM_APP the app (default /Applications/OmniWM.app). Without the app,
# OMNIWM_STRINGS may name OmniWM's Shell.xcstrings source to check strings
# against.
style=$(cd "${1:?usage: check.sh <style folder>}" && pwd) || exit 1
shell=${OMNIWM_SHELL:-$HOME/.config/omniwm/shell}
app=${OMNIWM_APP:-/Applications/OmniWM.app}
tools=$(dirname "$0")
status=0

# find fails when the check fails for any of them; paths may hold spaces.
# shellcheck disable=SC2016 # $f and $s belong to the inner sh
find "$style" -name '*.zsh' -exec sh -c 's=0; for f; do zsh -n "$f" || s=1; done; exit $s' sh {} + || status=1

# OmniShell runs a provider's command directly, so it must be executable.
notexec=$(find "$style" -name 'component.manifest.luau' | while read -r manifest; do
    sed -n 's/.*command *= *{ *"\([^"]*\)".*/\1/p' "$manifest" | while read -r program; do
        path="$(dirname "$manifest")/$program"
        [ -x "$path" ] || echo "$path: provider program is not executable (chmod +x)"
    done
done)
if [ -n "$notexec" ]; then
    printf '%s\n' "$notexec"
    status=1
fi

# C helpers that a provider builds at run time: compile them here, so a
# breaking change fails the check instead of silently losing readings.
prefix=${HOMEBREW_PREFIX:-/opt/homebrew}
if [ -n "$(find "$style" -name '*.c')" ]; then
    if [ -r "$prefix/include/libimobiledevice/libimobiledevice.h" ] && xcode-select -p >/dev/null 2>&1; then
        find "$style" -name '*.c' -exec /usr/bin/clang -fsyntax-only -Wall -Wextra -Werror \
            -I"$prefix/include" {} + || status=1
    else
        echo "check: C skipped (needs clang and libimobiledevice in $prefix)"
    fi
fi

# Strings: only with OmniWM's own strings to compare against. python3 is
# probed with xcode-select so a Mac without developer tools gets no prompt.
resources="$app/Contents/Resources/OmniWM_OmniWM.bundle/Contents/Resources"
strings=
if [ -f "$resources/en.lproj/Shell.strings" ]; then
    strings=$resources
elif [ -n "$OMNIWM_STRINGS" ] && [ -f "$OMNIWM_STRINGS" ]; then
    strings=$OMNIWM_STRINGS
fi
if [ -n "$strings" ] && xcode-select -p >/dev/null 2>&1; then
    python3 "$tools/check_strings.py" "$style" "$strings" || status=1
else
    echo "check: strings skipped (needs $app or OMNIWM_STRINGS, and python3)"
fi

# The seconds feed redraws whatever reads it on every timed update, so the
# bar's tiles and pills take the time from os.time() instead (or read
# ctx.data.clock to redraw once a minute). Only lib/calendar.luau, OmniWM's
# copy whose bar widget is OmniWM's own, may read it. Comments do not count.
seconds=$(cd "$style" && grep -rn --include='*.luau' 'ctx[.]data[.]seconds' . \
    | grep -v '^\./lib/calendar[.]luau:' | grep -vE '^[^:]+:[0-9]+:[[:space:]]*--' \
    | grep -vE -- '--.*ctx[.]data[.]seconds')
if [ -n "$seconds" ]; then
    printf '%s\n' "$seconds"
    echo "check: read os.time() or ctx.data.clock instead of ctx.data.seconds (it redraws on every tick)"
    status=1
fi

if ! command -v luau-lsp >/dev/null 2>&1; then
    echo "check: Luau skipped (luau-lsp not installed)"
    exit $status
fi

# luau-lsp exits non-zero for any diagnostic, including ones in OmniWM's own
# default files, so its status cannot tell a crash from a finding. Instead
# every line must be its banner or a diagnostic (with its indented detail);
# anything else, such as a crash or a bad flag, fails the check. $1 is the
# output, $2 a line it must hold.
ran_cleanly() {
    unexpected=$(printf '%s\n' "$1" | grep -v '^\[INFO\]' | grep -vE '^[^ ]+\([0-9]+,[0-9]+\): ' \
        | grep -vE '^([[:space:]]|$)')
    if ! printf '%s\n' "$1" | grep -F "$2" >/dev/null; then
        unexpected="${unexpected:-luau-lsp printed no \"$2\"}"
    fi
    if [ -n "$unexpected" ]; then
        echo "check: luau-lsp did not run cleanly:"
        printf '%s\n' "$unexpected"
        return 1
    fi
}

# A regex alternative of the paths in $1, one per line.
alternatives() { printf '%s\n' "$1" | grep . | sed 's/[.]/[.]/g' | paste -sd '|' -; }

files=$(cd "$style" && find . -name '*.luau' | sed 's|^\./||' | sort)

if [ ! -f "$shell/omniwm.d.luau" ] || [ ! -d "$shell/default" ]; then
    output=$(cd "$style" && printf '%s\n' "$files" | xargs luau-lsp analyze --platform=standard 2>&1)
    ran_cleanly "$output" '[INFO]' || exit 1
    errors=$(printf '%s\n' "$output" | grep 'SyntaxError')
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
ran_cleanly "$output" '[INFO] Loading definitions file' || exit 1

# Report only the style's own files, and not the widget entry points
# (render, popout) that OmniShell calls but nothing in the file does, nor
# writes to the widget globals omniwm.d.luau declares (interval, spanIslands).
report=$(printf '%s\n' "$output" \
    | grep -E "^($(alternatives "$files"))\(" \
    | grep -vE "FunctionUnused: Function '(render|popout|trigger)' is never used" \
    | grep -vE "BuiltinGlobalWrite: Built-in global '(interval|spanIslands)' is overwritten")
if [ -n "$report" ]; then
    printf '%s\n' "$report"
    exit 1
fi

# A style lib named like one of the default style's replaces it for OmniWM's
# own widgets too. Default files that load such a lib (widgets through
# ../lib/<name>, libs through ./<name>) and that the style does not replace
# are checked against the style's copy. Nonstrict mode under the new solver
# lets a missing or changed field through, and strict mode finds hundreds of
# loose spots in OmniWM's own code, so each file is checked in strict mode
# twice, over the style and over the default style alone, and only definite
# errors that the style's libs add are reported: a missing field, a wrong
# argument count, an unknown global or a call to a non-function.
consumers=
if [ -d "$style/lib" ]; then
    names=$(alternatives "$(cd "$style/lib" && find . -maxdepth 1 -name '*.luau' | sed 's|^\./||; s|\.luau$||')")
    if [ -n "$names" ]; then
        consumers=$(cd "$shell/default" && find lib widgets -name '*.luau' \
            -exec grep -lE "require\(\"(\.\./lib|\.)/($names)\"\)" {} + 2>/dev/null | sort \
            | while read -r f; do [ -e "$style/$f" ] || printf '%s\n' "$f"; done)
    fi
fi
if [ -n "$consumers" ]; then
    plain=$(mktemp -d)
    trap 'rm -rf "$tree" "$plain"' EXIT
    cp -R "$shell/default/." "$plain/"
    printf '{"languageMode": "strict"}\n' >"$plain/.strict.luaurc"
    definite="Key '[^']*' not found|Argument count mismatch|Unknown global|Cannot call"
    # $1: the folder to check in. Prints the consumers' definite errors.
    strict() {
        out=$(cd "$1" && printf '%s\n' "$consumers" \
            | xargs luau-lsp analyze --platform=standard --flag:LuauSolverV2=true \
                --base-luaurc="$plain/.strict.luaurc" --definitions=@omniwm="$shell/omniwm.d.luau" 2>&1)
        # Strict messages run over several unindented lines, so only the
        # banner is checked here; the run above already proved luau-lsp sound.
        if ! printf '%s\n' "$out" | grep '^\[INFO\] Loading definitions file' >/dev/null; then
            echo "check: luau-lsp did not run cleanly in strict mode:" >&2
            printf '%s\n' "$out" | tail -5 >&2
            return 1
        fi
        printf '%s\n' "$out" | grep -E "^($(alternatives "$consumers"))\(" | grep -E "$definite" | sort -u
    }
    with_style=$(strict "$tree") || exit 1
    without=$(strict "$plain") || exit 1
    added=$(printf '%s\n' "$with_style" | grep . | grep -vxF -e "$(printf '%s\n' "$without" | grep .)")
    if [ -n "$added" ]; then
        echo "check: OmniWM's own files break against the style's libs:"
        printf '%s\n' "$added"
        exit 1
    fi
fi
count=$(printf '%s\n' "$consumers" | grep -c .)
[ $status -eq 0 ] && echo "check: ok (types and strings checked against $shell, and $count default files against the style's libs)"
exit $status
