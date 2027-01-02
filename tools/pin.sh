#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Copyright (C) 2026 olujicz
#
# Writes the SHA-256 of each file the Mullion helper loads into
# SOURCE_SHA256 in its provider.zsh, which uses a file only when they match.
# Run with just pin after editing one of them. pin.sh check only tells when
# one is out of date, which would stop the helper (just check scripts and
# just install run it). HELPER_DIR overrides the folder, for the tests.
set -eu
cd "${HELPER_DIR:-$(dirname "$0")/../styles/mullion/widgets/mullion-helper}"
for name in *.zsh *.awk *.jq; do
    [ "$name" = provider.zsh ] && continue
    grep -qE "^    $name [0-9a-f]+$" provider.zsh || {
        echo "pin.sh: $name is not in SOURCE_SHA256 in provider.zsh" >&2
        exit 1
    }
    sum=$(shasum -a 256 "$name" | cut -d' ' -f1)
    grep -qxF "    $name $sum" provider.zsh && continue
    if [ "${1:-}" = check ]; then
        echo "pin.sh: $name changed since its SHA-256 was taken: run just pin" >&2
        exit 1
    fi
    sed -i '' -E "s/^    $name [0-9a-f]+$/    $name $sum/" provider.zsh
done
