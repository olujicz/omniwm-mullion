STYLE   := mullion
SRC     := styles/$(STYLE)
SHELLD  := $(HOME)/.config/omniwm/shell
DEST    := $(SHELLD)/$(STYLE)
# Hidden, so OmniShell never reads the half-copied folder as a profile.
STAGE   := $(SHELLD)/.$(STYLE)-staging
BACKUPS := $(SHELLD)/.backups
# Development backups get their own prefix: OmniWM's gallery names its
# backups $(STYLE)-<date>, and pruning must never touch those.
PREFIX  := make-$(STYLE)-
STAMP   := $(shell date +%Y-%m-%d-%H%M%S)
KEEP    := 5

.PHONY: check install uninstall

# Type-checks the style laid over the installed OmniWM default style and
# checks its strings (see tools/check.sh). After installing, read
# `omniwmctl query shell-widgets` for load errors.
check:
	@sh tools/check.sh $(SRC)

# Copies into a hidden staging folder first, then swaps it in with two
# renames, so OmniShell never sees a missing or partly copied style.
install: check
	@rm -rf "$(STAGE)"
	@rsync -a --exclude '.*' --exclude 'previews' "$(SRC)/" "$(STAGE)/"
	@mkdir -p "$(BACKUPS)"
	@if [ -e "$(DEST)" ]; then mv "$(DEST)" "$(BACKUPS)/$(PREFIX)$(STAMP)"; fi
	@mv "$(STAGE)" "$(DEST)"
	@ls -1d "$(BACKUPS)/$(PREFIX)"* 2>/dev/null | sort -r | tail -n +$$(($(KEEP) + 1)) | while read -r old; do rm -rf "$$old"; done
	@echo "Installed to $(DEST)"

uninstall:
	@if [ -e "$(DEST)" ]; then mkdir -p "$(BACKUPS)" && mv "$(DEST)" "$(BACKUPS)/$(PREFIX)$(STAMP)" && echo "Moved to $(BACKUPS)/$(PREFIX)$(STAMP)"; fi
