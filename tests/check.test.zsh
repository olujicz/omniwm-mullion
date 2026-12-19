#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Tests for tools/check.sh's count of the Luau files OmniWM loads with a
# widget: its settings.luau, style.luau and component.manifest.luau are
# metadata and do not count, as in OmniWM's ShellWidgetSourceLoader.
# Run: zsh tests/check.test.zsh

setopt no_unset pipe_fail
ROOT=${0:A:h:h}
WORK=$(mktemp -d -t mullion-test) || exit 1
trap 'rm -rf $WORK' EXIT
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

finish check
