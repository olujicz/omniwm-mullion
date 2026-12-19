#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Tests for tools/community-check.sh, with a fake checker and Community's
# files on disk: it passes when every package is accepted, and fails with
# the reason when one is skipped.
# Run: zsh tests/community-check.test.zsh

source ${0:A:h}/lib.zsh

export WORK COMMUNITY_RAW=file://$WORK/community MULLION_CACHE=$WORK/cache
commit=0123456789abcdef0123456789abcdef01234567
mkdir -p $WORK/community/main/.github/workflows $WORK/community/index $WORK/cache/omniwm-catalog
print -r -- "env:
  OMNIWM_COMMIT: \"$commit\"
  PROGRAMS_MIN_OMNIWM: \"0.9.5\"" >$WORK/community/main/.github/workflows/catalog.yml
print -r -- '{"packages":[{"id":"o/r/styles/a","version":"1.0.0"},{"id":"o/r/flex/b","version":"1.0.0"}]}' \
    >$WORK/community/index/index.json
# The fake checker: notes its arguments and writes the result set below.
print -r -- '#!/bin/sh
echo "$@" >"$WORK/args"
[ -f "$(dirname "$2")/repo/styles/mullion/style.luau" ] || exit 1
mkdir -p "$4" && cp "$WORK/result.json" "$4/index.json"' >$WORK/cache/omniwm-catalog/$commit
chmod +x $WORK/cache/omniwm-catalog/$commit

run() { out=$(sh $ROOT/tools/community-check.sh 2>&1); code=$? }
has() { [[ $out == *"$1"* ]] && print yes || print no }

packages='{"id":"o/r/styles/a","version":"1.1.0"},{"id":"o/r/flex/b","version":"1.0.0"},{"id":"o/r/flex/c","version":"1.0.0"}'
print -r -- "{\"packages\":[$packages],\"skipped\":[]}" >$WORK/result.json
run
check "accepted: exit" $code 0
check "accepted: newer" "$(has 'o/r/styles/a 1.1.0 (Community lists 1.0.0)')" yes
check "accepted: same version" "$(has 'o/r/flex/b 1.0.0 (already listed')" yes
check "accepted: new" "$(has 'o/r/flex/c 1.0.0 (not listed yet)')" yes
check "accepted: programs floor" "$([[ $(<$WORK/args) == *'--programs-min-omniwm 0.9.5' ]] && print yes)" yes

print -r -- "{\"packages\":[$packages],\"skipped\":[{\"source\":\"o/r/flex/d\",\"reason\":\"No licence\"}]}" >$WORK/result.json
run
check "rejected: exit" $code 1
check "rejected: reason" "$(has 'REJECTED: o/r/flex/d: No licence')" yes

print -r -- '{"packages":[],"skipped":[]}' >$WORK/result.json
run
check "nothing found: exit" $code 1

rm $WORK/community/index/index.json
run
check "no catalog: exit" $code 1

finish community-check
