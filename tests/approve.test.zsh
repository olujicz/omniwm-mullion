#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Tests for tools/approve.sh: it carries an existing approval of the
# helper's provider.zsh forward to the installed copy, and changes nothing
# else in settings.luau; it never approves a script that was not approved
# from that folder, nor a denied one, nor one of several matching entries,
# nor one from OmniWM's gallery, and asks first unless told it is unattended.
# Run: zsh tests/approve.test.zsh

source ${0:A:h}/lib.zsh
# Resolved, as approve.sh resolves the folder (/var is a symlink), and HOME
# moved here, so nothing can reach the real settings.luau.
export HOME=$WORK/home
mkdir -p $HOME

DEST=$WORK/shell/mullion
BACKUPS=$WORK/shell/.backups
export OMNIWM_SETTINGS=$WORK/settings.luau
mkdir -p $DEST/widgets/mullion-helper $BACKUPS/dev-mullion-1/widgets/mullion-helper
print -r -- 'echo old' >|$BACKUPS/dev-mullion-1/widgets/mullion-helper/provider.zsh
print -r -- 'echo new' >|$DEST/widgets/mullion-helper/provider.zsh
OLD=$(sha $BACKUPS/dev-mullion-1/widgets/mullion-helper/provider.zsh)
NEW=$(sha $DEST/widgets/mullion-helper/provider.zsh)
OTHER=$(print -r -- other | shasum -a 256 | cut -d ' ' -f 1)

# settings.luau as OmniWM writes it: entry <name> <source> <sha> <denied>.
entry() {
    print -r -- "            {
                command = {
                    \"provider.zsh\",
                },
                denied = $4,
                name = \"$1\",
                sha256 = \"$3\",
                source = \"$2\",
            },"
}
settings() { # entries...
    print -r -- "return {
    shellPermissions = {
        programs = {
$*
        },
    },
}" >|$OMNIWM_SETTINGS
}
approve() { sh $ROOT/tools/approve.sh ${1:-unattended} ${2:-$DEST} $BACKUPS </dev/null }
# approve on a terminal, answering $1 to its question, after running $2
# (if given) while the question is open.
answer() {
    { sleep 1; eval "${2:-}"; print -r -- $1; sleep 1 } \
        | script -q /dev/null sh $ROOT/tools/approve.sh approve $DEST $BACKUPS
}
# settings.luau as it is now, through cat, so a missing file fails a check
# instead of reading as empty on both sides of it.
contents() {
    if [[ -f $OMNIWM_SETTINGS ]]; then
        cat -- $OMNIWM_SETTINGS
    else
        print -r -- "(no $OMNIWM_SETTINGS)"
    fi
}

# Carried forward: only this entry's SHA-256 changes, the diff is shown.
settings "$(entry mullion-helper $DEST/widgets/mullion-helper $OLD false)
$(entry mullion-helper /elsewhere/widgets/mullion-helper $OTHER false)"
chmod 600 $OMNIWM_SETTINGS
original=$(contents)
out=$(approve)
check "approved" "$?" "0"
check "diff shown" "$(grep -c '^+echo new' <<<$out)" "1"
check "new SHA-256 written" "$(grep -c "sha256 = \"$NEW\"" $OMNIWM_SETTINGS)" "1"
check "old SHA-256 gone" "$(grep -c "sha256 = \"$OLD\"" $OMNIWM_SETTINGS)" "0"
check "only the SHA-256 changed" "$(sed "s/$NEW/$OLD/" $OMNIWM_SETTINGS)" "$original"
check "other entry kept" "$(grep -c "sha256 = \"$OTHER\"" $OMNIWM_SETTINGS)" "1"
check "entry shape kept" "$(grep -c 'provider.zsh' $OMNIWM_SETTINGS)" "2"
check "mode kept" "$(stat -f %Lp $OMNIWM_SETTINGS)" "600"
check "no temporary left" "$(ls -A $WORK | grep -c '^\.settings')" "0"
before=$(contents)
check "settings read" "$(( ${#before} > 0 ))" "1"
out=$(approve)
check "already approved: quiet" "$out" ""
check "already approved: unchanged" "$(contents)" "$before"

# check only tells, and writes nothing.
settings "$(entry mullion-helper $DEST/widgets/mullion-helper $OLD false)"
before=$(contents)
check "settings read" "$(( ${#before} > 0 ))" "1"
out=$(approve check)
check "check tells" "$(grep -c 'just install --approve' <<<$out)" "1"
check "check writes nothing" "$(contents)" "$before"

# Never approved from this folder: nothing written.
settings "$(entry mullion-helper /elsewhere/widgets/mullion-helper $OLD false)"
before=$(contents)
check "settings read" "$(( ${#before} > 0 ))" "1"
approve >/dev/null
check "other folder: unchanged" "$(contents)" "$before"
settings "$(entry signpost $DEST/widgets/mullion-helper $OLD false)"
before=$(contents)
check "settings read" "$(( ${#before} > 0 ))" "1"
approve >/dev/null
check "other program: unchanged" "$(contents)" "$before"

# Denied: left denied.
settings "$(entry mullion-helper $DEST/widgets/mullion-helper $OLD true)"
before=$(contents)
check "settings read" "$(( ${#before} > 0 ))" "1"
out=$(approve)
check "denied: unchanged" "$(contents)" "$before"
check "denied: said" "$(grep -c denied <<<$out)" "1"

# Two matching entries: refused.
settings "$(entry mullion-helper $DEST/widgets/mullion-helper $OLD false)
$(entry mullion-helper $DEST/widgets/mullion-helper $OTHER false)"
before=$(contents)
check "settings read" "$(( ${#before} > 0 ))" "1"
approve >/dev/null 2>&1
check "ambiguous: fails" "$?" "1"
check "ambiguous: unchanged" "$(contents)" "$before"
approve check >/dev/null 2>&1
check "ambiguous: check only warns" "$?" "0"

# Gallery installs: entries keyed to a receipt are OmniWM's to approve.
for key in version payload; do
    settings "$(entry mullion-helper $DEST/widgets/mullion-helper $OLD false | sed "s/name = /$key = \"x\",\\
                name = /")"
    before=$(contents)
    check "$key: has the key" "$(grep -c "$key = " <<<$before)" "1"
    approve >/dev/null
    check "$key: unchanged" "$(contents)" "$before"
done
# And a style folder OmniWM's gallery installed.
settings "$(entry mullion-helper $DEST/widgets/mullion-helper $OLD false)"
before=$(contents)
: >|$DEST/.omniwm-style.json
out=$(approve)
check "gallery folder: unchanged" "$(contents)" "$before"
check "gallery folder: said" "$(grep -c gallery <<<$out)" "1"
rm -f $DEST/.omniwm-style.json

# No denied key: OmniWM reads it as allowed.
settings "$(entry mullion-helper $DEST/widgets/mullion-helper $OLD false | grep -v denied)"
approve >/dev/null
check "no denied key: approved" "$(grep -c "sha256 = \"$NEW\"" $OMNIWM_SETTINGS)" "1"

# CRLF line ends: approved, and kept.
settings "$(entry mullion-helper $DEST/widgets/mullion-helper $OLD false)"
perl -pi -e 's/\n/\r\n/' $OMNIWM_SETTINGS
approve >/dev/null
check "crlf: approved" "$(grep -c "sha256 = \"$NEW\"" $OMNIWM_SETTINGS)" "1"
check "crlf: kept" "$(grep -c $'\r$' $OMNIWM_SETTINGS)" "$(wc -l <$OMNIWM_SETTINGS | tr -d ' ')"

# A symlinked settings.luau stays a symlink; the file it points to changes.
mkdir -p $WORK/dotfiles
real=$WORK/dotfiles/settings.luau
settings "$(entry mullion-helper $DEST/widgets/mullion-helper $OLD false)"
mv $OMNIWM_SETTINGS $real
chmod 640 $real
ln -s $real $OMNIWM_SETTINGS
approve >/dev/null
check "symlink: still a link" "$([[ -L $OMNIWM_SETTINGS ]] && print link || print file)" "link"
check "symlink: target approved" "$(grep -c "sha256 = \"$NEW\"" $real)" "1"
check "symlink: mode kept" "$(stat -f %Lp $real)" "640"
check "symlink: no temporary left" "$(ls -A $WORK/dotfiles | grep -c '^\.settings')" "0"
rm -f $OMNIWM_SETTINGS

# A symlinked style folder: OmniWM records the resolved path.
settings "$(entry mullion-helper $DEST/widgets/mullion-helper $OLD false)"
ln -s $DEST $WORK/linked
approve unattended $WORK/linked >/dev/null
check "linked folder: approved" "$(grep -c "sha256 = \"$NEW\"" $OMNIWM_SETTINGS)" "1"
rm -f $WORK/linked

# keep names the backup holding the approved copy, while it is needed.
settings "$(entry mullion-helper $DEST/widgets/mullion-helper $OLD false)"
check "keep: the approved copy" "$(approve keep)" "$BACKUPS/dev-mullion-1"
settings "$(entry mullion-helper $DEST/widgets/mullion-helper $NEW false)"
check "keep: none once approved" "$(approve keep)" ""

# On a terminal it asks: no keeps it, yes approves.
settings "$(entry mullion-helper $DEST/widgets/mullion-helper $OLD false)"
before=$(contents)
out=$(answer n)
check "asked: no" "$(contents)" "$before"
check "asked: said" "$(grep -c 'Not approved' <<<$out)" "1"
out=$(answer y)
check "asked: yes" "$(grep -c "sha256 = \"$NEW\"" $OMNIWM_SETTINGS)" "1"
# approve without a terminal only tells.
settings "$(entry mullion-helper $DEST/widgets/mullion-helper $OLD false)"
before=$(contents)
out=$(approve approve 2>&1)
check "no terminal: unchanged" "$(contents)" "$before"
check "no terminal: points to unattended" "$(grep -c 'just install --unattended' <<<$out)" "1"

# No backup holds the approved copy: unattended refuses; on a terminal it
# shows the whole script and asks.
settings "$(entry mullion-helper $DEST/widgets/mullion-helper $OTHER false)"
before=$(contents)
out=$(approve unattended 2>&1)
check "no backup, unattended: fails" "$?" "1"
check "no backup, unattended: unchanged" "$(contents)" "$before"
check "no backup, unattended: said" "$(grep -c 'no diff' <<<$out)" "1"
out=$(answer y)
check "no backup, asked: whole script" "$(grep -c 'whole script' <<<$out)" "1"
check "no backup, asked: approved" "$(grep -c "sha256 = \"$NEW\"" $OMNIWM_SETTINGS)" "1"

# Changed while the question is open: settings.luau (OmniWM recorded a
# decision) or the script (another install): nothing written.
settings "$(entry mullion-helper $DEST/widgets/mullion-helper $OLD false)
$(entry mullion-helper /elsewhere/widgets/mullion-helper $OTHER false)"
out=$(answer y 'sed -i "" "s/$OTHER/$NEW/" $OMNIWM_SETTINGS')
check "settings changed: said" "$(grep -c 'changed while approving' <<<$out)" "1"
check "settings changed: entry kept" "$(grep -c "sha256 = \"$OLD\"" $OMNIWM_SETTINGS)" "1"
settings "$(entry mullion-helper $DEST/widgets/mullion-helper $OLD false)"
out=$(answer y 'print -r -- "echo other" >|$DEST/widgets/mullion-helper/provider.zsh')
check "script changed: said" "$(grep -c 'changed while approving' <<<$out)" "1"
check "script changed: entry kept" "$(grep -c "sha256 = \"$OLD\"" $OMNIWM_SETTINGS)" "1"
print -r -- 'echo new' >|$DEST/widgets/mullion-helper/provider.zsh

# Changed at the last moment before the rename, after the rewritten copy
# was made: OmniWM saved a denial, in place or by replacing the file. The
# denial stays and nothing is approved.
deny="sed 's/denied = false/denied = true/' $OMNIWM_SETTINGS"
for how in "sed -i '' 's/denied = false/denied = true/' $OMNIWM_SETTINGS" \
    "$deny >$WORK/saved && mv -f $WORK/saved $OMNIWM_SETTINGS"; do
    settings "$(entry mullion-helper $DEST/widgets/mullion-helper $OLD false)"
    out=$(APPROVE_TEST_BEFORE_RENAME=$how approve 2>&1)
    check "late change: fails" "$?" "1"
    check "late change: said" "$(grep -c 'changed while approving' <<<$out)" "1"
    check "late change: denial kept" "$(grep -c 'denied = true' $OMNIWM_SETTINGS)" "1"
    check "late change: not approved" "$(grep -c "sha256 = \"$OLD\"" $OMNIWM_SETTINGS)" "1"
    check "late change: no temporary left" "$(ls -A $WORK | grep -c '^\.settings')" "0"
done
# Saved right after the rename: that save stands, and it is reported.
settings "$(entry mullion-helper $DEST/widgets/mullion-helper $OLD false)"
out=$(APPROVE_TEST_AFTER_RENAME="$deny >$WORK/saved && mv -f $WORK/saved $OMNIWM_SETTINGS" approve 2>&1)
check "saved after: fails" "$?" "1"
check "saved after: said" "$(grep -c 'right after approving' <<<$out)" "1"
check "saved after: denial kept" "$(grep -c 'denied = true' $OMNIWM_SETTINGS)" "1"

# Comments are not fields: a commented-out SHA-256 before the real one, and
# a whole entry in a block comment, are left alone.
settings "$(entry mullion-helper $DEST/widgets/mullion-helper $OLD false | sed "s/sha256 = /-- sha256 = \"$OTHER\", { }\\
                sha256 = /")
--[[ $(entry mullion-helper $DEST/widgets/mullion-helper $OTHER false) ]]"
before=$(contents)
check "comments: present" "$(grep -c "$OTHER" <<<$before)" "2"
approve >/dev/null
check "comments: approved" "$(grep -c "sha256 = \"$NEW\"" $OMNIWM_SETTINGS)" "1"
check "comments: only the field changed" "$(sed "s/$NEW/$OLD/" $OMNIWM_SETTINGS)" "$before"
# The last field without a trailing comma, and "--" inside a string.
settings "{ command = { \"provider.zsh\" }, name = \"mullion-helper\", denied = false, source = \"$DEST/widgets/mullion-helper\", note = \"a -- b {\", sha256 = \"$OLD\" }"
approve >/dev/null
check "last field: approved" "$(grep -c "sha256 = \"$NEW\"" $OMNIWM_SETTINGS)" "1"

# The files provider.zsh loads are shown too: a changed one against the
# backup's copy, a new one whole, an unchanged one not at all.
helper=$DEST/widgets/mullion-helper
backup=$BACKUPS/dev-mullion-2/widgets/mullion-helper
mkdir -p $backup
pin() { print -r -- "    $2 $(sha $1/$2)" }
for folder in $backup $helper; do
    print -r -- 'same words' >|$folder/same.awk
done
print -r -- 'part old' >|$backup/part.zsh
print -r -- 'part new' >|$helper/part.zsh
print -r -- 'added file' >|$helper/added.jq
print -rl -- 'pins 1' "$(pin $backup same.awk)" "$(pin $backup part.zsh)" >|$backup/provider.zsh
print -rl -- 'pins 2' "$(pin $helper same.awk)" $'\t'"$(pin $helper part.zsh)" "$(pin $helper added.jq)" >|$helper/provider.zsh
pinned=$(sha $backup/provider.zsh)
settings "$(entry mullion-helper $helper $pinned false)"
out=$(approve)
check "parts: approved" "$(grep -c "sha256 = \"$(sha $helper/provider.zsh)\"" $OMNIWM_SETTINGS)" "1"
check "parts: changed one shown" "$(grep -cE '^(-part old|\+part new)$' <<<$out)" "2"
check "parts: new one whole" "$(grep -c '^+added file' <<<$out)" "1"
check "parts: unchanged one not shown" "$(grep -c 'same words' <<<$out)" "0"
# A backup's file that is not the one approved is no baseline.
print -r -- 'part new' >|$backup/part.zsh
settings "$(entry mullion-helper $helper $pinned false)"
out=$(approve)
check "parts: other baseline, shown whole" "$(grep -c '^+part new' <<<$out)" "1"
# An installed file other than the one provider.zsh names: not approved.
print -r -- 'part swapped' >|$helper/part.zsh
settings "$(entry mullion-helper $helper $pinned false)"
out=$(approve 2>&1)
check "parts: swapped, fails" "$?" "1"
check "parts: swapped, said" "$(grep -c 'part.zsh is not the file' <<<$out)" "1"
check "parts: swapped, not approved" "$(grep -c "sha256 = \"$pinned\"" $OMNIWM_SETTINGS)" "1"
# Nor with a linked file, which a plain listing of files would skip, nor
# with one missing. A loaded .luau file is shown like any other.
print -r -- 'part new' >|$WORK/elsewhere.zsh
rm -f $helper/part.zsh
out=$(approve 2>&1)
check "parts: missing, said" "$? $(grep -c 'names a file that is not in' <<<$out)" "1 1"
ln -s $WORK/elsewhere.zsh $helper/part.zsh
out=$(approve 2>&1)
check "parts: linked, said" "$? $(grep -c 'part.zsh is not a regular file' <<<$out)" "1 1"
check "parts: neither approved" "$(grep -c "sha256 = \"$pinned\"" $OMNIWM_SETTINGS)" "1"
rm -f $helper/part.zsh
print -r -- 'part new' >|$helper/part.zsh
print -r -- 'loaded luau' >|$helper/loaded.luau
print -r -- 'own luau' >|$helper/component.luau
print -r -- "$(pin $helper loaded.luau)" >>$helper/provider.zsh
out=$(approve 2>&1)
check "parts: loaded .luau shown, own not" "$? $(grep -c '^+loaded luau' <<<$out) $(grep -c 'own luau' <<<$out)" "0 1 0"

# An empty OMNIWM_SETTINGS is a mistake, not the real settings.luau.
OMNIWM_SETTINGS= sh $ROOT/tools/approve.sh check $DEST $BACKUPS >/dev/null 2>&1
check "empty settings path: refused" "$?" "2"

# No settings file: nothing to do.
rm -f $OMNIWM_SETTINGS
approve >/dev/null
check "no settings: ok" "$?" "0"
check "no settings: none made" "$([[ -e $OMNIWM_SETTINGS ]] && print yes || print no)" "no"

finish approve
