#!/bin/sh
# After an install: if OmniShell lost a component of the style while its
# files changed ("No component named ... is installed"), switch to the default
# profile and back, which rescans the components. Touching the files or
# selecting the same profile again does not. Does nothing without omniwmctl
# or when the style is not the active profile.
profile=${1:?usage: heal.sh <profile>}
command -v omniwmctl >/dev/null 2>&1 || exit 0

failed() {
    omniwmctl query shell-widgets 2>/dev/null |
        grep -q '"error" : "No component named'
}

omniwmctl query shell-widgets 2>/dev/null | grep -q "\"profile\" : \"$profile\"" || exit 0
sleep 2 # let OmniShell pick up the changed files first
failed || exit 0
echo "OmniShell lost a component; reloading the $profile profile"
omniwmctl shell profile default >/dev/null
sleep 1
omniwmctl shell profile "$profile" >/dev/null
sleep 2
if failed; then
    echo "Still missing after the reload; see: omniwmctl query shell-widgets" >&2
    exit 1
fi
