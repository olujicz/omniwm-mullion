#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# After an install: OmniWM runs the helper's provider.zsh only while
# settings.luau approves its exact contents (shellPermissions.programs, the
# file's SHA-256), so a changed script stops until it is approved again.
#
#   approve.sh check <style folder> <backups folder>
#     Says so when the installed script differs from the approved one.
#   approve.sh approve <style folder> <backups folder>
#     Carries an existing approval forward to the installed script: shows
#     the diff from the approved copy (found among the install backups, or
#     the whole script when none holds it) and of the files it loads (named
#     with their SHA-256 in its SOURCE_SHA256), asks, then writes the new
#     SHA-256 into that one entry. It needs a terminal to ask; without one
#     it only says so, as check does.
#   approve.sh unattended <style folder> <backups folder>
#     The same without asking, for automated updates; it refuses when no
#     backup holds the approved copy, since there is then no diff to log.
#   approve.sh keep <style folder> <backups folder>
#     Prints the backup that holds the approved copy, when the installed
#     script is not approved, so pruning keeps it for a later approval.
#
# It never approves a script that was not approved before: only an entry
# that is not denied, named "helper", runs provider.zsh and comes from this
# very folder is changed, and never one OmniWM's gallery installed (those
# carry a version or a payload). A style from OmniWM's gallery is approved
# through OmniWM, never here. OMNIWM_SETTINGS overrides the path of
# settings.luau, and APPROVE_TEST_BEFORE_RENAME and APPROVE_TEST_AFTER_RENAME
# run a command right before and after settings.luau is replaced (all for
# the tests).
set -eu
usage='usage: approve.sh check|approve|unattended|keep <style folder> <backups folder>'
mode=${1:?$usage}
dest=${2:?$usage}
backups=${3:?$usage}
case $mode in check | approve | unattended | keep) ;; *) echo "$usage" >&2; exit 2 ;; esac
settings=${OMNIWM_SETTINGS-$HOME/.config/omniwm/settings.luau}
if [ -z "$settings" ]; then
    echo "approve: OMNIWM_SETTINGS is set but empty" >&2
    exit 2
fi

[ -f "$dest/widgets/helper/provider.zsh" ] && [ -f "$settings" ] || exit 0
# OmniWM records the folder with symlinks resolved.
folder=$(cd -P "$dest/widgets/helper" && pwd)
script=$folder/provider.zsh

# Fails the way the mode allows: check and keep run after files are
# installed, so they only warn and let the install finish.
fail() {
    echo "approve: $1" >&2
    case $mode in check | keep) exit 0 ;; *) exit 1 ;; esac
}
sum() { shasum -a 256 "$1" | cut -d ' ' -f 1; }

# Private copies of the script and of the approved one: what is shown is
# what is hashed, even if an install replaces the files meanwhile.
snap=$(mktemp -d "${TMPDIR:-/tmp}/mullion-approve.XXXXXX")
tmp=
trap 'rm -rf "$snap"; [ -z "$tmp" ] || rm -f "$tmp"' EXIT
cp "$script" "$snap/provider.zsh"
new=$(sum "$snap/provider.zsh")

if [ -e "$dest/.omniwm-style.json" ]; then
    [ "$mode" = keep ] || echo "approve: $dest came from OmniWM's gallery; approve the helper in OmniWM's Settings"
    exit 0
fi

# entry get|set <file> [sha]: the one approval entry for this folder's
# script in <file>. get prints its SHA-256 (exit 3 when there is none, 4
# when it is denied, 5 when more than one matches, 6 when the file cannot be
# read); set prints the file with the SHA-256 replaced. Luau comments are
# left out, and braces in strings do not count as tables.
entry() {
    APPROVE_SOURCE=$folder APPROVE_SHA=${3:-} perl -0777 -e '
        my ($mode, $path) = @ARGV;
        open(my $in, "<", $path) or exit 6;
        local $/; my $text = <$in>; close($in);
        defined($text) or exit 6;
        # The text as the matching sees it, the same length so offsets
        # carry over: comments blanked out, braces in strings replaced. The
        # earliest token wins, so "--" in a string is no comment, and a
        # quote in a comment no string.
        my $mask = $text;
        while ($text =~ /--\[(=*)\[.*?\]\1\]|--[^\n]*|"(?:[^"\\\n]|\\.)*"|\x27(?:[^\x27\\\n]|\\.)*\x27|\[(=*)\[.*?\]\2\]/gs) {
            my ($from, $length) = ($-[0], $+[0] - $-[0]);
            my $token = substr($text, $from, $length);
            if ($token =~ /^--/) { $token =~ s/[^\n]/ /g } else { $token =~ tr/{}/\x01\x02/ }
            substr($mask, $from, $length) = $token;
        }
        (my $source = $ENV{APPROVE_SOURCE}) =~ tr/{}/\x01\x02/;
        $source = quotemeta($source);
        my $field = qr/(?:^|[\s,;])/;   # before a field
        my $after = qr/\s*(?:[,;]|\z)/; # after its value, the last one too
        my @found;
        # Each table one level deep, as OmniWM writes a program entry.
        while ($mask =~ /\{((?:[^{}]|\{[^{}]*\})*)\}/g) {
            my ($body, $end) = ($1, pos($mask));
            next unless $body =~ /${field}name\s*=\s*"helper"$after/
                && $body =~ /${field}source\s*=\s*"$source"$after/
                && $body =~ /${field}command\s*=\s*\{\s*"provider\.zsh"\s*[,;]?\s*\}/
                && $body =~ /${field}sha256\s*=\s*"[0-9a-f]{64}"$after/;
            # A gallery install: keyed to its receipt, approved in OmniWM.
            next if $body =~ /${field}(?:version|payload)\s*=/;
            push @found, [$end - length($body) - 1, $body]; # where the body starts
            pos($mask) = $end;
        }
        exit 3 unless @found;
        exit 5 if @found > 1;
        my ($start, $body) = @{$found[0]};
        # OmniWM reads a missing denied as false.
        exit 4 if $body =~ /${field}denied\s*=\s*true$after/;
        $body =~ /${field}sha256\s*=\s*"([0-9a-f]{64})"$after/ or exit 3;
        my ($old, $at) = ($1, $start + $-[1]);
        if ($mode eq "get") { print "$old\n"; exit 0 }
        my $sha = $ENV{APPROVE_SHA};
        exit 2 unless $sha =~ /^[0-9a-f]{64}$/;
        substr($text, $at, 64) = $sha;
        print $text;
    ' "$1" "$2"
}

# The file a symlinked settings.luau points to, and its state as read
# below, so a decision OmniWM records meanwhile is never overwritten.
target=$(realpath "$settings")
state() { printf '%s %s' "$(stat -f %i "$target")" "$(sum "$target")"; }
before=$(state)

status=0
old=$(entry get "$settings") || status=$?
case $status in
0) ;;
3) # Never approved from this folder: OmniWM asks the first time.
    case $mode in approve | unattended) echo "approve: the helper was never approved from $folder; approve it once in OmniWM's Settings" ;; esac
    exit 0 ;;
4)
    [ "$mode" = keep ] || echo "approve: the helper is denied in OmniWM's Settings; left as it is"
    exit 0 ;;
5) fail "more than one approval for $folder in $settings; approve it in OmniWM's Settings" ;;
6) fail "could not read $settings" ;;
*) fail "could not read the approval in $settings" ;;
esac
[ "$old" = "$new" ] && exit 0

# The approved copy, from an install backup that holds it (any will do,
# since they hold the same bytes), copied first and checked as copied.
approved=
for copy in "$backups"/*/widgets/helper/provider.zsh; do
    [ -f "$copy" ] || continue
    cp "$copy" "$snap/approved.zsh" 2>/dev/null || continue
    if [ "$(sum "$snap/approved.zsh")" = "$old" ]; then
        approved=$copy
        break
    fi
done

if [ "$mode" = keep ]; then
    [ -z "$approved" ] || echo "${approved%/widgets/helper/provider.zsh}"
    exit 0
fi
if [ "$mode" = approve ] && ! [ -t 0 ]; then
    echo "approve: just install --approve asks first, and there is no terminal to ask on; for automated updates use just install --unattended" >&2
    mode=check
fi
if [ "$mode" = check ]; then
    echo "The helper's provider.zsh changed, so OmniWM stops running it until it is approved:"
    echo "approve it in OmniWM's Settings, or run: just install --approve"
    exit 0
fi
if [ -z "$approved" ] && [ "$mode" = unattended ]; then
    fail "no install backup holds the approved provider.zsh, so there is no diff to show; approve it in OmniWM's Settings, or with just install --approve"
fi

echo "Approving the helper's provider.zsh: $old -> $new"
if [ -n "$approved" ]; then
    from=$snap/approved.zsh
else
    echo "(no install backup holds the approved copy, so this is the whole script)"
    from=/dev/null
fi
status=0
diff -u -L "${approved:-/dev/null}" -L "$script" "$from" "$snap/provider.zsh" || status=$?
[ "$status" -le 1 ] || fail "could not show the diff; left as it is"
# The files beside it: the approval covers those it loads through their
# SHA-256 in it, so each changed one is shown too, against the backup's copy
# when the approved script names that one's SHA-256, else whole. Found by
# looking in the folder, not by reading the script's list, so none is missed.
# One the script does not name cannot be what it loads, and a link or a
# SHA-256 without its file cannot be shown: nothing is approved then.
(cd "$folder" && find . ! -type d ! -path ./provider.zsh ! -name .DS_Store | sort) >"$snap/parts"
: >"$snap/seen"
while IFS= read -r name; do
    name=${name#./}
    { [ -f "$folder/$name" ] && [ ! -L "$folder/$name" ]; } || fail "$folder/$name is not a regular file; left as it is"
    cp "$folder/$name" "$snap/part" || fail "could not read $folder/$name; left as it is"
    want=$(sum "$snap/part")
    echo "$want" >>"$snap/seen"
    # OmniWM reads the component's own .luau files; the script does not.
    case $name in *.luau) grep -qF "$want" "$snap/provider.zsh" || continue ;; esac
    grep -qF "$want" "$snap/provider.zsh" \
        || fail "$folder/$name is not the file provider.zsh names; left as it is (run just pin, then just install)"
    from=/dev/null
    label=/dev/null
    if [ -n "$approved" ]; then
        grep -qF "$want" "$snap/approved.zsh" && continue
        if cp "$(dirname "$approved")/$name" "$snap/part.approved" 2>/dev/null \
            && grep -qF "$(sum "$snap/part.approved")" "$snap/approved.zsh"; then
            from=$snap/part.approved
            label=$(dirname "$approved")/$name
        fi
    fi
    status=0
    diff -u -L "$label" -L "$folder/$name" "$from" "$snap/part" || status=$?
    [ "$status" -le 1 ] || fail "could not show the diff of $name; left as it is"
done <"$snap/parts"
for want in $(grep -oE '[0-9a-f]{64}' "$snap/provider.zsh" || :); do
    grep -qxF "$want" "$snap/seen" \
        || fail "provider.zsh names a file that is not in $folder (SHA-256 $want); left as it is"
done
if [ "$mode" = approve ]; then
    printf 'Approve this provider.zsh in OmniWM? [y/N] '
    read -r answer || answer=
    case $answer in
    [yY] | [yY][eE][sS]) ;;
    *)
        echo "Not approved: OmniWM will ask"
        exit 0 ;;
    esac
fi

# Written to the file a symlinked settings.luau points to, through a
# private file beside it (one file system for the rename), and only if
# neither it nor the installed script changed since they were read. The
# settings are checked last, right before the rename, and the result right
# after it. A decision OmniWM saves between that last check and the rename
# is still lost: closing that needs a conditional write through OmniWM's
# own settings writer (docs/upstream-bugs.md).
tmp=$(mktemp "$(dirname "$target")/.settings.luau.XXXXXX")
entry set "$target" "$new" >"$tmp" || fail "could not write the approval"
[ "$(entry get "$tmp")" = "$new" ] \
    && [ "$(stat -f %z "$tmp")" = "$(stat -f %z "$target")" ] \
    || fail "the rewritten settings.luau did not check out; left as it is"
chmod "$(stat -f %Lp "$target")" "$tmp"
written=$(printf '%s %s' "$(stat -f %i "$tmp")" "$(sum "$tmp")")
[ "$(sum "$script")" = "$new" ] \
    || fail "$script changed while approving; run it again"
# Test seams: run at the last moment before and after the rename.
[ -z "${APPROVE_TEST_BEFORE_RENAME:-}" ] || sh -c "$APPROVE_TEST_BEFORE_RENAME"
[ "$(state)" = "$before" ] \
    || fail "$settings changed while approving; run it again"
mv -f "$tmp" "$target"
tmp=
[ -z "${APPROVE_TEST_AFTER_RENAME:-}" ] || sh -c "$APPROVE_TEST_AFTER_RENAME"
# Something else saved over it at once (OmniWM, most likely): that change
# stands, and the approval may be gone.
[ "$(state)" = "$written" ] \
    || fail "$settings changed again right after approving; left as OmniWM saved it, so check the helper in OmniWM's Settings"
echo "Approved in $settings"
