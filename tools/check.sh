#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Checks a style folder, or a folder of Flex recipes, and type-checks the Luau
# files of further folders such as tests/ (CONTRIBUTING.md, Tools and checks).
style=$(cd "${1:?usage: check.sh <style folder> [tests folder...]}" && pwd) || exit 1
shift
for folder in "$@"; do
    [ -d "$folder" ] || { echo "check: $folder is not a folder" >&2; exit 1; }
done
shell=${OMNIWM_SHELL:-$HOME/.config/omniwm/shell}
status=0

# find fails when the check fails for any of them; paths may hold spaces.
# shellcheck disable=SC2016 # $f and $s belong to the inner sh
find "$style" -name '*.zsh' -exec sh -c 's=0; for f; do zsh -n "$f" || s=1; done; exit $s' sh {} + || status=1

# OmniShell runs a provider's command directly, so it must be executable.
# The program is the first string after "command = {", on that line or a
# later one. A manifest with a provider table but no program found fails, so
# a layout this cannot read does not pass unchecked.
notexec=$(find "$style" -name 'component.manifest.luau' | while read -r manifest; do
    programs=$(awk '
        want || /command[ \t]*=[ \t]*\{/ {
            s = $0
            if (!want) sub(/.*command[ \t]*=[ \t]*\{/, "", s)
            if (match(s, /"[^"]*"/)) { print substr(s, RSTART + 1, RLENGTH - 2); want = 0 }
            else want = 1
        }' "$manifest")
    if [ -z "$programs" ]; then
        if grep -qE '^[[:space:]]*provider[[:space:]]*=[[:space:]]*\{' "$manifest"; then
            echo "$manifest: provider has no command program that this check can read"
        fi
        continue
    fi
    printf '%s\n' "$programs" | while read -r program; do
        path="$(dirname "$manifest")/$program"
        [ -x "$path" ] || echo "$path: provider program is not executable (chmod +x)"
    done
done)
if [ -n "$notexec" ]; then
    printf '%s\n' "$notexec"
    status=1
fi

# A widget that ships OmniWM's Default widget unchanged (only to give it
# options of its own) says so in its header, the comment lines it starts
# with. Below that header it must stay OmniWM's file, so a fix OmniWM makes
# there is not lost to a stale copy. Skipped without OmniWM's copy.
body() { awk 'body || !/^--/ { body = 1; print }' "$1"; }
for widget in "$style"/widgets/*/init.luau; do
    [ -f "$widget" ] && [ -d "$shell/default/widgets" ] || continue
    awk '!/^--/ { exit } { print }' "$widget" | grep -q "widget, unchanged" || continue
    name=$(basename "$(dirname "$widget")")
    upstream="$shell/default/widgets/$name/init.luau"
    if [ ! -f "$upstream" ]; then
        echo "check: widgets/$name comparison skipped ($upstream not found)"
        continue
    fi
    if [ "$(body "$upstream")" != "$(body "$widget")" ]; then
        if own=$(mktemp) && body "$widget" >"$own"; then
            body "$upstream" | diff -u --label "$upstream" --label "$widget" - "$own"
        fi
        rm -f "$own"
        echo "check: widgets/$name says it is OmniWM's widget unchanged, but differs from it below its header"
        status=1
    fi
done

# OmniWM loads a widget with every Luau file of its own folder and of every
# lib folder (the style's, the shell folder's and the default style's, one
# per name), and refuses one with more than 64: each lib file added counts
# against every widget. The widget's own settings.luau, style.luau and
# component.manifest.luau are metadata and do not count (OmniWM's
# ShellWidgetSourceLoader.isMetadata). Counted without the shell folder's
# own lib, which only a user adds to. Skipped without OmniWM's default style.
if [ -d "$shell/default/lib" ] && [ -d "$style/lib" ]; then
    libs=$(( $( { (cd "$style/lib" && find . -name '*.luau'); (cd "$shell/default/lib" && find . -name '*.luau'); } | sort -u | wc -l) ))
    for folder in "$style"/widgets/*/; do
        [ -f "$folder/init.luau" ] || continue
        own=$(( $(cd "$folder" && find . -name '*.luau' ! -path ./settings.luau ! -path ./component.manifest.luau ! -path ./style.luau | wc -l) ))
        if [ $((libs + own)) -gt 64 ]; then
            echo "check: widgets/$(basename "$folder") loads $((libs + own)) Luau files ($libs from lib); OmniWM refuses more than 64"
            status=1
        fi
    done
fi

tests_checked=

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

# omniwm.after and omniwm.store.set return nil and an error when OmniWM
# refuses them, which is easy to miss. lib/mullion/service.luau handles that,
# so only it may use them. Comments do not count.
if [ -f "$style/lib/mullion/service.luau" ]; then
    direct=$(cd "$style" && grep -rnE --include='*.luau' 'omniwm[.](after|store[.]set)' . \
        | grep -v '^\./lib/mullion/service[.]luau:' | sed 's/--.*//' \
        | grep -E 'omniwm[.](after|store[.]set)')
    if [ -n "$direct" ]; then
        printf '%s\n' "$direct"
        echo "check: use after, rearm or save from lib/mullion/service.luau, which log when OmniWM refuses"
        status=1
    fi
fi

# lib/look.luau's table comes through OmniWM's untyped skin.luau, and the
# tests' fake look answers to any name, so neither catches a misspelled
# look.<name> (L.<name> in the libs look.luau loads): each must be set in one
# of the files that build the table. Comments do not count.
skin=$shell/default/lib/skin.luau
if [ -f "$style/lib/look.luau" ] && [ -f "$skin" ]; then
    known=$(cat "$style/lib/look.luau" "$style/lib/mullion/palette.luau" "$skin" 2>/dev/null | sed 's/--.*//' \
        | grep -oE '[A-Za-z_]+[[:space:]]*=([^=]|$)' | sed 's/[[:space:]]*=.*//' | sort -u | tr '\n' ' ')
    unknown=$(find "$style" -name '*.luau' -exec awk '
        {
            line = $0
            gsub(/"[^"]*"/, "\"\"", line)
            sub(/--.*/, "", line)
            while (match(line, /(^|[^A-Za-z0-9_."])(look|L)[.][A-Za-z_]+/)) {
                name = substr(line, RSTART, RLENGTH); sub(/^.*[.]/, "", name)
                print name "\t" FILENAME ":" FNR
                line = substr(line, RSTART + RLENGTH)
            }
        }' {} + | awk -F '\t' -v known="$known" '
        BEGIN { n = split(known, names, " "); for (i = 1; i <= n; i++) has[names[i]] = 1 }
        !($1 in has) { print $2 ": look." $1 " is not defined" }')
    if [ -n "$unknown" ]; then
        printf '%s\n' "$unknown"
        status=1
    fi
fi

if ! command -v luau-lsp >/dev/null 2>&1; then
    echo "check: Luau skipped (luau-lsp not installed)"
    exit $status
fi

# A diagnostic starts with its file(line,column). Its message can run over
# further lines, indented or (in strict mode) not; prints the output with
# those lines joined to the diagnostic they belong to, one line each, so a
# report shows every diagnostic whole and under its file and line. A notice
# or an empty line ends a diagnostic.
joined() {
    printf '%s\n' "$1" | awk '
        /^[^ ]+\([0-9]+,[0-9]+\): / { if (d != "") print d; d = $0; next }
        /^\[(INFO|WARN)\]/ || /^$/ { if (d != "") print d; d = ""; print; next }
        d != "" { sub(/^[[:space:]]+/, ""); d = d " " $0; next }
        { print }
        END { if (d != "") print d }'
}

# luau-lsp exits non-zero for any diagnostic, including ones in OmniWM's own
# default files, so its status cannot tell a crash from a finding. Instead
# every line must be its banner, a notice (such as "[WARN] No definitions
# file provided by client" without OmniWM's) or a diagnostic (with its
# indented detail, or the further lines of a strict message, see joined);
# anything else, such as a crash or a bad flag, fails the check. $1 is the
# output, $2 a line it must hold.
ran_cleanly() {
    unexpected=$(joined "$1" | grep -vE '^\[(INFO|WARN)\]' | grep -vE '^[^ ]+\([0-9]+,[0-9]+\): ' \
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

# Runs luau-lsp with the arguments after $1, and kills it after $1 seconds
# with the line below. In perl, because macOS has no timeout command
# (PERL_BADLANG=0 keeps it quiet about an unknown locale).
hung="luau-lsp hung"
# shellcheck disable=SC2016 # perl's variables, not the shell's
limited='
    my $limit = shift;
    my $pid = fork // die "fork: $!\n";
    if (!$pid) { exec "luau-lsp", @ARGV or die "luau-lsp: $!\n" }
    $SIG{ALRM} = sub { kill "KILL", $pid; print "\nluau-lsp hung\n"; exit 124 };
    alarm $limit;
    waitpid $pid, 0;
    if (my $signal = $? & 127) { print "\nluau-lsp ended by signal $signal\n"; exit 128 + $signal }
    exit $? >> 8;
'

# luau-lsp analyze, run in folder $1 on the files listed in $2 (one per
# line), with the further flags given; its output, errors included.
#
# luau-lsp 1.70.1 on Linux loops forever in some folders, depending only on
# their path, which mktemp makes up. So a run that hangs is stopped after
# LSP_TIMEOUT seconds, and one in the checker's temporary folder tried again
# in a copy with another name, 5 times in all. Then it prints only that it
# hung, which fails the check.
analyze() {
    in=$1 list=$2 try=1
    shift 2
    while :; do
        analyzed=$(cd "$in" && printf '%s\n' "$list" \
            | PERL_BADLANG=0 xargs perl -e "$limited" "${LSP_TIMEOUT:-60}" analyze --platform=standard "$@" 2>&1)
        case $analyzed in
            *"$hung"*) ;;
            *) break ;;
        esac
        analyzed="$hung in $in"
        case $in in
            "${work:-none}"/*) [ $try -lt 5 ] || break ;;
            *) break ;;
        esac
        try=$((try + 1))
        echo "check: $analyzed, trying another folder" >&2
        next=$(mktemp -d "$work/again.XXXXXX") || break
        cp -R "$in/." "$next/" || break
        in=$next
    done
    printf '%s\n' "$analyzed"
}

# The diagnostics in luau-lsp output $1 for the files listed in $2.
own_report() { joined "$1" | grep -E "^($(alternatives "$2"))\("; }

# The checker's copies and its strict settings go in one temporary folder,
# made only by the passes that need it (the syntax-only one does not);
# without one it must not go on (an empty path would copy into /).
make_work() {
    if ! work=$(mktemp -d) || [ -z "$work" ] || [ ! -d "$work" ]; then
        echo "check: could not make a temporary folder" >&2
        exit 1
    fi
    trap 'rm -rf "$work"' EXIT
    strictrc=$work/strict.luaurc
    if ! printf '{"languageMode": "strict"}\n' >"$strictrc"; then
        echo "check: could not write $strictrc" >&2
        exit 1
    fi
}

# Without OmniWM's definitions only the syntax can be checked: prints any
# syntax error and exits on it.
syntax_only() {
    output=$(analyze "$style" "$files")
    ran_cleanly "$output" '[' || exit 1
    errors=$(printf '%s\n' "$output" | grep 'SyntaxError')
    if [ -n "$errors" ]; then
        printf '%s\n' "$errors"
        exit 1
    fi
}

# Type-checks each further folder (the arguments) from its parent, so its
# requires (such as ../styles/mullion/lib/...) resolve. The tests run in the
# luau CLI, not in OmniShell, and stand in for the omniwm global themselves,
# so they are checked without OmniWM's definitions, under the default solver
# (nonstrict mode under the new one lets type mismatches through). Prints
# the folders' own diagnostics and fails on any.
check_tests() {
    for folder in "$@"; do
        folder=$(cd "$folder" && pwd) || return 1
        parent=$(dirname "$folder")
        test_files=$(cd "$parent" && find "$(basename "$folder")" -name '*.luau' | sort)
        [ -n "$test_files" ] || continue
        test_output=$(analyze "$parent" "$test_files")
        ran_cleanly "$test_output" '[' || return 1
        test_report=$(own_report "$test_output" "$test_files")
        if [ -n "$test_report" ]; then
            printf '%s\n' "$test_report"
            return 1
        fi
        tests_checked=", tests type-checked"
    done
}

# Flex recipes run in OmniWM's config VM, not in OmniShell: their API is
# omniwm-config.d.luau, and nonstrict mode under the new solver lets type
# mismatches and unknown omniwm fields through, so they are checked in
# strict mode. Every diagnostic in a recipe fails the check.
config=${OMNIWM_CONFIG_DEFINITIONS:-$(dirname "$shell")/omniwm-config.d.luau}
if [ ! -f "$style/style.luau" ] \
    && grep -lE '^[[:space:]]*kind[[:space:]]*=[[:space:]]*"flex"' "$style"/*/package.luau >/dev/null 2>&1; then
    if [ ! -f "$config" ]; then
        syntax_only
        [ $status -eq 0 ] && echo "check: ok (Flex recipes, Luau syntax only: $config not found)"
        exit $status
    fi
    make_work
    output=$(analyze "$style" "$files" --flag:LuauSolverV2=true \
        --base-luaurc="$strictrc" --definitions=@omniwm="$config")
    ran_cleanly "$output" '[INFO] Loading definitions file' || exit 1
    report=$(own_report "$output" "$files")
    if [ -n "$report" ]; then
        printf '%s\n' "$report"
        exit 1
    fi
    check_tests "$@" || exit 1
    [ $status -eq 0 ] && echo "check: ok (Flex recipes type-checked in strict mode against $config$tests_checked)"
    exit $status
fi

if [ ! -f "$shell/omniwm.d.luau" ] || [ ! -d "$shell/default" ]; then
    syntax_only
    check_tests "$@" || exit 1
    [ $status -eq 0 ] && echo "check: ok (Luau syntax only$tests_checked: OmniWM's default style not found in $shell)"
    exit $status
fi

# The checker works on a copy; with a copy that failed, it must not go on.
make_work
tree=$work/tree
if ! mkdir "$tree" || ! cp -R "$shell/default/." "$tree/" || ! cp -R "$style/." "$tree/"; then
    echo "check: could not copy the style over OmniWM's default style" >&2
    exit 1
fi
# Components require ../lib/... from widgets/<name>/; OmniShell resolves that
# to the style's lib/, so mirror it for the checker.
[ -e "$tree/widgets/lib" ] || ln -s ../lib "$tree/widgets/lib"

output=$(analyze "$tree" "$files" --flag:LuauSolverV2=true --definitions=@omniwm="$shell/omniwm.d.luau")
ran_cleanly "$output" '[INFO] Loading definitions file' || exit 1

# Report only the style's own files, and not the widget entry points
# (render, popout) that OmniShell calls but nothing in the file does, nor
# writes to the widget globals omniwm.d.luau declares (interval, spanIslands).
report=$(own_report "$output" "$files" \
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
    plain=$work/plain
    if ! mkdir "$plain" || ! cp -R "$shell/default/." "$plain/"; then
        echo "check: could not copy OmniWM's default style" >&2
        exit 1
    fi
    definite="Key '[^']*' not found|Argument count mismatch|Unknown global|Cannot call"
    # $1: the folder to check in. Prints the consumers' definite errors.
    strict() {
        out=$(analyze "$1" "$consumers" --flag:LuauSolverV2=true \
            --base-luaurc="$strictrc" --definitions=@omniwm="$shell/omniwm.d.luau")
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
check_tests "$@" || exit 1
if [ -n "$tests_checked" ]; then
    checked="types and tests"
else
    checked="types"
fi
count=$(printf '%s\n' "$consumers" | grep -c .)
[ $status -eq 0 ] && echo "check: ok ($checked checked against $shell, and $count default files against the style's libs)"
exit $status
