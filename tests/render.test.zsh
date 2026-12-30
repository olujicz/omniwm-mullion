#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Tests for tools/render.sh with a fake omniwmctl: it draws every widget and
# panel, passes over what has nothing to show, and fails on a mistake.
# Run: zsh tests/render.test.zsh

source ${0:A:h}/lib.zsh

export WORK
mkdir -p $WORK/bin
print -r -- '#!/bin/sh
if [ "$1" = query ]; then
    echo "{\"result\":{\"payload\":{\"profile\":\"$(cat "$WORK/profile")\"}}}"
    exit
fi
printf "%s\n" "$*" >>"$WORK/ran"
refuse() { printf "error: render_failed\n%s\n" "$1" >&2; exit 1; }
case "$3 ${5:-}" in
"mullion-tray ") refuse "The widget \"mullion-tray\" draws nothing with the sample values." ;;
"mullion-tray --popout") refuse "The widget \"mullion-tray\" has no popout." ;;
"clock ") [ ! -f "$WORK/broken" ] || refuse "clock/init.luau:3: attempt to index nil" ;;
esac
echo picture >"$4"
echo "84x84 pixels"
if [ "$3" = mullion-power ] && [ -f "$WORK/mistake" ]; then echo "ui.text: \"colour\" is not a property."; fi' >$WORK/bin/omniwmctl
chmod +x $WORK/bin/omniwmctl
export PATH=$WORK/bin:/usr/bin:/bin

out="$WORK/a folder"
render() { # the exit code; what it said is in $WORK/out
    rm -f $WORK/ran
    sh $ROOT/tools/render.sh $out >|$WORK/out 2>&1
    print -r -- $?
}
said() { grep -cF -- $1 $WORK/out }

print default >$WORK/profile
check "another style: refused" "$(render)" 1
check "another style: nothing drawn" "$([[ -e $WORK/ran ]] && print ran)" ""

print mullion >|$WORK/profile
mkdir -p $out
print old >$out/mullion-tray.png
check "draws" "$(render)" 0
for widget in $STYLE/widgets/*(/:t) workspaces; do
    check "$widget: bar and panel asked for" "$(grep -c "^shell render $widget " $WORK/ran)" 2
done
check "a panel's picture" "$(cat $out/clock-panel.png)" picture
check "nothing to show: listed" "$(said 'sample data: mullion-tray')" 1
check "nothing to show: no old picture" "$([[ -e $out/mullion-tray.png ]] && print there)" ""

touch $WORK/mistake
check "a mistake fails" "$(render)" 1
check "a mistake is named" "$(said 'mullion-power: ui.text: "colour" is not a property.')" 1
rm $WORK/mistake

touch $WORK/broken
check "a broken widget fails" "$(render)" 1
check "a broken widget is named" "$(said 'clock: clock/init.luau:3: attempt to index nil')" 1
check "the rest is still drawn" "$(cat $out/workspaces.png)" picture

finish render
