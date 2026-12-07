#!/usr/bin/env bash
# Data layout 2 (src/data grouped by domain) against the real install.sh / upgrade.sh, using local tarballs:
# fresh install, upgrade from the flat layout (also skipping versions), re-run, downgrade, a user-edited
# template, a missing data file, and a shell that was opened before the upgrade.
# The old layouts are built from git history (OLD_NEAR = last flat layout, OLD_FAR = older); without
# that history (a shallow clone) those scenarios are skipped, not faked.
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly: they would write to your real HOME and ~/.gitconfig}/test/lib.sh"
T_BASE="${SHELL_TEST_RUN:-${TMPDIR:-/tmp}}"
T_HOME="$(mktemp -d "$T_BASE/home.XXXXXX")"
T_HOME="$(cd "$T_HOME" && pwd -P)"
export HOME="$T_HOME" SHELL="/bin/bash" NO_COLOR=1
export GIT_CONFIG_GLOBAL="$T_HOME/.gitconfig" GIT_CONFIG_NOSYSTEM=1
export SHELL_INSTALL_DIR="$T_HOME/shell"
export SHELL_INSTALLER_URL="file://$SHELL_TEST_ROOT/install.sh"
export SHELL_REPO_URL="file://$T_HOME/no-remote.git"
OLD_NEAR="bc6d4db"
OLD_FAR="a3a6358"
CFG="$HOME/.shell-config/git/git-commit-messages.txt"
: >"$HOME/.bashrc"
: >"$HOME/.bash_profile"

# new_archive: the working tree, as a GitHub-style tarball.
mkdir -p "$T_HOME/stage-new/shell-master"
(cd "$SHELL_TEST_ROOT" && tar --exclude=.git -cf - src install.sh uninstall.sh upgrade.sh) | (cd "$T_HOME/stage-new/shell-master" && tar -xf -)
(cd "$T_HOME/stage-new" && tar -czf "$T_HOME/new.tar.gz" shell-master)

# old_archive <name> <rev>: the tree of <rev> as a tarball; fails when the revision is unavailable.
old_archive() {
	git -C "$SHELL_TEST_ROOT" cat-file -e "$2^{commit}" 2>/dev/null || return 1
	mkdir -p "$T_HOME/stage-$1/shell-master"
	git -C "$SHELL_TEST_ROOT" archive "$2" src install.sh uninstall.sh upgrade.sh | (cd "$T_HOME/stage-$1/shell-master" && tar -xf -) || return 1
	(cd "$T_HOME/stage-$1" && tar -czf "$T_HOME/$1.tar.gz" shell-master)
}
have_old=1
old_archive near "$OLD_NEAR" && old_archive far "$OLD_FAR" || have_old=0

fresh() { rm -rf "$SHELL_INSTALL_DIR" "$SHELL_INSTALL_DIR.bak" "$HOME/.shell-config"; }
install_from() { SHELL_ARCHIVE_URL="file://$T_HOME/$1.tar.gz" bash "$SHELL_TEST_ROOT/install.sh" >/dev/null 2>&1; }
upgrade_from() { SHELL_ARCHIVE_URL="file://$T_HOME/$1.tar.gz" bash "$SHELL_TEST_ROOT/upgrade.sh" 2>&1; }
D="$SHELL_INSTALL_DIR/src/data"
GROUPED="function/catalog.awk function/doc.awk function/preview.sh git/git-commit-messages.txt zsh/history.awk zsh/hook.awk zsh/process.awk zsh/ssh-block.awk"
FLAT="function-catalog.awk function-doc.awk function-preview.sh git-commit-messages.txt zsh-history.awk zsh-hook.awk zsh-process.awk zsh-ssh-block.awk"
# words <list>: one word per line (zsh does not split an unquoted variable, so never rely on it).
words() { printf '%s\n' "$1" | tr ' ' '\n'; }
missing_of() { # <list>: those that are not files under $D
	local f out=""
	while IFS= read -r f; do [ -f "$D/$f" ] || out="$out $f"; done < <(words "$1")
	printf '%s' "$out"
}
present_of() { # <list>: those that are files under $D
	local f out=""
	while IFS= read -r f; do [ -f "$D/$f" ] && out="$out $f"; done < <(words "$1")
	printf '%s' "$out"
}
loads() { # the installed copy loads and resolves a stale (flat) path
	bash -c "export HOME='$HOME' NO_COLOR=1; unset SHELL_DIR; . '$SHELL_INSTALL_DIR/src/shell.sh'; echo \$SHELL_LOAD_ERRORS; _shell::data::resolve '$D/zsh-hook.awk'" 2>/dev/null
}

# 1. fresh install of the new layout
fresh
install_from new
t_eq "fresh: every data file is in its group" "" "$(missing_of "$GROUPED")"
t_eq "fresh: no flat file is shipped" "" "$(present_of "$FLAT")"
t_eq "fresh: layout file says 2" "2" "$(cat "$D/.layout")"
t_rc "fresh: the commit templates are installed to ~/.shell-config" 0 cmp -s "$D/git/git-commit-messages.txt" "$CFG"
t_eq "fresh: the library loads, a stale flat path still resolves" "0
$D/zsh/hook.awk" "$(loads)"

# 6. a template edited by the user survives an upgrade (kept as .bak, never lost)
printf 'my own edit\n' >"$CFG"
install_from new
t_rc "edited template: replaced by the shipped one" 0 cmp -s "$D/git/git-commit-messages.txt" "$CFG"
t_eq "edited template: the user's text is kept in .bak" "my own edit" "$(cat "$CFG.bak")"

# 7. a missing data file is reported by the consumer, not hidden
rm -f "$D/zsh/hook.awk"
out="$(bash -c "export HOME='$HOME' NO_COLOR=1; unset SHELL_DIR; . '$SHELL_INSTALL_DIR/src/shell.sh'; _shell::zsh::install::awk dir '$HOME'" 2>&1 </dev/null)"
t_has "missing file: the consumer names the missing path" "Missing $D/zsh/hook.awk" "$out"

# 3 (re-run) and 4 (idempotent): installing the same layout twice leaves it complete
fresh
install_from new
install_from new
t_eq "re-run: every data file is still in its group" "" "$(missing_of "$GROUPED")"
out="$(upgrade_from new)"
t_eq "re-run: upgrade exits 0" "0" "$?"
t_eq "re-run: still complete after upgrade.sh" "" "$(missing_of "$GROUPED")"

if [ "$have_old" -eq 1 ]; then
	# 2. upgrade from the previous (flat) layout
	fresh
	install_from near
	t_eq "old layout: flat files are installed" "" "$(missing_of "$FLAT")"
	t_rc "old layout: the template reached ~/.shell-config" 0 test -f "$CFG"
	# A shell opened before the upgrade holds the old paths.
	pre_hook="$D/zsh-hook.awk"
	upgrade_from new >/dev/null
	t_eq "upgrade: every data file is in its group" "" "$(missing_of "$GROUPED")"
	t_eq "upgrade: no flat leftover in the installed tree" "" "$(present_of "$FLAT")"
	t_rc "upgrade: the old install is kept as .bak" 0 test -f "$SHELL_INSTALL_DIR.bak/src/data/zsh-hook.awk"
	t_rc "upgrade: the template in ~/.shell-config matches the shipped one" 0 cmp -s "$D/git/git-commit-messages.txt" "$CFG"
	t_eq "upgrade: a path held by a shell opened before the upgrade still resolves" "$D/zsh/hook.awk" "$(bash -c ". '$SHELL_INSTALL_DIR/src/shell.sh' >/dev/null 2>&1; _shell::data::resolve '$pre_hook'")"

	# upgrade again: nothing to do
	out="$(upgrade_from new)"
	t_eq "upgrade twice: exit 0" "0" "$?"
	t_eq "upgrade twice: still complete" "" "$(missing_of "$GROUPED")"

	# 3. upgrade across several old versions (skipping the near one)
	fresh
	install_from far
	upgrade_from new >/dev/null
	t_eq "skipping versions: every data file is in its group" "" "$(missing_of "$GROUPED")"

	# 5. downgrade after migrating: the old layout comes back whole, and the template still installs
	upgrade_from near >/dev/null
	t_eq "downgrade: the flat layout is back" "" "$(missing_of "$FLAT")"
	t_rc "downgrade: install.sh found the flat template" 0 test -f "$CFG"
else
	printf '  NOTE: %s/%s not in this checkout (shallow clone?): the old-layout upgrade scenarios were skipped\n' "$OLD_NEAR" "$OLD_FAR"
fi

fresh
t_done
