#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Tests for tools/switch.sh: which copy it reports, and how community puts
# Community's copy back. Installing a branch runs just install, which just
# test covers on its own. Run: zsh tests/switch.test.zsh

source ${0:A:h}/lib.zsh

# A fake OmniWM whose active style is in $WORK/profile; it logs each call.
export WORK
mkdir $WORK/bin
print -r -- '#!/bin/sh
echo "$*" >>"$WORK/calls"
case "$1 $2" in
"query shell-widgets") printf "{\"result\":{\"payload\":{\"profile\":\"%s\"}}}\n" "$(cat "$WORK/profile")" ;;
"shell profile") echo "$3" >"$WORK/profile" ;;
esac' >$WORK/bin/omniwmctl
chmod +x $WORK/bin/omniwmctl
export HOME=$WORK/home PATH=$WORK/bin:/usr/bin:/bin
shelld=$HOME/.config/omniwm/shell
dest=$shelld/mullion

switch() { sh $ROOT/tools/switch.sh "$@" 2>&1 }
style() { # folder version
    mkdir -p $1
    print -r -- $'return {\n    version = "'$2$'",\n}' >$1/style.luau
}
reset() { rm -rf $HOME $WORK/calls; mkdir -p $shelld/.backups; print mullion >$WORK/profile }

reset
check "nothing installed" "$(switch status)" "switch: Mullion is not installed"

style $dest 0.6.1
print -r -- '{}' >$dest/.omniwm-style.json
check "community" "$(switch)" "switch: installed: community, version 0.6.1"
check "community already" "$(switch community | head -n 1)" "switch: Community's version is already installed"

rm $dest/.omniwm-style.json
print -r -- $'branch=develop\ncommit=854c953' >$dest/.mullion-source
check "a branch" "$(switch)" "switch: installed: develop, version 0.6.1, commit 854c953"
# A copy made by hand, without .mullion-source: said so, not a sed error.
mv $dest/.mullion-source $WORK/source
check "a hand-made copy" "$(switch; print $?)" $'switch: installed: unknown, version 0.6.1\n0'
# An empty one, or one without branch=, is no more than that.
: >$dest/.mullion-source
check "an empty source" "$(switch)" "switch: installed: unknown, version 0.6.1"
print -r -- 'commit=854c953' >$dest/.mullion-source
check "a source without branch" "$(switch)" "switch: installed: unknown, version 0.6.1, commit 854c953"
mv $WORK/source $dest/.mullion-source
check "an unknown branch" "$(switch nosuch; print $?)" $'switch: no branch nosuch in '$ROOT$'\n1'

# community: the local copy goes, the newest Community backup comes back,
# and OmniWM returns to Mullion.
style $shelld/.backups/community-mullion-2026-12-01-000000 0.5.0
style $shelld/.backups/community-mullion-2026-12-02-000000 0.6.0
print -r -- '{}' >$shelld/.backups/community-mullion-2026-12-02-000000/.omniwm-style.json
switch community >/dev/null
check "community: put back" "$(switch)" "switch: installed: community, version 0.6.0"
check "community: older backup kept" "$(print $shelld/.backups/community-mullion-*(N:t))" "community-mullion-2026-12-01-000000"
check "community: local copy backed up" "$(print $shelld/.backups/dev-mullion-*(N/) | wc -w | tr -d ' ')" "1"
check "community: Mullion again" "$(cat $WORK/profile)" "mullion"

# Backups made within one second: -10 is newer than -9.
reset
style $dest 0.6.1
style $shelld/.backups/community-mullion-2026-12-02-000000-9 0.6.0
style $shelld/.backups/community-mullion-2026-12-02-000000-10 0.6.2
switch community >/dev/null
check "community: newest suffix" "$(sed -n 's/.*version = "\(.*\)".*/\1/p' $dest/style.luau)" "0.6.2"

# Without a backup it opens OmniWM's Settings, for Community's install.
reset
style $dest 0.6.1
check "no backup: says so" "$(switch community | grep -c 'install Mullion in OmniWM')" "1"
check "no backup: opens Settings" "$(grep -c 'command open-settings' $WORK/calls)" "1"
check "no backup: nothing installed" "$(switch)" "switch: Mullion is not installed"

# A branch whose install fails (no just on PATH here) puts Community's copy
# back. A scratch repository, so no worktree is added to this one.
reset
style $dest 0.6.1
print -r -- '{}' >$dest/.omniwm-style.json
repo=$WORK/repo
mkdir -p $repo/tools
cp $ROOT/tools/switch.sh $ROOT/tools/lib.sh $repo/tools/
git -C $repo init -q -b main
git -C $repo add tools
git -C $repo -c user.name=test -c user.email=test@example.invalid commit -qm test
sh $repo/tools/switch.sh main >/dev/null 2>&1
check "failed install: exit" "$?" "127"
check "failed install: Community back" "$(switch)" "switch: installed: community, version 0.6.1"
check "failed install: no backup left" "$(print $shelld/.backups/community-mullion-*(N))" ""

# One that fails after copying part of the branch: that copy goes to the
# backups, and Community's comes back all the same.
print -r -- '#!/bin/sh
mkdir -p "$HOME/.config/omniwm/shell/mullion" && echo half >"$HOME/.config/omniwm/shell/mullion/style.luau"
exit 3' >$WORK/bin/just
chmod +x $WORK/bin/just
sh $repo/tools/switch.sh main >/dev/null 2>&1
check "half install: exit" "$?" "3"
check "half install: Community back" "$(switch)" "switch: installed: community, version 0.6.1"
check "half install: kept aside" "$(cat $shelld/.backups/failed-mullion-*/style.luau)" "half"
rm $WORK/bin/just

finish switch
