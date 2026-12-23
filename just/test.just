# just test: the unit tests. Recipes run from the repository root.

set quiet
set working-directory := ".."

# Every test below
[default]
all: scripts swift

# The zsh and the Luau tests; both run, and a failure in either fails the task
[script]
scripts:
    failed=0
    {{ quote(just_executable()) }} --justfile {{ quote(justfile()) }} test zsh || failed=1
    {{ quote(just_executable()) }} --justfile {{ quote(justfile()) }} test luau || failed=1
    exit $failed

# tests/*.test.zsh; all run, and any failure fails the task
[script("zsh", "-f", "-u")]
zsh:
    failed=0
    # -f: without the user's .zshenv, here and in each test, as CI runs them.
    for t in tests/*.test.zsh; do zsh -f $t || failed=1; done
    exit $failed

# tests/*.test.luau; all run, and any failure fails the task
[script("zsh", "-f", "-u")]
luau:
    if ! luau -h >/dev/null 2>&1; then
        echo "test: Luau tests skipped (luau not installed)"
        exit 0
    fi
    failed=0
    zsh -f tests/sources.zsh || failed=1
    for t in tests/*.test.luau; do luau $t || failed=1; done
    exit $failed

# mullion-helper's Swift tests
[script]
swift:
    if ! xcode-select -p >/dev/null 2>&1; then
        echo "test: Swift tests skipped (needs the Command Line Tools)"
        exit 0
    fi
    swift test -q --package-path helper
