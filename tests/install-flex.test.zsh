#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Tests for tools/install-flex.sh: it installs the recipes in flex/ where
# OmniWM's Community would (flex/<name>/<version>/ with an install receipt,
# a row in flex/recipes.json), writes nothing when nothing changed, keeps
# other recipes and the on/off choice, never touches a Community copy or a
# malformed registry, and uninstalls into flex/.backups.
# Run: zsh tests/install-flex.test.zsh

source ${0:A:h}/lib.zsh
zmodload zsh/stat
export HOME=$WORK/home
mkdir -p $HOME
JQ=${JQ:-$(command -v jq)}

mtime() { zstat +mtime $1 }

NAME=mullion-airpods
SOURCE=https://github.com/olujicz/omniwm-mullion
# A fresh source copy and config folder for each case.
fresh() {
    rm -rf $WORK/src $WORK/cfg
    mkdir -p $WORK/src $WORK/cfg
    cp -R $ROOT/flex/$NAME $WORK/src/
    src=$WORK/src cfg=$WORK/cfg
    VERSION=$(sed -n 's/^[[:space:]]*version = "\(.*\)",$/\1/p' $src/$NAME/package.luau)
    dir=$cfg/flex/$NAME/$VERSION
    registry=$cfg/flex/recipes.json
}
run() { sh $ROOT/tools/install-flex.sh "$@" 2>$WORK/err }
row() { $JQ -c --arg n $NAME '.recipes[] | select(.name == $n)' $registry }

# fresh install
fresh
out=$(run install $src $cfg)
check "fresh: ok" "$?" "0"
check "fresh: no errors shown" "$(<$WORK/err)" ""
check "fresh: says review" "$([[ $out == "$NAME $VERSION: installed; in OmniWM"* ]] && print yes)" "yes"
check "fresh: init.luau" "$(cmp -s $src/$NAME/init.luau $dir/init.luau && print same)" "same"
check "fresh: package.luau" "$(cmp -s $src/$NAME/package.luau $dir/package.luau && print same)" "same"
check "fresh: receipt files" "$($JQ -cS '.files' $dir/.omniwm-style.json)" \
    "$($JQ -cnS --arg i $(sha $src/$NAME/init.luau) --arg p $(sha $src/$NAME/package.luau) \
        '{"init.luau": $i, "package.luau": $p}')"
check "fresh: no previews" "$([[ -e $dir/previews ]] && print copied)" ""
check "fresh: receipt source" "$($JQ -r .source $dir/.omniwm-style.json)" "$SOURCE"
check "fresh: receipt version" "$($JQ -r .version $dir/.omniwm-style.json)" "$VERSION"
check "fresh: no catalog" "$($JQ -r 'has("catalog") or has("origin")' $dir/.omniwm-style.json)" "false"
check "fresh: registry" "$($JQ -cS . $registry)" \
    "{\"format\":1,\"recipes\":[{\"enabled\":true,\"name\":\"$NAME\",\"version\":\"$VERSION\"}]}"
check "fresh: no approvals" "$([[ -e $HOME/.local/state/omniwm ]] && print yes || print no)" "no"
check "fresh: names the local listing" "$out" \
    "$NAME $VERSION: installed; in OmniWM's Community, choose Review… on $NAME (your copy, not the catalog's entry)"
staged=($cfg/flex/$NAME/.install-*(N))
check "fresh: no staging left" "${#staged}" "0"

# up to date: nothing written
before="$(mtime $registry) $(mtime $dir/.omniwm-style.json) $(mtime $dir) $(mtime $dir/init.luau)"
sleep 1.1
out=$(run install $src $cfg)
check "unchanged: ok" "$?" "0"
check "unchanged: says so" "$out" "$NAME $VERSION: up to date"
check "unchanged: nothing written" \
    "$(mtime $registry) $(mtime $dir/.omniwm-style.json) $(mtime $dir) $(mtime $dir/init.luau)" "$before"
check "unchanged: no backups" "$([[ -e $cfg/flex/.backups ]] && print yes || print no)" "no"

# changed file
print -r -- '-- changed' >>$src/$NAME/init.luau
out=$(run install $src $cfg)
check "changed: says review" "$([[ $out == "$NAME $VERSION: installed; in OmniWM"* ]] && print yes)" "yes"
check "changed: new digest" "$($JQ -r '.files["init.luau"]' $dir/.omniwm-style.json)" "$(sha $src/$NAME/init.luau)"
check "changed: copied" "$(cmp -s $src/$NAME/init.luau $dir/init.luau && print same)" "same"
backups=($cfg/flex/.backups/$NAME-$VERSION-*(N/))
check "changed: old copy backed up" "${#backups}" "1"

# file removed
print -r -- '# readme' >|$src/$NAME/README.md
run install $src $cfg >/dev/null
check "readme: installed" "$([[ -f $dir/README.md ]] && print yes)" "yes"
rm $src/$NAME/README.md
out=$(run install $src $cfg)
check "removed: says review" "$([[ $out == *"installed; in OmniWM"* ]] && print yes)" "yes"
check "removed: file gone" "$([[ -e $dir/README.md ]] && print yes || print no)" "no"
check "removed: receipt" "$($JQ -r '.files | has("README.md")' $dir/.omniwm-style.json)" "false"

# new version
sed -i '' "s/version = \"$VERSION\"/version = \"9.9.9\"/" $src/$NAME/package.luau
out=$(run install $src $cfg)
check "version: ok" "$?" "0"
check "version: new folder" "$([[ -f $cfg/flex/$NAME/9.9.9/init.luau ]] && print yes)" "yes"
check "version: old gone" "$([[ -e $dir ]] && print yes || print no)" "no"
# One backup per earlier install of 1.0.0 that was replaced: changed,
# README added, README removed, then the new version.
backups=($cfg/flex/.backups/$NAME-$VERSION-*(N/))
check "version: backups" "${#backups}" "4"
check "version: row" "$(row)" "{\"enabled\":true,\"name\":\"$NAME\",\"version\":\"9.9.9\"}"
check "version: receipt" "$($JQ -r .version $cfg/flex/$NAME/9.9.9/.omniwm-style.json)" "9.9.9"

# keeps off
fresh
run install $src $cfg >/dev/null
$JQ '.recipes[0].enabled = false' $registry >|$WORK/r && mv $WORK/r $registry
out=$(run install $src $cfg)
check "off, unchanged: up to date" "$out" "$NAME $VERSION: up to date"
print -r -- '-- changed' >>$src/$NAME/init.luau
out=$(run install $src $cfg)
check "off: kept" "$($JQ -r '.recipes[0].enabled' $registry)" "false"
check "off: says turn on" "$out" "$NAME $VERSION: installed, off; in OmniWM's Community, choose Turn On on $NAME to use it"

# keeps other rows, before and after
fresh
mkdir -p $cfg/flex
print -r -- '{"format":1,"recipes":[{"enabled":true,"name":"other","version":"2.0.0"}]}' >|$registry
run install $src $cfg >/dev/null
check "others: order" "$($JQ -r '[.recipes[].name] | join(",")' $registry)" "other,$NAME"
check "others: kept" "$($JQ -c '.recipes[0]' $registry)" '{"enabled":true,"name":"other","version":"2.0.0"}'
out=$(run uninstall $src $cfg)
check "uninstall: ok" "$?" "0"
check "uninstall: says" "$out" "$NAME: removed"
check "uninstall: others kept" "$($JQ -c '.recipes' $registry)" '[{"enabled":true,"name":"other","version":"2.0.0"}]'
check "uninstall: folder gone" "$([[ -e $cfg/flex/$NAME ]] && print yes || print no)" "no"
backups=($cfg/flex/.backups/$NAME-$VERSION-*(N/))
check "uninstall: backup" "${#backups}" "1"
out=$(run uninstall $src $cfg)
check "uninstall twice: ok" "$?" "0"
check "uninstall twice: says" "$out" "$NAME: not installed"

# community copy: left alone, nothing changed
fresh
run install $src $cfg >/dev/null
$JQ '.catalog = "x"' $dir/.omniwm-style.json >|$WORK/r && mv $WORK/r $dir/.omniwm-style.json
print -r -- '-- changed' >>$src/$NAME/init.luau
snapshot() { (cd $cfg && find . -type f -exec shasum {} + | sort) }
before=$(snapshot)
out=$(run install $src $cfg)
check "community: ok" "$?" "0"
check "community: says" "$out" "$NAME: installed from Community, left alone; remove it there to use this copy"
check "community: unchanged" "$(snapshot)" "$before"
out=$(run uninstall $src $cfg)
check "community uninstall: ok" "$?" "0"
check "community uninstall: says" "$out" "$NAME: installed from Community, left alone"
check "community uninstall: unchanged" "$(snapshot)" "$before"

# malformed registry: refused, untouched
fresh
mkdir -p $cfg/flex
print -r -- '{' >|$registry
run install $src $cfg >/dev/null
check "malformed: refused" "$?" "1"
check "malformed: untouched" "$(cat $registry)" "{"
check "malformed: nothing installed" "$([[ -e $cfg/flex/$NAME ]] && print yes || print no)" "no"

# bad package
fresh
sed -i '' '/version = /d' $src/$NAME/package.luau
run install $src $cfg >/dev/null
check "no version: refused" "$?" "1"
fresh
mv $src/$NAME $src/other-name
run install $src $cfg >/dev/null
check "name mismatch: refused" "$?" "1"
check "name mismatch: nothing installed" "$([[ -e $cfg/flex ]] && print yes || print no)" "no"

# versions OmniWM refuses
for bad in 1.0 01.0.0 1.0.0-beta v1; do
    fresh
    sed -i '' "s/version = \"$VERSION\"/version = \"$bad\"/" $src/$NAME/package.luau
    run install $src $cfg >/dev/null
    check "version $bad: refused" "$?" "1"
done

# a row OmniWM sees as the same name (case differs) is updated, not doubled
fresh
mkdir -p $cfg/flex
print -r -- '{"format":1,"recipes":[{"enabled":false,"name":"Mullion-AirPods","version":"0.1.0"}]}' >|$registry
run install $src $cfg >/dev/null
check "case: one row" "$($JQ '.recipes | length' $registry)" "1"
check "case: updated" "$($JQ -c '.recipes[0]' $registry)" "{\"enabled\":false,\"name\":\"$NAME\",\"version\":\"$VERSION\"}"

# at most 8 recipes on: a new one beyond that goes in off
fresh
mkdir -p $cfg/flex
$JQ -n '{format: 1, recipes: [range(8) | {enabled: true, name: "r\(.)", version: "1.0.0"}]}' >|$registry
out=$(run install $src $cfg)
check "limit: off" "$(row)" "{\"enabled\":false,\"name\":\"$NAME\",\"version\":\"$VERSION\"}"
check "limit: says" "$([[ $out == *"8 recipes are on"* ]] && print yes)" "yes"

# a backup name already taken gets a suffix instead of nesting
fresh
run install $src $cfg >/dev/null
export FLEX_STAMP=fixed
mkdir -p $cfg/flex/.backups/$NAME-$VERSION-fixed
print -r -- '-- changed' >>$src/$NAME/init.luau
run install $src $cfg >/dev/null
check "clash: suffixed" "$([[ -f $cfg/flex/.backups/$NAME-$VERSION-fixed-2/init.luau ]] && print yes)" "yes"
check "clash: not nested" "$(ls $cfg/flex/.backups/$NAME-$VERSION-fixed | wc -l | tr -d ' ')" "0"
# With FLEX_STAMP set, date is never needed: a failing one changes nothing.
fresh
mkdir -p $WORK/nodate
print -r -- $'#!/bin/sh\nexit 37' >|$WORK/nodate/date
chmod +x $WORK/nodate/date
PATH=$WORK/nodate:$PATH run uninstall $src $cfg >/dev/null
check "stamp: no date needed" "$?" "0"
unset FLEX_STAMP

# OmniWM turns a recipe off while the list is being written: that stays off.
fresh
mkdir -p $cfg/flex
$JQ -n '{format: 1, recipes: [{enabled: true, name: "other", version: "1.0.0"}]}' >|$registry
touch $WORK/race
print -r -- '#!/bin/sh
'$JQ' "$@" || exit
if [ "$1" = -S ] && [ -e '$WORK'/race ]; then
    rm '$WORK'/race
    '$JQ' ".recipes[0].enabled = false" '$registry' >'$WORK'/raced && mv '$WORK'/raced '$registry'
fi' >|$WORK/racejq
chmod +x $WORK/racejq
JQ=$WORK/racejq run install $src $cfg >/dev/null
check "race: ok" "$?" "0"
check "race: other stays off" "$($JQ -r '.recipes[] | select(.name == "other") | .enabled' $registry)" "false"
check "race: installed" "$(row)" "{\"enabled\":true,\"name\":\"$NAME\",\"version\":\"$VERSION\"}"

finish install-flex
