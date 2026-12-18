# just check: lint, type-check and build. Recipes run from the repository
# root.

set quiet
set working-directory := ".."

swift_sources := "helper/Package.swift helper/Sources helper/Tests"

# Every check below but community
[default]
all: scripts style swift

# Lint the tools and workflows: helper hashes, justfile format, shellcheck, actionlint
[script]
scripts:
    sh tools/pin.sh check
    for file in justfile just/*.just; do
        {{ quote(just_executable()) }} --justfile "$file" --fmt --check
    done
    if command -v shellcheck >/dev/null 2>&1; then
        shellcheck -x tools/*.sh
    else
        echo "lint: shell skipped (shellcheck not installed)"
    fi
    if command -v actionlint >/dev/null 2>&1; then
        actionlint
    else
        echo "lint: workflows skipped (actionlint not installed)"
    fi

# Type-check the style, Luau tests and Flex recipes against OmniWM's definitions
style:
    sh tools/check.sh styles/mullion tests
    sh tools/check.sh flex

# Build mullion-helper with warnings as errors, check its format, run SwiftLint
[script]
swift:
    if command -v swiftlint >/dev/null 2>&1; then
        (cd helper && swiftlint lint --strict --quiet)
    else
        echo "lint: Swift skipped (swiftlint not installed)"
    fi
    if ! xcode-select -p >/dev/null 2>&1; then
        echo "check: Swift skipped (needs the Command Line Tools)"
        exit 0
    fi
    swift build -q --package-path helper
    swift format lint --strict --recursive --configuration helper/.swift-format {{ swift_sources }}

# Would OmniWM Community accept the last commit? Publishes nothing; needs the network
community:
    sh tools/community-check.sh
