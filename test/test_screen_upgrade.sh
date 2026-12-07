#!/usr/bin/env bash
# The screenshot module reaches an existing install through the real install.sh / upgrade.sh (local tarballs):
# an install from before the module has no shell::screen::*, the upgrade adds it (functions, aliases, lazy cache) with no
# manual step, repeating the upgrade is harmless, and a downgrade removes the code but keeps the user's settings.
# The old tree is built from git history (OLD_REV, the last commit without the module); without that history (a
# shallow clone) the scenarios are skipped, not faked.
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly: they would write to your real HOME and ~/.gitconfig}/test/lib.sh"
T_BASE="${SHELL_TEST_RUN:-${TMPDIR:-/tmp}}"
T_HOME="$(mktemp -d "$T_BASE/home.XXXXXX")"
T_HOME="$(cd "$T_HOME" && pwd -P)"
export HOME="$T_HOME" SHELL="/bin/bash" NO_COLOR=1
export GIT_CONFIG_GLOBAL="$T_HOME/.gitconfig" GIT_CONFIG_NOSYSTEM=1
export SHELL_INSTALL_DIR="$T_HOME/shell"
export SHELL_INSTALLER_URL="file://$SHELL_TEST_ROOT/install.sh"
export SHELL_REPO_URL="file://$T_HOME/no-remote.git"
OLD_REV="414950a"
: >"$HOME/.bashrc"
: >"$HOME/.bash_profile"

mkdir -p "$T_HOME/stage-new/shell-master"
(cd "$SHELL_TEST_ROOT" && tar --exclude=.git -cf - src install.sh uninstall.sh upgrade.sh) | (cd "$T_HOME/stage-new/shell-master" && tar -xf -)
(cd "$T_HOME/stage-new" && tar -czf "$T_HOME/new.tar.gz" shell-master)

have_old=1
if git -C "$SHELL_TEST_ROOT" cat-file -e "$OLD_REV^{commit}" 2>/dev/null; then
	mkdir -p "$T_HOME/stage-old/shell-master"
	git -C "$SHELL_TEST_ROOT" archive "$OLD_REV" src install.sh uninstall.sh upgrade.sh | (cd "$T_HOME/stage-old/shell-master" && tar -xf -)
	(cd "$T_HOME/stage-old" && tar -czf "$T_HOME/old.tar.gz" shell-master)
else
	have_old=0
fi

install_from() { SHELL_ARCHIVE_URL="file://$T_HOME/$1.tar.gz" bash "$SHELL_TEST_ROOT/install.sh" >/dev/null 2>&1; }
upgrade_from() { SHELL_ARCHIVE_URL="file://$T_HOME/$1.tar.gz" bash "$SHELL_TEST_ROOT/upgrade.sh" 2>&1; }
# in a fresh shell that sources the installed copy
in_shell() {
	bash -c "export HOME='$HOME' NO_COLOR=1 SHELL_OS_TYPE=linux DISPLAY=:0; unset SHELL_DIR; . '$SHELL_INSTALL_DIR/src/shell.sh' >/dev/null 2>&1; $1" 2>&1
}

# a fresh install of the new tree
install_from new
t_rc "fresh: the module's files are installed" 0 test -f "$SHELL_INSTALL_DIR/src/screen/capture.sh"
t_eq "fresh: the library loads without errors" "0" "$(in_shell 'echo $SHELL_LOAD_ERRORS')"
t_has "fresh: shell::screen::capture works" "USAGE" "$(in_shell 'shell::screen::capture --help')"
t_has "fresh: the alias scapf is defined" "shell::screen::capture::full" "$(in_shell 'alias scapf')"
t_has "fresh: a dry run builds a command" "capture.png" "$(in_shell 'shell::screen::capture::full -n')"

if [ "$have_old" -eq 1 ]; then
	rm -rf "$SHELL_INSTALL_DIR" "$SHELL_INSTALL_DIR.bak"
	install_from old
	t_rc "old install: the module is not there" 1 test -d "$SHELL_INSTALL_DIR/src/screen"
	t_has "old install: no shell::screen::capture" "not found" "$(in_shell 'type shell::screen::capture')"
	t_eq "old install: the library loads" "0" "$(in_shell 'echo $SHELL_LOAD_ERRORS')"
	# user settings made before the module existed must not matter; make some after, to check the downgrade
	upgrade_from new >/dev/null
	t_eq "upgrade: exit status" "0" "$?"
	t_rc "upgrade: the module is installed" 0 test -f "$SHELL_INSTALL_DIR/src/screen/capture.sh"
	t_eq "upgrade: the library loads without errors" "0" "$(in_shell 'echo $SHELL_LOAD_ERRORS')"
	t_has "upgrade: shell::screen::capture works with no manual step" "USAGE" "$(in_shell 'shell::screen::capture --help')"
	t_has "upgrade: the alias is defined" "shell::screen::capture::full" "$(in_shell 'alias scapf')"
	t_has "upgrade: the lazy cache knows the module" "shell::screen::capture" "$(cat "$SHELL_INSTALL_DIR/.cache/lazy.sh" 2>/dev/null)"
	t_eq "upgrade: an existing function still works" "0" "$(in_shell 'shell::os::type >/dev/null; echo $?')"

	in_shell 'shell::screen::config::set format webp' >/dev/null
	t_eq "settings are saved under ~/.shell-config/screen" "webp" "$(in_shell 'shell::screen::config::get format')"
	t_rc "settings file exists" 0 test -f "$HOME/.shell-config/screen/screen.conf"

	# the same upgrade again
	out="$(upgrade_from new)"
	t_eq "upgrade twice: exit status" "0" "$?"
	t_has "upgrade twice: completes" "upgraded" "$out"
	t_has "upgrade twice: the module still works" "USAGE" "$(in_shell 'shell::screen::capture --help')"

	# downgrade: the code goes, the user's settings stay, the library still loads
	upgrade_from old >/dev/null
	t_rc "downgrade: the module's files are gone" 1 test -d "$SHELL_INSTALL_DIR/src/screen"
	t_eq "downgrade: the library loads" "0" "$(in_shell 'echo $SHELL_LOAD_ERRORS')"
	t_has "downgrade: no shell::screen::capture" "not found" "$(in_shell 'type shell::screen::capture')"
	t_eq "downgrade: the user's settings are kept" "format=webp" "$(cat "$HOME/.shell-config/screen/screen.conf")"
	# and back up again: the kept settings are used
	upgrade_from new >/dev/null
	t_eq "upgrade again: the kept settings are used" "webp" "$(in_shell 'shell::screen::config::get format')"
else
	printf '  NOTE: %s is not in this checkout (shallow clone?): the upgrade scenarios were skipped\n' "$OLD_REV"
fi

rm -rf "$SHELL_INSTALL_DIR" "$SHELL_INSTALL_DIR.bak" "$HOME/.shell-config"
t_done
