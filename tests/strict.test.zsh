#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Every Luau file in the style starts with --!strict, so a misspelled field or
# a missing nil check is a type error. The files below came before this rule.
# The list only shrinks: make a new file strict rather than adding it, and
# remove an entry once its file is strict or gone.
# A lint of the Luau source, not a behaviour test. Run by just test, or:
# zsh tests/strict.test.zsh

source ${0:A:h}/lib.zsh

NOT_YET=(
    # OmniWM's files, which stay as OmniWM writes them.
    lib/audio.luau
    lib/calendar.luau
    # Mullion's.
    lib/look.luau
    lib/mullion/airpods.luau
    lib/mullion/control-center.luau
    lib/mullion/controls-ui.luau
    lib/mullion/dimmerly.luau
    lib/mullion/media-panel.luau
    lib/mullion/palette.luau
    lib/mullion/pills.luau
    lib/mullion/stats-detail.luau
    lib/mullion/stats-model.luau
    lib/mullion/system-stats.luau
    lib/mullion/workspace-badges.luau
    lib/mullion/workspace-capsule.luau
    lib/mullion/workspace-duo.luau
    lib/mullion/workspace-hooks.luau
    lib/mullion/workspace-marks.luau
    lib/mullion/workspace-overflow.luau
    lib/mullion/workspace-render.luau
    lib/mullion/workspaces.luau
    lib/notification-style.luau
    widgets/clock/init.luau
    widgets/control-center/init.luau
    widgets/system-stats/init.luau
)

cd $STYLE
found=()
for file in **/*.luau; do
    [[ $(head -n 1 $file) == --!strict ]] || found+=($file)
done
for file in ${found:|NOT_YET}; do fail "$file: start it with --!strict"; done
for file in ${NOT_YET:|found}; do fail "$file is strict or gone: remove it from NOT_YET"; done

finish strict
