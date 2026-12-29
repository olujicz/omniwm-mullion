#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Tests for tools/pre-push.sh, through real pushes from a scratch repository
# with a fake mise: which task runs, and when the push is refused.
# Run: zsh tests/pre-push.test.zsh

source ${0:A:h}/lib.zsh

# Without the user's git settings.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
export WORK
mkdir -p $WORK/bin
print -r -- '#!/bin/sh
echo "$*${GIT_DIR:+ with GIT_DIR}" >>"$WORK/ran"
[ ! -f "$WORK/broken" ]' >$WORK/bin/mise
chmod +x $WORK/bin/mise
export PATH=$WORK/bin:/usr/bin:/bin

git init -q --bare $WORK/remote
git init -q -b main $WORK/repo
cd $WORK/repo
mkdir -p .git/hooks
install -m 755 $ROOT/tools/pre-push.sh .git/hooks/pre-push
git remote add origin $WORK/remote
mkdir -p styles/m flex/r

commit() { # style version, recipe version
    print -r -- "    version = \"$1\"," >|styles/m/style.luau
    print -r -- "    version = \"$2\"," >|flex/r/package.luau
    print -r -- x >>notes
    git add -A
    git commit -qm "$1 $2"
}
push() { # git push's arguments: what ran, then the exit code
    : >|$WORK/ran
    git push -q origin "$@" >|$WORK/out 2>&1
    local code=$?
    print -r -- "$(<$WORK/ran)|$code"
}

commit 1.0.0 1.0.0
check "new branch" "$(push main)" "exec -- just check|0"
commit 1.0.0 1.0.0
check "same versions" "$(push main)" "exec -- just check|0"
commit 1.1.0 1.0.0
check "new style version" "$(push main)" "exec -- just ci|0"
commit 1.1.0 1.0.1
check "new recipe version" "$(push main)" "exec -- just ci|0"

commit 1.1.0 1.0.1
touch $WORK/broken
check "failing check refuses" "$(push main)" "exec -- just check|1"
rm $WORK/broken

print -r -- y >>notes
check "uncommitted changes: still checked" "$(push main)" "exec -- just check|0"
check "uncommitted changes: said" "$(grep -c 'checking main with your uncommitted changes' $WORK/out)" "1"
git checkout -q notes
commit 1.2.0 1.0.1
print -r -- y >>notes
check "uncommitted changes: no release" "$(push main)" "|1"
git checkout -q notes
git switch -q -c other HEAD~1
check "release not checked out" "$(push main)" "|1"

git switch -q main
check "another branch: not checked" "$(push other)" "|0"
check "another branch: said" "$(grep -c 'other not checked' $WORK/out)" "1"

check "tag" "$(git tag v1; push v1)" "|0"
check "deleted branch" "$(push :other)" "|0"

finish pre-push
