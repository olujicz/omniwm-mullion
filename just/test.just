# just test: the unit tests. Recipes run from the repository root.

set quiet
set working-directory := ".."

# Every test below
[default]
all: scripts swift

# tests/*.test.zsh and tests/*.test.luau; all run, and any failure fails the task
[script("zsh", "-f", "-u")]
scripts:
    failed=0
    # -f: without the user's .zshenv, here and in each test, as CI runs them.
    for t in tests/*.test.zsh; do zsh -f $t || failed=1; done
    if luau -h >/dev/null 2>&1; then
        zsh -f tests/sources.zsh || failed=1
        for t in tests/*.test.luau; do luau $t || failed=1; done
    else
        echo "test: Luau tests skipped (luau not installed)"
    fi
    exit $failed

# mullion-helper's Swift tests
[script]
swift:
    if ! xcode-select -p >/dev/null 2>&1; then
        echo "test: Swift tests skipped (needs the Command Line Tools)"
        exit 0
    fi
    swift test -q --package-path helper
