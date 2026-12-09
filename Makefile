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

.PHONY: check lint test install uninstall

# Type-checks the style laid over the installed OmniWM default style, also
# OmniWM's own files against the libs the style replaces, and checks its
# strings (see tools/check.sh); then builds mullion-helper (helper/) with
# warnings as errors. After installing, read
# `omniwmctl query shell-widgets` for load errors.
check: lint
	@sh tools/check.sh $(SRC)
	@if xcode-select -p >/dev/null 2>&1; then swift build -q --package-path helper -Xswiftc -warnings-as-errors; \
	else echo "check: Swift skipped (needs the Command Line Tools)"; fi

# The tools' own scripts: shellcheck and ruff, each skipped with a warning
# when it is not installed; and the syntax of the zsh tests (shellcheck
# cannot read zsh).
lint:
	@for t in tests/*.zsh; do zsh -n "$$t" || exit 1; done
	@if command -v shellcheck >/dev/null 2>&1; then shellcheck tools/*.sh; \
	else echo "lint: shell skipped (shellcheck not installed)"; fi
	@if command -v ruff >/dev/null 2>&1; then ruff check -q tools && ruff format -q --check tools; \
	else echo "lint: Python skipped (ruff not installed)"; fi

# Unit tests: the providers (tests/*.test.zsh: call links, the statusBar
# parser, the Calendar query, meeting alerts, device readings, AirPods
# actions, background reads, timeouts) and the Luau libraries
# (tests/*.test.luau: call links, shell values, batteries, menu bar tiles,
# slider drags, scroll steps), and mullion-helper's Swift tests (helper/),
# each skipped with a warning without its tool: luau (mise install reads the version
# from mise.toml) or the Command Line Tools.
test:
	@for t in tests/*.test.zsh; do zsh $$t || exit 1; done
	@if luau -h >/dev/null 2>&1; then for t in tests/*.test.luau; do luau $$t || exit 1; done; \
	else echo "test: Luau tests skipped (luau not installed)"; fi
	@if xcode-select -p >/dev/null 2>&1; then swift test -q --package-path helper; \
	else echo "test: Swift tests skipped (swift not installed)"; fi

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

uninstall:
	@if [ -e "$(DEST)" ]; then mkdir -p "$(BACKUPS)" && mv "$(DEST)" "$(BACKUPS)/$(PREFIX)$(STAMP)" && echo "Moved to $(BACKUPS)/$(PREFIX)$(STAMP)"; fi
