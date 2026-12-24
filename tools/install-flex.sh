#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Installs the OmniFlex recipes in this repository's flex/ where OmniWM's
# Community would, or takes them out again (just install, just uninstall):
#
#   sh tools/install-flex.sh install|uninstall <flex-folder> <omniwm-config-folder>
#
# A recipe goes to <config>/flex/<name>/<version>/ with an install receipt
# (.omniwm-style.json: each file's SHA-256), and flex/recipes.json lists it,
# on unless you turned it off. OmniWM loads it in its own Luau VM once this
# Mac has reviewed that exact version and files: after a change, choose
# Review… in Community. This script never writes those approvals, never
# edits init.luau, and leaves a copy Community installed alone. When nothing
# changed it writes nothing, since any write makes OmniWM reload. Old
# versions and removed recipes go to flex/.backups/, as Community moves them.
# The jq filters' $names are jq variables, set with --arg, not shell ones.
# shellcheck disable=SC2016
set -eu

SOURCE=https://github.com/olujicz/omniwm-mullion
RECEIPT=.omniwm-style.json

tool=install-flex
# shellcheck source=tools/lib.sh
. "$(dirname "$0")/lib.sh"

JQ=${JQ:-/usr/bin/jq}
[ -x "$JQ" ] || die "needs jq"

[ $# -eq 3 ] || die "usage: install-flex.sh install|uninstall <flex-folder> <omniwm-config-folder>"
action=$1 src=$2 cfg=$3
case $action in install | uninstall) ;; *) die "unknown action $action" ;; esac
[ -d "$src" ] || die "$src is not a folder"
root=$cfg/flex
registry=$root/recipes.json
stamp=${FLEX_STAMP:-$(now_stamp)}
# OmniWM runs at most this many recipes at once (FlexRecipeStore).
MAX_ON=8
# Temporary files and folders, removed however the script ends.
stage='' tmp=''
trap 'rm -rf "$stage" "$tmp"' EXIT

# package_field <package.luau> <field>: the field's string value, from a
# line like `    version = "1.0.0",`.
package_field() {
    sed -n "s/^[[:space:]]*$2[[:space:]]*=[[:space:]]*\"\([^\"]*\)\",\{0,1\}[[:space:]]*\$/\1/p" "$1" | head -n 1
}

# receipt_of <folder> <version>: the receipt for the folder's files (hidden
# ones and the gallery's previews/ left out, as Community leaves them out),
# sorted, on stdout.
receipt_of() {
    (cd "$1" && find . -type f ! -path '*/.*' ! -path './previews/*' | sed 's|^\./||' | LC_ALL=C sort | while IFS= read -r file; do
        digest=$(shasum -a 256 "$file" | cut -d ' ' -f 1)
        [ -n "$digest" ] || die "cannot hash $1/$file"
        printf '%s\t%s\n' "$file" "$digest"
    done) | "$JQ" -RnS --arg source "$SOURCE" --arg version "$2" \
        '{files: ([inputs | split("\t") | {(.[0]): .[1]}] | add // {}), source: $source, version: $version}'
}

# registry_write <jq filter> [jq args...]: applies the filter to
# recipes.json (an empty registry when it is missing) and replaces the file
# atomically, in OmniWM's format (sorted keys).
# OmniWM may write the file meanwhile (a recipe turned on or off): then the
# filter runs again on its copy, so that change is kept.
registry_write() {
    filter=$1
    shift
    mkdir -p "$root"
    for _ in 1 2 3; do
        tmp=$(mktemp "$root/.recipes.XXXXXX")
        read_before=$(cksum 2>/dev/null <"$registry" || true)
        if [ -e "$registry" ]; then
            "$JQ" -S "$@" "$filter" "$registry" >"$tmp"
        else
            "$JQ" -nS "$@" "{format: 1, recipes: []} | $filter" >"$tmp"
        fi
        if [ "$(cksum 2>/dev/null <"$registry" || true)" = "$read_before" ]; then
            mv "$tmp" "$registry"
            tmp=
            return
        fi
        rm -f "$tmp"
    done
    die "$registry kept changing while it was written; run the install again"
}

# backup <folder> <name> <version>: moves the folder into flex/.backups,
# with a -2, -3… suffix when that name is taken, as Community does.
backup() {
    mkdir -p "$root/.backups"
    mv "$1" "$(unique_path "$root/.backups/$2-$3-$stamp")"
}

# The registry matches names as OmniWM does, ignoring case: a jq expression
# true for the row of $n.
SAME='(.name | ascii_downcase) == ($n | ascii_downcase)'


# The registry must be readable before anything changes: a malformed one is
# the user's to fix, never to overwrite.
if [ -e "$registry" ]; then
    "$JQ" -e '.recipes | type == "array"' "$registry" >/dev/null 2>&1 \
        || die "$registry is not a valid recipe list; fix it first"
fi

# from_community <name>: whether a copy Community installed is there (its
# receipt names a catalog or an origin).
from_community() {
    for installed in "$root/$1"/*/"$RECEIPT"; do
        [ -f "$installed" ] || continue
        "$JQ" -e 'has("catalog") or has("origin")' "$installed" >/dev/null && return 0
    done
    return 1
}

# Every recipe is checked before any is installed. Names are kept to what
# needs no quoting (OmniWM allows more), versions to OmniWM's x.y.z.
for package in "$src"/*/package.luau; do
    [ -f "$package" ] || continue
    folder=${package%/package.luau}
    name=${folder##*/}
    printf '%s\n' "$name" | grep -Eq '^[a-z0-9][a-z0-9._-]{0,127}$' \
        || die "$package: the folder name $name must be lowercase letters, digits, '.', '_' or '-'"
    [ "$(package_field "$package" name)" = "$name" ] \
        || die "$package: name must be \"$name\", its folder's name"
    package_field "$package" version | grep -Eq '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$' \
        || die "$package: version must be x.y.z, as OmniWM requires"
done

row_version() {
    [ -e "$registry" ] || return 0
    "$JQ" -r --arg n "$1" ".recipes[] | select($SAME) | .version" "$registry"
}

install_recipe() {
    name=$1 folder=$src/$1
    if from_community "$name"; then
        echo "$name: installed from Community, left alone; remove it there to use this copy"
        return
    fi
    version=$(package_field "$folder/package.luau" version)
    dir=$root/$name/$version
    wanted=$(receipt_of "$folder" "$version")
    # Up to date: same version listed, its receipt and its files as wanted.
    if [ "$(row_version "$name")" = "$version" ] && [ -f "$dir/$RECEIPT" ] \
        && [ "$("$JQ" -S . "$dir/$RECEIPT")" = "$wanted" ] \
        && [ "$(receipt_of "$dir" "$version")" = "$wanted" ]; then
        echo "$name $version: up to date"
        return
    fi
    # Staged next to its place, then moved in, as Community stages installs:
    # the new folder first, then its row, then the old copies to .backups.
    stage=$root/$name/.install-$$
    rm -rf "$stage"
    mkdir -p "$stage"
    rsync -a --exclude '.*' --exclude '/previews/' "$folder/" "$stage/"
    printf '%s\n' "$wanted" >"$stage/$RECEIPT"
    [ ! -d "$dir" ] || backup "$dir" "$name" "$version"
    mv "$stage" "$dir"
    stage=
    # A listed recipe keeps its place and its on/off choice, under this
    # name; a new one is on, unless MAX_ON recipes already are.
    on=true
    if [ -z "$(row_version "$name")" ] && [ -e "$registry" ] \
        && [ "$("$JQ" '[.recipes[] | select(.enabled)] | length' "$registry")" -ge "$MAX_ON" ]; then
        on=false
    fi
    registry_write "
        if any(.recipes[]; $SAME)
        then .recipes |= map(if $SAME then .name = \$n | .version = \$v else . end)
        else .recipes += [{enabled: \$on, name: \$n, version: \$v}] end" \
        --arg n "$name" --arg v "$version" --argjson on "$on"
    for old in "$root/$name"/*/; do
        old=${old%/}
        [ -d "$old" ] && [ "$old" != "$dir" ] && backup "$old" "$name" "${old##*/}"
    done
    if [ "$on" = false ]; then
        echo "$name $version: installed, off: $MAX_ON recipes are on already; turn one off in OmniWM's Community, then choose Turn On on $name"
    elif [ "$("$JQ" -r ".recipes[] | select($SAME) | .enabled" --arg n "$name" "$registry")" = true ]; then
        echo "$name $version: installed; in OmniWM's Community, choose Review… on $name (your copy, not the catalog's entry)"
    else
        echo "$name $version: installed, off; in OmniWM's Community, choose Turn On on $name to use it"
    fi
}

uninstall_recipe() {
    name=$1
    if from_community "$name"; then
        echo "$name: installed from Community, left alone"
        return
    fi
    listed=$(row_version "$name")
    if [ -z "$listed" ] && [ ! -d "$root/$name" ]; then
        echo "$name: not installed"
        return
    fi
    # The row goes first, so OmniWM stops the recipe before its files go.
    [ -z "$listed" ] || registry_write ".recipes |= map(select($SAME | not))" --arg n "$name"
    # Each version to its own backup, as Community does; leftovers go too.
    for kept in "$root/$name"/*/; do
        kept=${kept%/}
        [ -d "$kept" ] && backup "$kept" "$name" "${kept##*/}"
    done
    rm -rf "${root:?}/${name:?}"
    echo "$name: removed"
}

for package in "$src"/*/package.luau; do
    [ -f "$package" ] || continue
    name=${package%/package.luau}
    "${action}_recipe" "${name##*/}"
done
