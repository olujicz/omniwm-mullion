#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# The oldest OmniWM Mullion supports is minOmniWM in style.luau. The pages
# that name it, and the first OmniWM build CI checks against, name the same
# release. docs/known-issues.md is left out: it names the release its bugs
# were last seen in, which may be newer.
# Run: zsh tests/omniwm-version.test.zsh

source ${0:A:h}/lib.zsh

min=$(sed -n -E 's/^ *minOmniWM = "([0-9.]+)",$/\1/p' $STYLE/style.luau)
[[ -n $min ]] || fail "no minOmniWM in style.luau"

names() { # file pattern count: the pattern's one group is min, each of count times
    local found=$(sed -n -E "s/.*$2.*/\\1/p" $ROOT/$1 | tr '\n' ' ')
    check "$1: /$2/" "$found" "$(repeat $3 print -n -- "$min ")"
}

V='([0-9]+\.[0-9]+\.[0-9]+)'
names README.md "\*\*OmniWM $V\*\* or later" 1
names CONTRIBUTING.md "That is $V, the oldest release" 1
names CONTRIBUTING.md "Mullion needs $V or later" 1
names docs/ai-setup.md "needs OmniWM $V or later" 1
names site/src/content/docs/index.mdx "OmniWM $V\+" 2
check "check.yml: first OmniWM build" \
    "$(sed -n -E "s/^ *- name: v$V$/\1/p" $ROOT/.github/workflows/check.yml | head -n 1)" "$min"

finish omniwm-version
