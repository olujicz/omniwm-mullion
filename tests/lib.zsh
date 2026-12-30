# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Shared by the zsh tests: source it first, call check for each assertion
# (or fail for one of your own), and finish <name> at the end (exits 1 if any
# check failed). It sets the options every test runs with, ROOT, STYLE,
# HELPER_DIR, and WORK: a scratch folder removed on exit.

setopt no_unset pipe_fail

ROOT=${0:A:h:h}
STYLE=$ROOT/styles/mullion
HELPER_DIR=$STYLE/widgets/mullion-helper
# By its real path (/private/var/…): the tools under test resolve theirs.
WORK=$(mktemp -d -t mullion-test) || exit 1
WORK=${WORK:A}
trap 'rm -rf $WORK' EXIT

failures=0

fail() { # message
    (( failures++ ))
    print -r -- "FAIL $*"
}

check() { # name got want
    [[ $2 == "$3" ]] || fail "$1: got [$2], want [$3]"
}

finish() { # name
    if (( failures )); then
        print -r -- "$1: $failures failed"
        exit 1
    fi
    print -r -- "$1: ok"
}

sha() { # file: its SHA-256
    shasum -a 256 $1 | cut -d ' ' -f 1
}

fake_ctl() { # log: an omniwmctl stand-in at $WORK/omniwmctl that appends each call's arguments to log
    print -r -- '#!/bin/sh
printf "%s\n" "$*" >> '${(qq)1} >|$WORK/omniwmctl
    chmod +x $WORK/omniwmctl
}
