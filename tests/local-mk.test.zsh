#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# The Makefile reads a git-ignored local.mk for local defaults: its
# APPROVE picks make install's approval mode, a command-line APPROVE still
# wins, and without one install only checks. Run by make test, or:
# zsh tests/local-mk.test.zsh

setopt no_unset pipe_fail
ROOT=${0:A:h:h}
source ${0:A:h}/lib.zsh

WORK=$(mktemp -d)
trap 'rm -rf $WORK' EXIT

# APPROVE_MODE as the Makefile works it out, with $1 as local.mk.
mode() {
    local mk=$1
    shift
    print -r -- 'show-mode: ; @echo $(APPROVE_MODE)' >$WORK/show.mk
    make -s -C $ROOT -f Makefile -f $WORK/show.mk LOCAL_MK=$mk "$@" show-mode 2>&1
}

print -r -- 'APPROVE ?= unattended' >$WORK/local.mk
check "local.mk default" "$(mode $WORK/local.mk)" "unattended"
check "command line wins" "$(mode $WORK/local.mk APPROVE=1)" "approve"
check "no local.mk: check" "$(mode $WORK/missing.mk)" "check"
check "local.mk ignored by git" "$(git -C $ROOT check-ignore -q local.mk && echo yes)" "yes"

finish local-mk
