#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Tests for the Flex recipe's pods-control wrapper (flex/mullion-airpods,
# PODS): the /bin/sh script, read from the recipe, run with a pods-control
# stand-in, passes --device with the name in the helper's device file
# exactly as written, and nothing more without the file.
# Run: zsh tests/flex-airpods.test.zsh

source ${0:A:h}/lib.zsh

# The script between [[ and ]] in the recipe's PODS.
recipe=$(<$ROOT/flex/mullion-airpods/init.luau)
# The declaration, comments cut off and its lines joined.
check "PODS runs sh" "$(sed -E 's/--.*$//' <<<$recipe | tr -s ' \n' ' ' | grep -c -E '(^| )local PODS = \{ "/bin/sh", "-c", \[\[')" "1"
wrapper=${${recipe#*\[\[}%%\]\]*}
# Its first line puts Homebrew first on PATH, where a real pods-control may
# be: checked as text, then left out, so the stand-in is found.
check "Homebrew and ~/.local/bin on PATH" "${wrapper%%$'\n'*}" 'PATH="/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:$PATH"'
body=${wrapper#*$'\n'}

# pods-control stand-in: prints each argument in brackets.
mkdir -p $WORK/bin
print -r -- '#!/bin/sh
printf "[%s]" "$@"' >|$WORK/bin/pods-control
chmod +x $WORK/bin/pods-control

# Runs the wrapper as the recipe does: $0 pods-control, then the arguments.
pods() {
    HOME=$WORK/home PATH=$WORK/bin:/usr/bin:/bin /bin/sh -c $body pods-control "$@"
}

mkdir -p $WORK/home/Library/Caches/mullion
DEVICE=$WORK/home/Library/Caches/mullion/airpods-device
print -rn -- 'Zoe'"'"'s "Pods" Pro  2' >|$DEVICE
check "device file" "$(pods listening-mode set off)" \
    '[--device][Zoe'"'"'s "Pods" Pro  2][listening-mode][set][off]'
rm -f $DEVICE
check "no device file" "$(pods listening-mode set off)" '[listening-mode][set][off]'
: >|$DEVICE
check "empty device file" "$(pods conversation-awareness set on)" '[conversation-awareness][set][on]'

# The whole wrapper, PATH line included, finds a pods-control in
# ~/.local/bin (the helper's TOOL_DIRS) when PATH has none. The Homebrew
# folders are taken out, so a real pods-control there is not found first.
mkdir -p $WORK/home/.local/bin
print -r -- '#!/bin/sh
printf "local[%s]" "$@"' >|$WORK/home/.local/bin/pods-control
chmod +x $WORK/home/.local/bin/pods-control
check "~/.local/bin found" "$(HOME=$WORK/home PATH=/usr/bin:/bin /bin/sh -c ${wrapper/\/opt\/homebrew\/bin:\/usr\/local\/bin:/} pods-control status)" 'local[status]'

finish flex-airpods
