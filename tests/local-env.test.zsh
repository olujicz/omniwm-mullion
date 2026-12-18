#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# The justfile reads a git-ignored local.env for local defaults: its APPROVE
# picks just install's approval mode, APPROVE in the environment wins over
# it, --approve or --unattended wins over both, and without any install only
# checks. Run by just test, or: zsh tests/local-env.test.zsh

setopt no_unset pipe_fail
ROOT=${0:A:h:h}
source ${0:A:h}/lib.zsh

WORK=$(mktemp -d)
trap 'rm -rf $WORK' EXIT

if ! command -v just >/dev/null 2>&1; then
    print -r -- "local-env: skipped (just not installed)"
    exit 0
fi

# The command just install would run, with $1 as local.env.
run() {
    local env=$1
    shift
    just --justfile $ROOT/justfile --dotenv-path $env --dry-run install "$@" 2>&1 | tail -n 1
}

print -r -- 'APPROVE=unattended' >$WORK/local.env
: >$WORK/empty.env
check "local.env default" "$(run $WORK/local.env)" "sh tools/install.sh install unattended"
check "environment wins" "$(APPROVE=approve run $WORK/local.env)" "sh tools/install.sh install approve"
check "--approve wins" "$(run $WORK/local.env --approve)" "sh tools/install.sh install approve"
check "--unattended wins" "$(APPROVE=check run $WORK/local.env --unattended)" "sh tools/install.sh install unattended"
check "both flags refused" "$(just --justfile $ROOT/justfile --dry-run install --approve --unattended 2>&1 | grep -c '^error: pass --approve or --unattended, not both')" "1"
check "nothing set: check" "$(unset APPROVE; run $WORK/empty.env)" "sh tools/install.sh install check"
check "unknown flag refused" "$(just --justfile $ROOT/justfile --dry-run install --yes 2>&1 | grep -c 'does not have option')" "1"
check "local.env ignored by git" "$(git -C $ROOT check-ignore -q local.env && echo yes)" "yes"

finish local-env
