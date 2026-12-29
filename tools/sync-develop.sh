#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Rebases develop onto main, runs just ci on the result and pushes it
# (just sync-develop; CONTRIBUTING.md, Branches). Works in the worktree that
# has develop checked out. Stops at a conflict, a failing check, or anything
# that could lose commits. Run it again after fixing what stopped it: it goes
# on from there.
set -eu

repo=$(cd "$(dirname "$0")/.." && pwd)

tool=sync-develop
# shellcheck source=tools/lib.sh
. "$repo/tools/lib.sh"

say() { printf 'sync-develop: %s\n' "$*"; }

# In a function, so sh has read it all before the rebase replaces this file,
# which it does when run from develop's own worktree.
main() {
    tree=$(git -C "$repo" worktree list --porcelain | awk '
        /^worktree / { path = substr($0, 10) }
        $0 == "branch refs/heads/develop" { print path }')
    [ -n "$tree" ] || die "develop is not checked out in any worktree, or a rebase there is unfinished (git worktree list)"
    cd "$tree"
    [ -z "$(git status --porcelain)" ] || die "uncommitted changes in $tree"

    git fetch -q origin main develop
    [ "$(git rev-parse main)" = "$(git rev-parse origin/main)" ] || die "main and origin/main differ: push or pull main first"
    if git merge-base --is-ancestor develop origin/develop; then
        git merge -q --ff-only origin/develop
    fi
    if git merge-base --is-ancestor main develop && [ "$(git rev-parse develop)" = "$(git rev-parse origin/develop)" ]; then
        say "develop is already up to date"
        return
    fi
    # --force-if-includes refuses to drop commits on origin/develop that this
    # develop never had. Asked now, so a refusal comes before the work.
    set -- --force-with-lease=develop --force-if-includes origin develop
    git push -q --dry-run --no-verify "$@" || die "origin/develop has commits that develop in $tree lacks: bring them in first"

    git rebase main || die "the rebase stopped: in $tree, fix it, run git rebase --continue, then just sync-develop again. git rebase --abort goes back"
    mise exec -- just ci </dev/null || die "just ci failed on the rebased develop, so nothing was pushed"
    git push "$@" || die "the push failed; develop in $tree is rebased but not pushed"
    say "pushed develop: main plus"
    git --no-pager log --oneline main..develop
}
main
exit
