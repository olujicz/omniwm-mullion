#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Tests for the script the recipe flex/mullion-players reads the players
# with (READ), run with stand-ins: a player that hangs is left out, and the
# others are still read. When it runs: tests/flex-players.test.luau.
# Run: zsh tests/flex-players.test.zsh

setopt no_unset pipe_fail
ROOT=${0:A:h:h}
WORK=$(mktemp -d -t mullion-test) || exit 1
trap 'rm -rf $WORK' EXIT
source ${0:A:h}/lib.zsh

# The script between [[ and ]] after READ, with the stand-ins' paths and a
# limit of 1 second instead of 20.
recipe=$(<$ROOT/flex/mullion-players/init.luau)
script=${${recipe#*local READ = *\[\[}%%\]\]*}
check "a limit of 20 seconds" "$(grep -c "exec @ARGV' 20 " <<<$script)" "1"
script=${script/exec @ARGV\' 20 /exec @ARGV\' 1 }
script=${script//\/usr\/bin\/osascript/$WORK/osascript}
script=${script//\/Applications\/Spotifast.app\/Contents\/MacOS\/Spotifast/$WORK/spotifast}

mkdir -p $WORK/bin
# pgrep finds a player of this user's only with -U (another account's, in
# fast user switching, is not ours to ask).
print -r -- '#!/bin/sh
case "$*" in "-U $(id -u) "*) exit 0 ;; esac
exit 1' >|$WORK/bin/pgrep
print -r -- '#!/bin/sh
printf "playing\tNumb\tLinkin Park\n"' >|$WORK/spotifast
# Spotify hangs when the file hang is there. With the file quit, the players
# quit after pgrep saw them: a script that does not ask first launches them.
print -r -- '#!/bin/sh
if [ -e "$0.quit" ]; then
    case $2 in *" is running then "*) ;; *) echo "$2" >>"$0.launched" ;; esac
    exit 0
fi
case $2 in
*Spotify*) [ ! -e "$0.hang" ] || exec sleep 10; printf "paused\tOne \"two\"\tU2\n" ;;
*Music*) printf "playing\tCreep\tRadiohead\nplaying\tFake\tFake\n" ;;
esac' >|$WORK/osascript
chmod +x $WORK/bin/pgrep $WORK/spotifast $WORK/osascript

players() {
    PATH=$WORK/bin:/usr/bin:/bin /bin/sh -c $script mullion-players 2>/dev/null \
        | /usr/bin/jq -r '.players | map("\(.id) \(.playing) \(.title)") | join(", ")'
}
check "every player" "$(players)" 'spotifast true Numb, spotify false One "two", music true Creep'
: >|$WORK/osascript.hang
typeset -F SECONDS=0
check "a hung player is left out" "$(players)" 'spotifast true Numb, music true Creep'
check "within its limit" "$(( SECONDS < 8 ))" 1
rm $WORK/osascript.hang
: >|$WORK/osascript.quit
check "players that just quit are left out" "$(players)" 'spotifast true Numb'
check "and not launched" "$(cat $WORK/osascript.launched 2>/dev/null)" ""

finish flex-players
