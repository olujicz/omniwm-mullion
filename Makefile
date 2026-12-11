STYLE   := mullion
SRC     := styles/$(STYLE)
SHELLD  := $(HOME)/.config/omniwm/shell
DEST    := $(SHELLD)/$(STYLE)
BACKUPS := $(SHELLD)/.backups
# Development backups get their own prefix: OmniWM's gallery names its
# backups $(STYLE)-<date>, and pruning must never touch those.
PREFIX  := make-$(STYLE)-
STAMP   := $(shell date +%Y-%m-%d-%H%M%S)
KEEP    := 5

# An empty STYLE would point DEST, and install's rsync --delete, at the
# whole shell folder.
ifeq ($(strip $(STYLE)),)
$(error STYLE must not be empty)
endif

.PHONY: check check-style check-swift format lint test test-scripts test-swift install uninstall

# Type-checks the style laid over the installed OmniWM default style, also
# OmniWM's own files against the libs the style replaces, and the Luau tests,
# and checks its strings (see tools/check.sh); then builds mullion-helper
# (helper/) with warnings as errors and checks its format with the
# toolchain's swift-format (helper/.swift-format). After installing, read
# `omniwmctl query shell-widgets` for load errors. check-style and
# check-swift run each half on its own (CI runs them in separate jobs).
check: lint check-style check-swift

check-style:
	@sh tools/check.sh $(SRC) tests

check-swift:
	@if xcode-select -p >/dev/null 2>&1; then swift build -q --package-path helper -Xswiftc -warnings-as-errors \
		&& swift format lint --strict --recursive --configuration helper/.swift-format \
			helper/Package.swift helper/Sources helper/Tests; \
	else echo "check: Swift skipped (needs the Command Line Tools)"; fi

# Formats mullion-helper's Swift in place (helper/.swift-format).
format:
	@swift format --in-place --recursive --configuration helper/.swift-format \
		helper/Package.swift helper/Sources helper/Tests

# The tools' own scripts: shellcheck, the GitHub workflows: actionlint, and
# mullion-helper's Swift: swiftlint (helper/.swiftlint.yml), each skipped
# with a warning when it is not installed; and the syntax of the zsh tests
# (shellcheck cannot read zsh). The Swift format is checked in check-swift,
# with the toolchain's own swift-format.
lint:
	@for t in tests/*.zsh; do zsh -n "$$t" || exit 1; done
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck -x tools/*.sh; \
	else echo "lint: shell skipped (shellcheck not installed)"; fi
	@if command -v actionlint >/dev/null 2>&1; then actionlint; \
	else echo "lint: workflows skipped (actionlint not installed)"; fi
	@if command -v swiftlint >/dev/null 2>&1; then cd helper && swiftlint lint --strict --quiet; \
	else echo "lint: Swift skipped (swiftlint not installed)"; fi

# Unit tests: every tests/*.test.zsh (the helper provider and its AirPods
# actions: call links, the statusBar parser, the Calendar query, meeting
# alerts, device readings, background reads, timeouts), every
# tests/*.test.luau (the Luau libraries: call links, the agenda, shell
# values, batteries, menu bar tiles, slider drags, scroll steps), and
# mullion-helper's Swift tests (helper/), each skipped with a warning
# without its tool: luau (mise install reads the version from mise.toml) or
# the Command Line Tools. Every test file runs, a failing one or not; the
# target fails at the end if any did. test-scripts and test-swift run each
# half on its own (CI runs them in separate jobs).
test: test-scripts test-swift

test-scripts:
	@failed=0; \
	for t in tests/*.test.zsh; do zsh $$t || failed=1; done; \
	if luau -h >/dev/null 2>&1; then for t in tests/*.test.luau; do luau $$t || failed=1; done; \
	else echo "test: Luau tests skipped (luau not installed)"; fi; \
	exit $$failed

test-swift:
	@if xcode-select -p >/dev/null 2>&1; then swift test -q --package-path helper; \
	else echo "test: Swift tests skipped (needs the Command Line Tools)"; fi

# Backs up the installed copy, then updates it in place: only changed files
# are written, each into a hidden temporary file that is renamed into place
# at the end (--delay-updates), so OmniShell never sees a partly copied file.
# The folder itself stays put: moving it away and back made OmniShell lose a
# component now and then ("No component named mic is installed"), which then
# showed a warning sign in the bar that opens the component's source.
# tools/heal.sh reloads the profile if that happens anyway.
install: check test
	@mkdir -p "$(BACKUPS)"
	@if [ -e "$(DEST)" ]; then cp -Rp "$(DEST)" "$(BACKUPS)/$(PREFIX)$(STAMP)"; fi
	@rsync -a --delete --delay-updates --exclude '.*' --exclude 'previews' "$(SRC)/" "$(DEST)/"
	@ls -1d "$(BACKUPS)/$(PREFIX)"* 2>/dev/null | sort -r | tail -n +$$(($(KEEP) + 1)) | while read -r old; do rm -rf "$$old"; done
	@echo "Installed to $(DEST)"
	@sh tools/heal.sh $(STYLE)

# Switches OmniWM to its default style first when this one is in use, as
# tools/heal.sh does, so OmniShell is not left on a style that is gone;
# omniwmctl within a timeout (tools/ctl.sh), so a wedged OmniWM cannot hang it.
uninstall:
	@if [ -e "$(DEST)" ] && command -v omniwmctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1 \
		&& . tools/ctl.sh && ctl query shell-widgets 2>/dev/null \
			| jq -e --arg p "$(STYLE)" '.result.payload.profile == $$p' >/dev/null 2>&1; then \
		ctl shell profile default >/dev/null && echo "Switched OmniWM to the default style"; fi
	@if [ -e "$(DEST)" ]; then mkdir -p "$(BACKUPS)" && mv "$(DEST)" "$(BACKUPS)/$(PREFIX)$(STAMP)" && echo "Moved to $(BACKUPS)/$(PREFIX)$(STAMP)"; fi
