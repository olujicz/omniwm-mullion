# Mullion's development commands. Run `just` for the list, and
# `just help <command>` for one command's options. The tools they call are
# pinned in mise.toml: run `mise install` once, then activate mise in your
# shell or prefix commands with `mise exec --` (CONTRIBUTING.md, Tools and
# checks).

set minimum-version := "1.55.0"
set quiet

# A git-ignored local.env can set APPROVE (check, approve or unattended), what
# `just install` does without --approve or --unattended (CONTRIBUTING.md,
# Helper approval). APPROVE in the environment wins over the file, and a flag
# wins over both.
set dotenv-filename := "local.env"
set dotenv-load

import "just/shared.just"

APPROVE := env("APPROVE", "check")

# Lint, type-check and build: `just check` runs every part
[group("check")]
mod check "just/check.just"

# Run the tests: `just test` runs every part
[group("check")]
mod test "just/test.just"

alias i := install

# Show every command, or one command's options: just help install
[default]
[private]
[script]
help *command:
    if [ -z {{ quote(command) }} ]; then
        {{ quote(just_executable()) }} --justfile {{ quote(justfile()) }} --list --list-submodules --unsorted \
            --list-heading $'Usage: just <command> [options]\n\nCommands:\n'
        echo
        echo "Run one part of check or test with a space: just check style, just test swift."
        echo "See a command's options with just help <command>, for example: just help install"
    else
        {{ quote(just_executable()) }} --justfile {{ quote(justfile()) }} --usage {{ command }}
    fi

# Every check, then every test: what CI runs
[group("check")]
ci: check::all test::all

# Check, then install the style and Flex recipes (--approve | --unattended)
[arg("ask", long="approve", value="approve", help="Show the helper's diff and ask before carrying its approval forward")]
[arg("unattended", long, value="unattended", help="Carry the helper's approval forward without asking, for scripts")]
[group("install")]
install ask="" unattended="": (one-of ask unattended) check::scripts check::style
    sh tools/install.sh install {{ if unattended != "" { unattended } else if ask != "" { ask } else { APPROVE } }}

# Refuses --approve together with --unattended, before install's checks run
[private]
one-of ask unattended:
    {{ if ask != "" { if unattended != "" { error("pass --approve or --unattended, not both") } else { "true" } } else { "true" } }}

# Switch OmniWM to its default style if needed, then move the style to backups
[group("install")]
uninstall:
    sh tools/install.sh uninstall

# Install a local branch, or put back Community's copy: just switch main
[arg("BRANCH", help="main, develop, another local branch, or community for Community's copy")]
[group("install")]
switch BRANCH:
    sh tools/switch.sh {{ quote(BRANCH) }}

# Say which Mullion is installed: a branch, Community's copy, or none
[group("install")]
status:
    sh tools/switch.sh status

# Rebase develop onto main, run ci and push it; stops at a conflict
[group("develop")]
sync-develop:
    sh tools/sync-develop.sh

# Format the Luau (StyLua) and mullion-helper's Swift in place
[group("develop")]
format:
    stylua styles flex tests
    swift format --in-place --recursive --configuration helper/.swift-format {{ swift_sources }}

# A copy, not core.hooksPath: checking out someone's branch must not be able to
# add or change a hook.

# Check before each push from this clone and its worktrees; again after editing tools/pre-push.sh
[group("develop")]
[script]
hooks:
    hook=$(git rev-parse --git-path hooks)/pre-push
    if [ -e "$hook" ] && ! grep -q "just hooks" "$hook"; then
        echo "hooks: $hook is not Mullion's; move it away first" >&2
        exit 1
    fi
    mkdir -p "$(dirname "$hook")"
    install -m 755 tools/pre-push.sh "$hook"
    echo "hooks: installed $hook"

# Record the new SHA-256 of a file provider.zsh loads, after editing it
[group("develop")]
pin:
    sh tools/pin.sh

# Draw the installed widgets and panels to PNGs, to look them over (-o, --out DIR)
[arg("DIR", long="out", short="o", help="Folder for the PNGs, instead of $TMPDIR/mullion-widgets")]
[group("develop")]
render DIR="":
    sh tools/render.sh {{ if DIR == "" { "" } else { quote(DIR) } }}

# Retake the README and docs screenshots; takes over the screen for about a minute (-o, --out DIR)
[arg("DIR", long="out", short="o", help="Folder for the PNGs, instead of $TMPDIR/mullion-screenshots")]
[confirm("Take over the screen for about a minute?")]
[group("develop")]
screenshots DIR="":
    sh tools/screenshots.sh {{ if DIR == "" { "" } else { quote(DIR) } }}
