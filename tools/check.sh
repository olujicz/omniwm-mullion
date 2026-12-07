#!/bin/sh
# Parses every .luau file under the given folder; prints syntax errors, fails on any.
# Skipped with a warning when luau-lsp is not installed.
if ! command -v luau-lsp >/dev/null 2>&1; then
    echo "check: skipped (luau-lsp not installed)"
    exit 0
fi
errors=$(find "$1" -name '*.luau' -exec luau-lsp analyze --platform=standard {} + 2>&1 | grep 'SyntaxError')
if [ -n "$errors" ]; then
    printf '%s\n' "$errors"
    exit 1
fi
echo "check: ok"
