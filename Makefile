STYLE   := mullion
SRC     := styles/$(STYLE)
OMNIWMD := $(HOME)/.config/omniwm
SHELLD  := $(OMNIWMD)/shell
DEST    := $(SHELLD)/$(STYLE)
BACKUPS := $(SHELLD)/.backups
# Development backups get their own prefix: OmniWM's gallery names its
# backups $(STYLE)-<date>, and pruning must never touch those.
PREFIX  := make-$(STYLE)-
STAMP   := $(shell date +%Y-%m-%d-%H%M%S)
KEEP    := 5
# The branch make install records in $(DEST)/.mullion-source (tools/switch.sh
# passes it, since its worktree has none checked out).
SOURCE_BRANCH ?= $(shell git rev-parse --abbrev-ref HEAD 2>/dev/null)
# make install APPROVE=1 (asks first) or APPROVE=unattended: see install.
# A git-ignored local.mk can set your own default, for example
# APPROVE ?= unattended; one given on the command line still wins.
LOCAL_MK ?= local.mk
-include $(LOCAL_MK)
APPROVE_MODE := $(if $(filter 1,$(APPROVE)),approve,$(if $(filter unattended,$(APPROVE)),unattended,check))
ifneq ($(filter-out 1 unattended,$(APPROVE)),)
$(error APPROVE must be 1 or unattended)
endif

# An empty STYLE would point DEST, and install's rsync --delete, at the
# whole shell folder.
ifeq ($(strip $(STYLE)),)
$(error STYLE must not be empty)
endif

.PHONY: check check-style check-swift community-check format lint lint-swift pin screenshots switch test test-scripts test-swift install uninstall

# check-style type-checks the style, the Luau tests and the Flex recipes
# against OmniWM's definitions (tools/check.sh); check-swift builds the
# helper and checks its format. CI runs the Luau and Swift halves apart.
check: lint lint-swift check-style check-swift

check-style:
	@sh tools/check.sh $(SRC) tests
	@sh tools/check.sh flex

check-swift:
	@if xcode-select -p >/dev/null 2>&1; then swift build -q --package-path helper \
		&& swift format lint --strict --recursive --configuration helper/.swift-format \
			helper/Package.swift helper/Sources helper/Tests; \
	else echo "check: Swift skipped (needs the Command Line Tools)"; fi

# Formats mullion-helper's Swift in place (helper/.swift-format).
format:
	@swift format --in-place --recursive --configuration helper/.swift-format \
		helper/Package.swift helper/Sources helper/Tests

# Runs OmniWM Community's own checker on the last commit (builds it the
# first time), to see before a push whether Community would list it. Not part
# of check: it needs the network.
community-check:
	@sh tools/community-check.sh

# The README and docs screenshots of the installed style, staged on a neutral
# desktop (tools/screenshots.sh). Takes over the screen for about 30 seconds.
screenshots:
	@sh tools/screenshots.sh $(OUT)

# After editing a file the helper's provider.zsh loads: its new SHA-256.
pin:
	@sh tools/pin.sh

# shellcheck for tools/*.sh and actionlint for the workflows, each skipped
# with a warning when not installed. The zsh tests are checked by running.
lint:
	@sh tools/pin.sh check
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck -x tools/*.sh; \
	else echo "lint: shell skipped (shellcheck not installed)"; fi
	@if command -v actionlint >/dev/null 2>&1; then actionlint; \
	else echo "lint: workflows skipped (actionlint not installed)"; fi

# mullion-helper's Swift: swiftlint (helper/.swiftlint.yml), skipped with a
# warning when it is not installed. The Swift format is checked in
# check-swift, with the toolchain's own swift-format.
lint-swift:
	@if command -v swiftlint >/dev/null 2>&1; then cd helper && swiftlint lint --strict --quiet; \
	else echo "lint: Swift skipped (swiftlint not installed)"; fi

# Every tests/*.test.zsh and tests/*.test.luau, then the helper's Swift
# tests; a missing tool (luau, Command Line Tools) skips its half with a
# warning. Every file runs; the target fails at the end if any did.
test: test-scripts test-swift

test-scripts:
	@failed=0; \
	for t in tests/*.test.zsh; do zsh $$t || failed=1; done; \
	if luau -h >/dev/null 2>&1; then zsh tests/sources.zsh || failed=1; \
	for t in tests/*.test.luau; do luau $$t || failed=1; done; \
	else echo "test: Luau tests skipped (luau not installed)"; fi; \
	exit $$failed

test-swift:
	@if xcode-select -p >/dev/null 2>&1; then swift test -q --package-path helper; \
	else echo "test: Swift tests skipped (needs the Command Line Tools)"; fi

# Backs up the installed copy, then updates it in place with rsync
# --delay-updates, so OmniShell never sees a partly copied file (moving the
# folder away made OmniShell lose components). tools/approve.sh carries the
# provider's approval forward (APPROVE=1 asks, APPROVE=unattended does not);
# pruning keeps the backup that holds the approved copy. tools/heal.sh
# reloads the profile either way. A gallery-installed copy is refused.
# The helper ships through Homebrew, so its Swift checks are not run here,
# and the tests are left to make test and CI, to keep installs quick.
install: lint check-style
	@if [ -e "$(DEST)/.omniwm-style.json" ]; then \
		echo "install: $(DEST) was installed from OmniWM's gallery; uninstall it there (or make uninstall) first" >&2; \
		exit 1; fi
	@mkdir -p "$(BACKUPS)"
	@if [ -e "$(DEST)" ]; then cp -Rp "$(DEST)" "$(BACKUPS)/$(PREFIX)$(STAMP)"; fi
	@rsync -a --delete --delay-updates --exclude '.*' --exclude 'previews' "$(SRC)/" "$(DEST)/"
	@printf 'branch=%s\ncommit=%s\n' "$(SOURCE_BRANCH)" "$$(git describe --always --dirty --exclude '*' 2>/dev/null)" >"$(DEST)/.mullion-source"
	@echo "Installed to $(DEST)"
	@status=0; sh tools/approve.sh $(APPROVE_MODE) "$(DEST)" "$(BACKUPS)" || status=$$?; \
		keep=$$(sh tools/approve.sh keep "$(DEST)" "$(BACKUPS)"); \
		ls -1d "$(BACKUPS)/$(PREFIX)"* 2>/dev/null | sort -r | tail -n +$$(($(KEEP) + 1)) \
			| while read -r old; do [ "$$old" = "$$keep" ] || rm -rf "$$old"; done; \
		sh tools/heal.sh $(STYLE) || { healed=$$?; [ "$$status" -ne 0 ] || status=$$healed; }; \
		sh tools/install-flex.sh install flex "$(OMNIWMD)" || { flexed=$$?; [ "$$status" -ne 0 ] || status=$$flexed; }; \
		exit $$status

# make switch TO=main|develop|<branch>|community|status: which Mullion is
# installed (tools/switch.sh).
switch:
	@sh tools/switch.sh $(TO)

# Switches OmniWM to its default style first when this one is in use, as
# tools/heal.sh does, so OmniShell is not left on a style that is gone;
# omniwmctl within a timeout (tools/ctl.sh), so a wedged OmniWM cannot hang it.
uninstall:
	@if [ -e "$(DEST)" ] && command -v omniwmctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1 \
		&& . tools/ctl.sh && ctl query shell-widgets 2>/dev/null \
			| jq -e --arg p "$(STYLE)" '.result.payload.profile == $$p' >/dev/null 2>&1; then \
		ctl shell profile default >/dev/null && echo "Switched OmniWM to the default style"; fi
	@if [ -e "$(DEST)" ]; then mkdir -p "$(BACKUPS)" && mv "$(DEST)" "$(BACKUPS)/$(PREFIX)$(STAMP)" && echo "Moved to $(BACKUPS)/$(PREFIX)$(STAMP)"; fi
	@sh tools/install-flex.sh uninstall flex "$(OMNIWMD)"
