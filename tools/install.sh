#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Installs the style from this checkout, or takes it out again (just install,
# just uninstall):
#
#   install.sh install [check|approve|unattended]
#     Backs up the installed copy, then updates it in place with rsync
#     --delay-updates, so OmniShell never sees a partly copied file (moving
#     the folder away made OmniShell lose components). tools/approve.sh
#     carries the helper's approval forward (approve asks, unattended does
#     not, check only tells); pruning keeps the backup that holds the
#     approved copy. tools/heal.sh reloads the profile either way, and the
#     Flex recipes go in last (tools/install-flex.sh). A copy installed from
#     OmniWM's gallery is refused. SOURCE_BRANCH names the branch recorded in
#     .mullion-source (tools/switch.sh sets it: its worktree has none checked
#     out).
#   install.sh uninstall
#     Switches OmniWM to its default style first when this one is in use, as
#     tools/heal.sh does, so OmniShell is not left on a style that is gone,
#     then moves the style and the recipes to their backups.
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
stamp=$(date +%Y-%m-%d-%H%M%S)
keep=5

# A new backup's path; a second one within the same second gets a suffix
# rather than landing inside the first.
backup() {
    name=$backups/$prefix$stamp
    n=1
    while [ -e "$name" ]; do
        name=$backups/$prefix$stamp-$n
        n=$((n + 1))
    done
    echo "$name"
}

# shellcheck source=tools/ctl.sh
. "$repo/tools/ctl.sh"

install() {
    mode=$1
    case $mode in check | approve | unattended) ;; *) echo "$usage" >&2 && exit 2 ;; esac
    if [ -e "$dest/.omniwm-style.json" ]; then
        echo "install: $dest was installed from OmniWM's gallery; uninstall it there (or just uninstall) first" >&2
        exit 1
    fi
    mkdir -p "$backups"
    if [ -e "$dest" ]; then cp -Rp "$dest" "$(backup)"; fi
    rsync -a --delete --delay-updates --exclude '.*' --exclude previews "styles/$style/" "$dest/"
    branch=${SOURCE_BRANCH:-$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)}
    commit=$(git describe --always --dirty --exclude '*' 2>/dev/null || true)
    printf 'branch=%s\ncommit=%s\n' "$branch" "$commit" >"$dest/.mullion-source"
    echo "Installed to $dest"

    status=0
    sh tools/approve.sh "$mode" "$dest" "$backups" || status=$?
    prune "$(sh tools/approve.sh keep "$dest" "$backups")"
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
    if [ -e "$dest" ] && command -v omniwmctl >/dev/null 2>&1 \
        && ctl query shell-widgets 2>/dev/null \
        | /usr/bin/jq -e --arg p "$style" '.result.payload.profile == $p' >/dev/null 2>&1; then
        ctl shell profile default >/dev/null && echo "Switched OmniWM to the default style"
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
