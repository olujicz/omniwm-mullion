#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Tests for tools/install.sh in a scratch home: it refuses a copy from
# OmniWM's gallery and an unknown mode, records the source branch, keeps the
# newest five backups and moves the style away on uninstall.
# Run by just test, or: zsh tests/install.test.zsh

source ${0:A:h}/lib.zsh

# No omniwmctl on PATH, so heal.sh and uninstall leave OmniWM alone.
export HOME=$WORK/home PATH=/usr/bin:/bin:/usr/sbin:/sbin
dest=$HOME/.config/omniwm/shell/mullion
backups=$HOME/.config/omniwm/shell/.backups

install() { sh $ROOT/tools/install.sh "$@" 2>&1 }

check "unknown mode refused" "$(install install yes; print $?)" $'usage: install.sh install [check|approve|unattended] | uninstall\n2'
check "unknown task refused" "$(install nope >/dev/null; print $?)" "2"

SOURCE_BRANCH=feature/x install install >/dev/null
check "installed" "$([[ -f $dest/style.luau ]] && echo yes)" "yes"
check "source branch" "$(sed -n 's/^branch=//p' $dest/.mullion-source)" "feature/x"
check "previews left out" "$([[ -e $dest/previews ]] || echo no)" "no"

# Seven older backups: the newest five are kept, gallery ones never pruned.
for d in 01 02 03 04 05 06 07; do mkdir -p $backups/dev-mullion-2026-01-$d-000000; done
mkdir -p $backups/mullion-2026-01-01-000000
install install >/dev/null
check "five backups kept" "$(print $backups/dev-mullion-*(N/) | wc -w | tr -d ' ')" "5"
check "oldest pruned" "$([[ -e $backups/dev-mullion-2026-01-03-000000 ]] || echo gone)" "gone"
check "gallery backup kept" "$([[ -d $backups/mullion-2026-01-01-000000 ]] && echo yes)" "yes"

# A setting approve.sh cannot use stops the install before any file is
# copied or backup pruned.
for d in 01 02 03; do mkdir -p $backups/dev-mullion-2025-01-$d-000000; done
before=$(print $backups/dev-mullion-*(N/))
rm -rf $dest
check "bad setting: refused" "$(OMNIWM_SETTINGS= install install; print $?)" $'approve: OMNIWM_SETTINGS is set but empty\n2'
check "bad setting: nothing copied" "$([[ -e $dest ]] || echo none)" "none"
check "bad setting: nothing pruned" "$(print $backups/dev-mullion-*(N/))" "$before"
install install >/dev/null

print -r -- '{}' >$dest/.omniwm-style.json
check "gallery copy refused" "$(install install | grep -c "installed from OmniWM's gallery")" "1"
rm $dest/.omniwm-style.json

# Backups made within the same second never land inside each other.
install install >/dev/null
install uninstall >/dev/null
check "same second: no nesting" "$(print $backups/dev-mullion-*/mullion(N/) | wc -w | tr -d ' ')" "0"
check "uninstalled" "$([[ -e $dest ]] || echo gone)" "gone"
check "moved to backups" "$(print $backups/dev-mullion-*(N/) | wc -w | tr -d ' ')" "6"

# A fake OmniWM showing Mullion: uninstall switches it to the default style
# first, and moves nothing when that switch fails.
mkdir -p $WORK/bin
print -r -- '#!/bin/sh
case "$1 $2" in
"query shell-widgets") echo "{\"result\":{\"payload\":{\"profile\":\"mullion\"}}}" ;;
"shell profile") exit 1 ;;
esac' >$WORK/bin/omniwmctl
chmod +x $WORK/bin/omniwmctl
install install >/dev/null
check "switch fails: refused" "$(PATH=$WORK/bin:$PATH install uninstall; print $?)" \
    $'uninstall: could not switch OmniWM to the default style; '$dest$' left in place\n1'
check "switch fails: left in place" "$([[ -f $dest/style.luau ]] && echo yes)" "yes"

# An OmniWM that never answers may be showing Mullion: nothing moves.
print -r -- '#!/bin/sh
exec sleep 30' >$WORK/bin/omniwmctl
check "no answer: refused" "$(CTL_TENTHS=2 PATH=$WORK/bin:$PATH install uninstall; print $?)" \
    $'uninstall: OmniWM did not answer; '$dest$' left in place\n1'
check "no answer: left in place" "$([[ -f $dest/style.luau ]] && echo yes)" "yes"
# One that is not running answers at once with an error: the style moves.
print -r -- '#!/bin/sh
exit 1' >$WORK/bin/omniwmctl
PATH=$WORK/bin:$PATH install uninstall >/dev/null
check "not running: uninstalled" "$([[ -e $dest ]] || echo gone)" "gone"

finish install
