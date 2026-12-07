STYLE   := mullion
SRC     := styles/$(STYLE)
SHELLD  := $(HOME)/.config/omniwm/shell
DEST    := $(SHELLD)/$(STYLE)
STAMP   := $(shell date +%Y-%m-%d-%H%M%S)
KEEP    := 5

.PHONY: check install uninstall

# Syntax check only: OmniShell resolves ../lib requires through the shell
# folder, the style and default/, which a static checker cannot follow. After
# installing, read `omniwmctl query shell-widgets` for load errors.
check:
	@sh tools/check.sh $(SRC)

install: check
	@if [ -e "$(DEST)" ]; then mkdir -p "$(SHELLD)/.backups" && mv "$(DEST)" "$(SHELLD)/.backups/$(STYLE)-$(STAMP)"; fi
	@ls -1d "$(SHELLD)/.backups/$(STYLE)-"* 2>/dev/null | sort -r | tail -n +$$(($(KEEP) + 1)) | while read -r old; do rm -rf "$$old"; done
	@rsync -a --exclude '.*' --exclude 'previews' --exclude 'widgets/mic/mic' "$(SRC)/" "$(DEST)/"
	@echo "Installed to $(DEST)"

uninstall:
	@if [ -e "$(DEST)" ]; then mkdir -p "$(SHELLD)/.backups" && mv "$(DEST)" "$(SHELLD)/.backups/$(STYLE)-$(STAMP)" && echo "Moved to $(SHELLD)/.backups/$(STYLE)-$(STAMP)"; fi
