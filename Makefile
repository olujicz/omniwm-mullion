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

.PHONY: check test install uninstall

# Type-checks the style laid over the installed OmniWM default style and
# checks its strings (see tools/check.sh). After installing, read
# `omniwmctl query shell-widgets` for load errors.
check:
	@sh tools/check.sh $(SRC)

# Unit tests: the helper provider (call links, the statusBar parser, the
# Calendar query, meeting alerts, background reads, timeouts) and the Luau
# call-link matching, skipped with a warning without luau (mise install
# reads the version from mise.toml).
test:
	@zsh tests/helper.test.zsh
	@if luau -h >/dev/null 2>&1; then luau tests/links.test.luau; \
	else echo "test: Luau tests skipped (luau not installed)"; fi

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
