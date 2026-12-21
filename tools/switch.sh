#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Switches the installed Mullion between this repository's branches and the
# version from OmniWM's Community gallery (just switch ...):
#
#   sh tools/switch.sh main|develop|<branch>   install that local branch
#   sh tools/switch.sh community               go back to Community's version
#   sh tools/switch.sh [status]                say which one is installed
#
# main follows the latest stable OmniWM, develop the canary (CONTRIBUTING.md,
# Branches). A branch installs its last commit (uncommitted changes stay
# out) from a temporary git worktree with just install --unattended,
# which carries the helper's approval forward without asking (a helper
# never approved or denied in OmniWM's Settings stays so). A copy from Community
# first moves to .backups/community-mullion-<date>. community moves the
# local copy away as just uninstall does, then puts the newest of those
# backups back, or opens OmniWM's Settings to install it from Community when
# there is none. Community's own approval of the helper is never touched.
set -eu

repo=$(cd "$(dirname "$0")/.." && pwd)
shelld=$HOME/.config/omniwm/shell
dest=$shelld/mullion
backups=$shelld/.backups
usage='usage: switch.sh main|develop|<branch>|community|status'

say() { printf 'switch: %s\n' "$*"; }

tool=switch
# shellcheck source=tools/lib.sh
. "$repo/tools/lib.sh"

# Which copy is installed: community, the branch just install recorded in
# .mullion-source, unknown (a copy made by hand), or none.
installed() {
    if [ ! -d "$dest" ]; then
        echo none
    elif [ -e "$dest/.omniwm-style.json" ]; then
        echo community
    elif from=$(sed -n 's/^branch=//p' "$dest/.mullion-source" 2>/dev/null) && [ -n "$from" ]; then
        echo "$from"
    else
        echo unknown
    fi
}

status() {
    what=$(installed)
    if [ "$what" = none ]; then
        say "Mullion is not installed"
        return
    fi
    version=$(sed -n 's/^[[:space:]]*version = "\([^"]*\)".*/\1/p' "$dest/style.luau" | head -n 1)
    commit=
    if [ -f "$dest/.mullion-source" ] && [ "$what" != community ]; then
        commit=$(sed -n 's/^commit=//p' "$dest/.mullion-source")
    fi
    say "installed: $what, version ${version:-unknown}${commit:+, commit $commit}"
}

to_branch() {
    branch=$1
    git -C "$repo" rev-parse -q --verify "refs/heads/$branch" >/dev/null || die "no branch $branch in $repo"
    work=$(mktemp -d "${TMPDIR:-/tmp}/mullion-switch.XXXXXX")
    tree=$work/mullion
    trap 'git -C "$repo" worktree remove --force "$tree" 2>/dev/null; rm -rf "$work"; git -C "$repo" worktree prune' EXIT
    git -C "$repo" worktree add -q --detach "$tree" "$branch"
    # Community's copy moves only once the branch is ready to install, and
    # comes back when the install left nothing in its place.
    aside=
    if [ "$(installed)" = community ]; then
        mkdir -p "$backups"
        aside=$(unique_path "$backups/community-mullion-$(now_stamp)")
        mv "$dest" "$aside"
        say "moved Community's copy to $aside (switch.sh community puts it back)"
    fi
    say "installing $branch ($(git -C "$tree" rev-parse --short HEAD))"
    # The tools come from the repository's mise.toml, which mise trusts; the
    # worktree's copy is new to it.
    failed=0
    if command -v mise >/dev/null 2>&1; then
        (cd "$repo" && SOURCE_BRANCH=$branch mise exec -- just --justfile "$tree/justfile" install --unattended) || failed=$?
    else
        SOURCE_BRANCH=$branch just --justfile "$tree/justfile" install --unattended || failed=$?
    fi
    [ "$failed" -ne 0 ] || return 0
    if [ -n "$aside" ]; then
        # A copy the install left half done goes to the backups first.
        if [ -e "$dest" ]; then
            broken=$(unique_path "$backups/failed-mullion-$(now_stamp)")
            mv "$dest" "$broken"
            say "moved the failed install to $broken"
        fi
        mv "$aside" "$dest"
        say "the install failed; put Community's copy back"
    fi
    exit "$failed"
}

to_community() {
    case $(installed) in
    community)
        say "Community's version is already installed"
        return
        ;;
    none) was= ;;
    *)
        was=$(active_profile) || was=
        sh "$repo/tools/install.sh" uninstall
        ;;
    esac
    # The newest backup: by its time, then by its -2, -3... suffix, which
    # name order alone puts wrong from -10 on.
    latest=$(for dir in "$backups"/community-mullion-*; do
        [ -d "$dir" ] && printf '%s\n' "$dir"
    done | sort -V | tail -n 1)
    if [ -z "$latest" ]; then
        say "no copy from Community to put back: install Mullion in OmniWM's Settings > Styles & Widgets > Community"
        if command -v omniwmctl >/dev/null 2>&1; then ctl command open-settings >/dev/null 2>&1 || true; fi
        return
    fi
    mv "$latest" "$dest"
    say "put back Community's copy from $latest"
    if [ "$was" = mullion ]; then
        ctl shell profile mullion >/dev/null 2>&1 || say "switch OmniWM back to Mullion in Settings > Styles & Widgets"
    fi
}

case ${1:-status} in
status) ;;
community) to_community ;;
-* | "") die "$usage" ;;
*) to_branch "$1" ;;
esac
status
