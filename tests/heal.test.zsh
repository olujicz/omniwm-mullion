#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Tests for tools/heal.sh: it reloads the profile only when a component is
# missing, and says so when OmniWM is left on another profile.
# Run: zsh tests/heal.test.zsh

source ${0:A:h}/lib.zsh

# A fake OmniWM: profile holds the active one, broken makes mullion lose a
# component until the next switch, refuse names a profile it won't switch to.
export WORK
mkdir $WORK/bin
print -r -- '#!/bin/sh
case "$1 $2" in
"query shell-widgets")
    error=null
    [ -e "$WORK/broken" ] && error="\"No component named live is installed\""
    printf "{\"result\":{\"payload\":{\"profile\":\"%s\",\"widgets\":[{\"error\":%s}]}}}\n" "$(cat "$WORK/profile")" "$error" ;;
"shell profile")
    echo "$3" >>"$WORK/switched"
    [ "$(cat "$WORK/refuse")" = "$3" ] && exit 1
    echo "$3" >"$WORK/profile"
    rm -f "$WORK/broken" ;;
esac' >$WORK/bin/omniwmctl
print -r -- '#!/bin/sh' >$WORK/bin/sleep
chmod +x $WORK/bin/*

heal() { # active refuse [broken]; sets code, profile, switched
    print -r -- $1 >$WORK/profile
    print -r -- $2 >$WORK/refuse
    rm -f $WORK/broken $WORK/switched
    [[ -z ${3:-} ]] || touch $WORK/broken
    PATH=$WORK/bin:$PATH sh $ROOT/tools/heal.sh mullion >$WORK/out 2>&1
    code=$?
    profile=$(<$WORK/profile)
    switched=
    [[ ! -e $WORK/switched ]] || switched=${(j: :)${(f)"$(<$WORK/switched)"}}
}

heal mullion none
check "nothing missing: no reload" "$code $switched" "0 "
heal default none broken
check "another profile: left alone" "$code $switched" "0 "
heal mullion none broken
check "missing: reloaded" "$code $profile $switched" "0 mullion default mullion"
heal mullion mullion broken
check "cannot switch back: fails" "$code $profile" "1 default"
check "cannot switch back: says how" "$(grep -c 'omniwmctl shell profile mullion' $WORK/out)" "1"
heal mullion default broken
check "cannot reload: fails, stays" "$code $profile $switched" "1 mullion default"

finish heal
