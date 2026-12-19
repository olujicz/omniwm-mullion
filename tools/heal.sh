#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# After an install: if OmniShell lost a component of the style while its
# files changed ("No component named ... is installed"), switch to the default
# profile and back, which rescans the components. Touching the files or
# selecting the same profile again does not. Does nothing without omniwmctl
# or when the style is not the active profile.
profile=${1:?usage: heal.sh <profile>}
command -v omniwmctl >/dev/null 2>&1 || exit 0
jq=/usr/bin/jq
[ -x "$jq" ] || jq=$(command -v jq) || exit 0

# ctl: omniwmctl within a timeout; active_profile: OmniWM's active style.
# shellcheck source=tools/ctl.sh
. "$(dirname "$0")/ctl.sh"

# Read as JSON, so the check does not depend on how omniwmctl spaces it.
# Any "error" anywhere in the answer that names a missing component counts.
failed() {
    ctl query shell-widgets 2>/dev/null | "$jq" -e \
        'any(.. | objects | .error? | strings; startswith("No component named"))' >/dev/null 2>&1
}

[ "$(active_profile)" = "$profile" ] || exit 0
sleep 2 # let OmniShell pick up the changed files first
failed || exit 0
echo "OmniShell lost a component; reloading the $profile profile"
if ! ctl shell profile default >/dev/null; then
    echo "Could not reload it; see: omniwmctl query shell-widgets" >&2
    exit 1
fi
sleep 1
if ! ctl shell profile "$profile" >/dev/null; then
    echo "Could not switch back from the default profile; run: omniwmctl shell profile $profile" >&2
    exit 1
fi
sleep 2
if failed; then
    echo "Still missing after the reload; see: omniwmctl query shell-widgets" >&2
    exit 1
fi
