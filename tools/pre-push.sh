#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Runs just check before a branch is pushed, or all of just ci when the push
# changes the version of the style or a recipe: Community publishes a new
# version on main without waiting for CI. Turn it on with just hooks.
#
# Git passes one line per ref: local ref, local commit, remote ref, remote
# commit. A commit that is all zeros means the ref is deleted or new.
set -u

# The checks read the files on disk, so they speak for a pushed commit only
# when it is checked out with nothing changed.
head=$(git rev-parse HEAD)
dirty=$(git status --porcelain)

versions() { # commit: "<file>: <version line>" for the style and each recipe
    git ls-tree -r --name-only "$1" -- styles flex | grep -E '^(styles/[^/]+/style|flex/[^/]+/package)[.]luau$' \
        | while read -r file; do
            echo "$file: $(git show "$1:$file" | grep -E '^[[:space:]]*version[[:space:]]*=')"
        done
}

task=
while read -r _ commit ref old; do
    case $ref in refs/heads/*) ;; *) continue ;; esac
    case $commit in *[!0]*) ;; *) continue ;; esac
    release=
    case $old in
    *[!0]*) [ "$(versions "$commit")" = "$(versions "$old" 2>/dev/null)" ] || release=1 ;;
    esac
    if [ "$commit" != "$head" ] || [ -n "$dirty" ]; then
        if [ -n "$release" ]; then
            echo "pre-push: ${ref#refs/heads/} changes a version; check it out with no uncommitted changes, then push" >&2
            exit 1
        fi
    fi
    # Another branch's recipes and files would say nothing about this commit.
    if [ "$commit" != "$head" ]; then
        echo "pre-push: ${ref#refs/heads/} not checked: it is not what is checked out here" >&2
        continue
    fi
    [ -z "$dirty" ] || echo "pre-push: checking ${ref#refs/heads/} with your uncommitted changes" >&2
    [ -n "$task" ] || task=check
    [ -z "$release" ] || task=ci
done
[ -n "$task" ] || exit 0

command -v mise >/dev/null 2>&1 || {
    echo "pre-push: mise not found, so nothing was checked" >&2
    exit 1
}
# Git points hooks at this repository through GIT_DIR and others. The tests
# make repositories of their own, so they must not inherit those.
# shellcheck disable=SC2046 # one name per word
unset $(git rev-parse --local-env-vars)
echo "pre-push: just $task"
mise exec -- just "$task" </dev/null || {
    echo "pre-push: just $task failed, so nothing was pushed" >&2
    exit 1
}
