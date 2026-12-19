#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# OmniWM loads every Luau file of the style's lib/ into each widget that
# runs on it, the widgets of other packages too, and refuses a widget with
# more than 64 files (ShellWidgetSourceLoader.moduleLimit). With 47 files,
# the Community widget brew (5 files) failed with a warning triangle in the
# bar. Keep lib/ at or under LIMIT: fold a new module into an existing one.
# Run: zsh tests/lib-budget.test.zsh

setopt no_unset pipe_fail extended_glob
STYLE=${0:A:h:h}/styles/mullion
source ${0:A:h}/lib.zsh

LIMIT=46
count=$(print -l $STYLE/lib/**/*.luau(.N) | wc -l | tr -d ' ')
(( count <= LIMIT )) || check "lib files" "$count" "at most $LIMIT"
finish lib-budget
