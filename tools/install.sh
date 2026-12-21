#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Installs the style and the Flex recipes from this checkout, or takes them out
# again (CONTRIBUTING.md, Tools and checks).
set -eu
usage='usage: install.sh install [check|approve|unattended] | uninstall'

repo=$(cd "$(dirname "$0")/.." && pwd)
cd "$repo"
style=mullion
omniwmd=$HOME/.config/omniwm
dest=$omniwmd/shell/$style
backups=$omniwmd/shell/.backups
# Backups of development installs get their own prefix: OmniWM's gallery
# names its backups $style-<date>, and pruning must never touch those.
prefix=dev-$style-
keep=5

tool=install
# shellcheck source=tools/lib.sh
. "$repo/tools/lib.sh"
stamp=$(now_stamp)

# A new backup's path.
backup() { unique_path "$backups/$prefix$stamp"; }

install() {
    mode=$1
    case $mode in check | approve | unattended) ;; *) echo "$usage" >&2 && exit 2 ;; esac
    if [ -e "$dest/.omniwm-style.json" ]; then
        echo "install: $dest was installed from OmniWM's gallery; uninstall it there (or just uninstall) first" >&2
        exit 1
    fi
    # approve.sh refuses a setting it cannot use (an empty OMNIWM_SETTINGS):
    # found out here, before any file is copied or backup pruned.
    sh tools/approve.sh keep "$dest" "$backups" >/dev/null
    mkdir -p "$backups"
    if [ -e "$dest" ]; then cp -Rp "$dest" "$(backup)"; fi
    # Updated in place, so OmniShell never sees a partly copied file (moving
    # the folder away made OmniShell lose components).
    rsync -a --delete --delay-updates --exclude '.*' --exclude previews "styles/$style/" "$dest/"
    # tools/switch.sh names the branch: its worktree has none checked out.
    branch=${SOURCE_BRANCH:-$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)}
    commit=$(git describe --always --dirty --exclude '*' 2>/dev/null || true)
    printf 'branch=%s\ncommit=%s\n' "$branch" "$commit" >"$dest/.mullion-source"
    echo "Installed to $dest"

    status=0
    sh tools/approve.sh "$mode" "$dest" "$backups" || status=$?
    # Without the backup that holds the approved copy, none is pruned.
    kept=0
    holds=$(sh tools/approve.sh keep "$dest" "$backups") || kept=$?
    if [ "$kept" -eq 0 ]; then prune "$holds"; elif [ "$status" -eq 0 ]; then status=$kept; fi
    sh tools/heal.sh "$style" || { failed=$?; [ "$status" -ne 0 ] || status=$failed; }
    sh tools/install-flex.sh install flex "$omniwmd" || { failed=$?; [ "$status" -ne 0 ] || status=$failed; }
    exit "$status"
}

# Keeps the newest $keep development backups, and $1, the one that holds the
# approved copy. The glob lists them oldest first.
prune() {
    approved=$1
    set -- "$backups/$prefix"*
    count=$#
    for old do
        [ "$count" -gt "$keep" ] || break
        if [ -d "$old" ] && [ "$old" != "$approved" ]; then rm -rf "$old"; fi
        count=$((count - 1))
    done
}

uninstall() {
    # A wedged OmniWM may be showing the style: nothing moves until it answers.
    active=
    if [ -e "$dest" ] && ! active=$(active_profile); then
        echo "uninstall: OmniWM did not answer; $dest left in place" >&2
        exit 1
    fi
    if [ "$active" = "$style" ]; then
        # Moving the style away while OmniWM still shows it would leave
        # OmniWM pointed at a missing style.
        if ! ctl shell profile default >/dev/null; then
            echo "uninstall: could not switch OmniWM to the default style; $dest left in place" >&2
            exit 1
        fi
        echo "Switched OmniWM to the default style"
    fi
    if [ -e "$dest" ]; then
        mkdir -p "$backups"
        moved=$(backup)
        mv "$dest" "$moved"
        echo "Moved to $moved"
    fi
    sh tools/install-flex.sh uninstall flex "$omniwmd"
}

case ${1:-} in
install) install "${2:-check}" ;;
uninstall) uninstall ;;
*) echo "$usage" >&2 && exit 2 ;;
esac
