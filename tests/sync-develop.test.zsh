#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Tests for tools/sync-develop.sh in scratch repositories with a fake mise:
# it rebases and pushes, and stops without pushing when it should.
# Run: zsh tests/sync-develop.test.zsh

source ${0:A:h}/lib.zsh

# Without the user's git settings.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_EDITOR=true
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
export WORK
mkdir -p $WORK/bin
print -r -- '#!/bin/sh
echo "$PWD: $*" >>"$WORK/ran"
[ ! -f "$WORK/broken" ]' >$WORK/bin/mise
chmod +x $WORK/bin/mise
export PATH=$WORK/bin:/usr/bin:/bin

repo=$WORK/repo dev=$WORK/dev
git init -q --bare $WORK/remote
git init -q -b main $repo
git -C $repo remote add origin $WORK/remote

commit() { # folder, file, text
    print -r -- $3 >>$1/$2
    git -C $1 add -A
    git -C $1 commit -qm "$2: $3"
}
sync() { # the exit code, and whether just ci ran in develop's worktree
    rm -f $WORK/ran
    sh ${1:-$repo}/tools/sync-develop.sh >|$WORK/out 2>&1
    local code=$?
    print -r -- "$code $(cat $WORK/ran 2>/dev/null)"
}
said() { grep -c -- $1 $WORK/out }
remote() { git -C $WORK/remote rev-parse develop }
subjects() { git -C $WORK/remote log --format=%s main..develop }
ci="$dev: exec -- just ci"

mkdir $repo/tools
cp $ROOT/tools/{lib,sync-develop}.sh $repo/tools
commit $repo notes one
git -C $repo branch develop
git -C $repo push -q origin main develop
check "develop not checked out" "$(sync)" "1 "
git -C $repo worktree add -q $dev develop
check "nothing to do" "$(sync)$(said 'already up to date')" "0 1"

commit $dev canary a
git -C $dev push -q origin develop
commit $repo main-only b
check "main not pushed" "$(sync)$(said 'push or pull main first')" "1 1"
git -C $repo push -q origin main
print -r -- x >$dev/loose
check "uncommitted changes" "$(sync)$(said 'uncommitted changes')" "1 1"
rm $dev/loose

before=$(remote)
touch $WORK/broken
check "failing ci" "$(sync)" "1 $ci"
check "failing ci: not pushed" "$(remote)" "$before"
rm $WORK/broken
check "run again after it" "$(sync)" "0 $ci"
check "pushed: main plus the canary commit" "$(subjects)" "canary: a"

# Another clone's commit on develop: fetched when develop has nothing new,
# and never overwritten when it has.
git clone -q -b develop $WORK/remote $WORK/other
commit $WORK/other theirs c
git -C $WORK/other push -q origin develop
commit $repo main-only d
git -C $repo push -q origin main
check "behind: run from develop's worktree" "$(sync $dev)" "0 $ci"
check "behind: kept" "$(subjects)" $'theirs: c\ncanary: a'
git -C $WORK/other fetch -q
git -C $WORK/other reset -q --hard origin/develop
commit $WORK/other theirs e
git -C $WORK/other push -q origin develop
commit $dev canary f
before=$(remote)
check "diverged" "$(sync)$(said 'has commits that develop')" "1 1"
check "diverged: not pushed" "$(remote)" "$before"
git -C $dev pull -q --rebase origin develop

commit $dev notes canary
commit $repo notes stable
git -C $repo push -q origin main
before=$(remote)
check "conflict" "$(sync)$(said 'the rebase stopped')" "1 1"
check "conflict: not pushed" "$(remote)" "$before"
check "conflict: unfinished" "$(sync)$(said 'a rebase there is unfinished')" "1 1"
print -rl -- one stable canary >|$dev/notes
git -C $dev add notes
git -C $dev rebase --continue >/dev/null 2>&1
check "conflict fixed" "$(sync)" "0 $ci"
check "conflict fixed: pushed" "$(subjects | head -n 1)" "notes: canary"

finish sync-develop
