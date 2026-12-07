#!/usr/bin/env bash
# install.sh / uninstall.sh against a local tarball (no network).
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly: they would write to your real HOME and ~/.gitconfig}/test/lib.sh"
T_BASE="${SHELL_TEST_RUN:-${TMPDIR:-/tmp}}"
T_HOME="$(mktemp -d "$T_BASE/home.XXXXXX")"
T_HOME="$(cd "$T_HOME" && pwd -P)" # canonical path (macOS: /var -> /private/var)
export HOME="$T_HOME"

# install.sh hooks bash users into ~/.bash_profile on macOS (Terminal starts bash as a
# login shell) and ~/.bashrc elsewhere. Tests must expect the same.
if [ "$(uname -s)" = "Darwin" ]; then PROFILE="$HOME/.bash_profile"; else PROFILE="$HOME/.bashrc"; fi

# Build a GitHub-style archive: everything under a "<repo>-<branch>/" prefix.
stage="$T_HOME/stage"
mkdir -p "$stage/shell-master"
(cd "$SHELL_TEST_ROOT" && tar --exclude=.git -cf - src install.sh uninstall.sh upgrade.sh) | (cd "$stage/shell-master" && tar -xf -)
(cd "$stage" && tar -czf "$T_HOME/shell.tar.gz" shell-master)
export SHELL_ARCHIVE_URL="file://$T_HOME/shell.tar.gz"
export SHELL_INSTALL_DIR="$T_HOME/shell"
export SHELL="/bin/bash"
: >"$PROFILE"

# A local "remote" with tags, so version lookups never touch the network (install.sh reads SHELL_REPO_URL).
remote="$T_HOME/remote.git"
work="$T_HOME/remote-work"
export GIT_CONFIG_GLOBAL="$T_HOME/.gitconfig" GIT_CONFIG_NOSYSTEM=1
git init -q --bare "$remote"
git init -q -b master "$work"
git -C "$work" config user.email t@example.com
git -C "$work" config user.name t
for v in v1.0.0 v1.1.0 v2.0.0-rc1; do
	echo "$v" >"$work/marker"
	git -C "$work" add marker
	git -C "$work" commit -q -m "release $v"
	git -C "$work" tag "$v"
done
echo head >"$work/marker"
git -C "$work" commit -q -am "master after v2.0.0-rc1"
git -C "$work" push -q "$remote" master --tags
export SHELL_REPO_URL="file://$T_HOME/no-remote.git"            # until the version tests: master is recorded as master@unknown, so every install really installs
export SHELL_INSTALLER_URL="file://$SHELL_TEST_ROOT/install.sh" # upgrade.sh fetches the installer: use this checkout, not GitHub
master_sha="$(git -C "$work" rev-parse --short=7 HEAD)"

# tag_archive <tag>: a GitHub-style tarball of the library whose src/MARKER names the version it stands for.
tag_archive() {
	local d="$T_HOME/stage-$1"
	mkdir -p "$d/shell-$1"
	(cd "$stage/shell-master" && tar -cf - .) | (cd "$d/shell-$1" && tar -xf -)
	printf '%s\n' "$1" >"$d/shell-$1/src/MARKER"
	(cd "$d" && tar -czf "$T_HOME/$1.tar.gz" "shell-$1")
}
for v in v1.0.0 v1.1.0 v2.0.0-rc1; do tag_archive "$v"; done

bash "$SHELL_TEST_ROOT/install.sh" >/dev/null 2>&1
t_eq "install: exit 0" "0" "$?"
t_rc "install: src/shell.sh present" 0 test -f "$SHELL_INSTALL_DIR/src/shell.sh"
t_eq "install: profile hook added once" "1" "$(grep -c 'src/shell.sh' "$PROFILE")"
bash "$SHELL_TEST_ROOT/install.sh" >/dev/null 2>&1
t_eq "install: idempotent profile hook" "1" "$(grep -c 'src/shell.sh' "$PROFILE")"
t_rc "install: previous version kept as .bak" 0 test -d "$SHELL_INSTALL_DIR.bak"
t_eq "install: no staging dirs left" "0" "$(find "$T_HOME" -maxdepth 1 -name '.shell-install.*' | wc -l | tr -d ' ')"

# Installed copy must load by itself.
out="$(bash -c "export HOME='$HOME' NO_COLOR=1; unset SHELL_DIR; . '$SHELL_INSTALL_DIR/src/shell.sh'; echo \$SHELL_LOAD_ERRORS; shell::os::type" 2>&1)"
t_eq "installed copy loads without errors" "0
$(uname -s | tr '[:upper:]' '[:lower:]' | sed 's/darwin/macos/')" "$out"

# --- the git commit message templates are copied to ~/.shell-config/git ----------------------------------
tpl_src="$SHELL_TEST_ROOT/src/data/git/git-commit-messages.txt"
tpl_dst="$HOME/.shell-config/git/git-commit-messages.txt"
t_rc "install: the templates are copied to ~/.shell-config/git" 0 test -f "$tpl_dst"
t_rc "install: ...identical to the repository's file" 0 cmp -s "$tpl_src" "$tpl_dst"
t_eq "install: ...in a private directory (700)" "1" "$(find "$HOME/.shell-config/git" -maxdepth 0 -perm 700 | wc -l | tr -d ' ')"
t_rc "install: ...with no backup, nothing was there before" 1 test -e "$tpl_dst.bak"
t_eq "install: ...and no temporary file left behind" "0" "$(find "$HOME/.shell-config/git" -name '*.tmp.*' | wc -l | tr -d ' ')"

out="$(bash "$SHELL_TEST_ROOT/install.sh" 2>&1)"
t_has "install: names the file it installed" "Commit message templates: $tpl_dst" "$out"
t_rc "install again: still identical" 0 cmp -s "$tpl_src" "$tpl_dst"
t_rc "install again: an identical file is not backed up" 1 test -e "$tpl_dst.bak"

# an upgrade replaces a copy that was edited by hand, and keeps what it replaced
printf '\n# edited by hand\n' >>"$tpl_dst"
printf '[Mine]\n:tada:|chore|celebrate with a template of my own\n' >"$HOME/.shell-config/git/git-commit-messages.user.txt"
user_before="$(cat "$HOME/.shell-config/git/git-commit-messages.user.txt")"
bash "$SHELL_TEST_ROOT/install.sh" >/dev/null 2>&1
t_eq "upgrade: exit 0" "0" "$?"
t_rc "upgrade: the file is the repository's again" 0 cmp -s "$tpl_src" "$tpl_dst"
t_has "upgrade: the hand edit is kept in the backup" "# edited by hand" "$(cat "$tpl_dst.bak")"
t_eq "upgrade: your own template file is never touched" "$user_before" "$(cat "$HOME/.shell-config/git/git-commit-messages.user.txt")"
rm -f "$tpl_dst.bak" "$HOME/.shell-config/git/git-commit-messages.user.txt"

# the library reads the installed copy, not the one inside the installation
printf '[Installed Copy]\n:rocket:|ci|trigger the pipeline from the installed copy\n' >"$tpl_dst"
out="$(bash -c "export HOME='$HOME' NO_COLOR=1; unset SHELL_DIR SHELL_CONFIG_DIR; . '$SHELL_INSTALL_DIR/src/shell.sh'; _shell::git::commit::message::scan categories" 2>&1)"
t_eq "the library reads ~/.shell-config/git/git-commit-messages.txt" "Installed Copy" "$out"
rm -f "$tpl_dst"
out="$(bash -c "export HOME='$HOME' NO_COLOR=1; unset SHELL_DIR SHELL_CONFIG_DIR; . '$SHELL_INSTALL_DIR/src/shell.sh'; _shell::git::commit::message::scan categories | head -n 1" 2>&1)"
t_eq "without the installed copy it reads the one inside the installation" "CI/CD Pipeline Triggers" "$out"
bash "$SHELL_TEST_ROOT/install.sh" >/dev/null 2>&1
t_rc "install: restores the deleted copy" 0 cmp -s "$tpl_src" "$tpl_dst"

# SHELL_CONFIG_DIR moves it
alt="$HOME/alt-config"
SHELL_CONFIG_DIR="$alt" bash "$SHELL_TEST_ROOT/install.sh" >/dev/null 2>&1
t_rc "install: SHELL_CONFIG_DIR is honoured" 0 cmp -s "$tpl_src" "$alt/git/git-commit-messages.txt"

# a copy that cannot be made never breaks the installation
: >"$HOME/not-a-dir"
out="$(SHELL_CONFIG_DIR="$HOME/not-a-dir/config" bash "$SHELL_TEST_ROOT/install.sh" 2>&1)"
t_eq "install: a failed copy is not fatal (exit 0)" "0" "$(
	SHELL_CONFIG_DIR="$HOME/not-a-dir/config" bash "$SHELL_TEST_ROOT/install.sh" >/dev/null 2>&1
	echo $?
)"
t_has "install: ...but it says so and where the fallback is" "Could not copy the commit message templates" "$out"
t_rc "install: ...and the installation is complete" 0 test -f "$SHELL_INSTALL_DIR/src/shell.sh"

# A broken download must leave the existing installation untouched.
echo "not a tarball" >"$T_HOME/bad.tar.gz"
before="$(cat "$SHELL_INSTALL_DIR/src/shell.sh" | wc -c)"
SHELL_ARCHIVE_URL="file://$T_HOME/bad.tar.gz" bash "$SHELL_TEST_ROOT/install.sh" >/dev/null 2>&1
t_eq "bad archive: install fails" "1" "$?"
t_eq "bad archive: existing install untouched" "$before" "$(cat "$SHELL_INSTALL_DIR/src/shell.sh" | wc -c)"
SHELL_ARCHIVE_URL="file://$T_HOME/missing.tar.gz" bash "$SHELL_TEST_ROOT/install.sh" >/dev/null 2>&1
t_eq "missing archive: install fails" "1" "$?"
t_rc "missing archive: existing install untouched" 0 test -f "$SHELL_INSTALL_DIR/src/shell.sh"

# Refuses dangerous locations.
SHELL_INSTALL_DIR="$HOME" bash "$SHELL_TEST_ROOT/install.sh" >/dev/null 2>&1
t_eq "install refuses \$HOME" "1" "$?"

# --- version-aware install / upgrade / downgrade -----------------------------------------------------------
ver() { head -n 1 "$SHELL_INSTALL_DIR/.version" 2>/dev/null; }
marker() { head -n 1 "$SHELL_INSTALL_DIR/src/MARKER" 2>/dev/null; }
tar_of() { printf 'file://%s/%s.tar.gz' "$T_HOME" "$1"; }
fresh() { rm -rf "$SHELL_INSTALL_DIR" "$SHELL_INSTALL_DIR.bak"; }

export SHELL_REPO_URL="file://$remote"

# no version: master, recorded as master@<short-sha>
fresh
bash "$SHELL_TEST_ROOT/install.sh" >/dev/null 2>&1
t_eq "install (no version): exit 0" "0" "$?"
t_eq "install (no version): recorded as master@<short-sha>" "master@$master_sha" "$(ver)"
out="$(bash "$SHELL_TEST_ROOT/install.sh" 2>&1)"
t_eq "install (no version) again: exit 0" "0" "$?"
t_has "install (no version) again: already up to date" "already up to date (master@$master_sha)" "$out"

# a valid tag, with and without the leading v
fresh
out="$(SHELL_ARCHIVE_URL="$(tar_of v1.0.0)" bash "$SHELL_TEST_ROOT/install.sh" v1.0.0 2>&1)"
t_eq "install v1.0.0: exit 0" "0" "$?"
t_eq "install v1.0.0: recorded" "v1.0.0" "$(ver)"
t_eq "install v1.0.0: the content of that tag" "v1.0.0" "$(marker)"
t_has "install v1.0.0: says what it installed" "shell installed (v1.0.0)" "$out"
fresh
SHELL_ARCHIVE_URL="$(tar_of v1.0.0)" bash "$SHELL_TEST_ROOT/install.sh" 1.0.0 >/dev/null 2>&1
t_eq "install 1.0.0 (no v): normalized to the tag v1.0.0" "v1.0.0" "$(ver)"
fresh
SHELL_ARCHIVE_URL="$(tar_of v2.0.0-rc1)" bash "$SHELL_TEST_ROOT/install.sh" 2.0.0-rc1 >/dev/null 2>&1
t_eq "install 2.0.0-rc1: pre-release tags work" "v2.0.0-rc1" "$(ver)"

# invalid or nonexistent: non-zero, clear message, nothing changed
fresh
for bad in v1 1.2 vv1.0.0 v1.0.0.0 latest 'v1.0.0;id' '$(id)' ''; do
	out="$(bash "$SHELL_TEST_ROOT/install.sh" "$bad" 2>&1)"
	t_eq "install '$bad': exit 2 (malformed version)" "2" "$?"
done
t_has "install v1: says it is not a valid version" 'is not a valid version' "$(bash "$SHELL_TEST_ROOT/install.sh" v1 2>&1)"
out="$(bash "$SHELL_TEST_ROOT/install.sh" v9.9.9 2>&1)"
t_eq "install v9.9.9 (no such tag): exit 1" "1" "$?"
t_has "install v9.9.9: says the tag does not exist" "Version v9.9.9 does not exist" "$out"
t_rc "install v9.9.9: nothing installed" 1 test -e "$SHELL_INSTALL_DIR"
t_eq "install v9.9.9: no staging dirs left" "0" "$(find "$T_HOME" -maxdepth 1 -name '.shell-install.*' | wc -l | tr -d ' ')"
t_eq "install v1.0 (prefix of v1.0.0): rejected, only exact tags" "2" "$(
	bash "$SHELL_TEST_ROOT/install.sh" v1.0 >/dev/null 2>&1
	echo $?
)"
out="$(bash "$SHELL_TEST_ROOT/install.sh" a b 2>&1)"
t_eq "install a b: exit 2 (two arguments)" "2" "$?"
bash "$SHELL_TEST_ROOT/install.sh" --nope >/dev/null 2>&1
t_eq "install --nope: exit 2 (unknown option)" "2" "$?"
t_has "install --help: usage" "Usage: install.sh" "$(bash "$SHELL_TEST_ROOT/install.sh" --help 2>&1)"
out="$(SHELL_REPO_URL="file://$T_HOME/nowhere.git" bash "$SHELL_TEST_ROOT/install.sh" v1.0.0 2>&1)"
t_eq "install: unreachable remote: exit 1" "1" "$?"
t_has "install: ...with a clear message" "Cannot reach" "$out"

# the existing installation survives a rejected version
fresh
SHELL_ARCHIVE_URL="$(tar_of v1.1.0)" bash "$SHELL_TEST_ROOT/install.sh" v1.1.0 >/dev/null 2>&1
SHELL_ARCHIVE_URL="$(tar_of v1.0.0)" bash "$SHELL_TEST_ROOT/install.sh" v9.9.9 >/dev/null 2>&1
t_eq "rejected version: installation untouched" "v1.1.0" "$(ver)"
t_eq "rejected version: content untouched" "v1.1.0" "$(marker)"

# upgrade to a newer tag, again (already up to date), downgrade
fresh
SHELL_ARCHIVE_URL="$(tar_of v1.0.0)" bash "$SHELL_TEST_ROOT/install.sh" v1.0.0 >/dev/null 2>&1
out="$(SHELL_ARCHIVE_URL="$(tar_of v1.1.0)" SHELL_INSTALL_DIR="$SHELL_INSTALL_DIR" bash "$SHELL_TEST_ROOT/upgrade.sh" v1.1.0 2>&1)"
t_eq "upgrade to v1.1.0: exit 0" "0" "$?"
t_eq "upgrade to v1.1.0: recorded" "v1.1.0" "$(ver)"
t_eq "upgrade to v1.1.0: new content" "v1.1.0" "$(marker)"
t_has "upgrade to v1.1.0: shows old -> new" "v1.0.0 -> v1.1.0" "$out"
t_has "upgrade to v1.1.0: says upgraded" "shell upgraded (v1.1.0)" "$out"
t_eq "upgrade: previous version kept as .bak" "v1.0.0" "$(head -n 1 "$SHELL_INSTALL_DIR.bak/.version")"
out="$(SHELL_ARCHIVE_URL="$(tar_of v1.0.0)" bash "$SHELL_TEST_ROOT/upgrade.sh" v1.1.0 2>&1)"
t_eq "upgrade when already up to date: exit 0" "0" "$?"
t_has "upgrade when already up to date: says so" "already up to date (v1.1.0)" "$out"
t_eq "upgrade when already up to date: nothing replaced" "v1.1.0" "$(marker)"
SHELL_ARCHIVE_URL="$(tar_of v1.0.0)" bash "$SHELL_TEST_ROOT/upgrade.sh" 1.0.0 >/dev/null 2>&1
t_eq "downgrade to v1.0.0: exit 0" "0" "$?"
t_eq "downgrade to v1.0.0: recorded" "v1.0.0" "$(ver)"
t_eq "downgrade to v1.0.0: old content" "v1.0.0" "$(marker)"
bash "$SHELL_TEST_ROOT/upgrade.sh" v9.9.9 >/dev/null 2>&1
t_eq "upgrade to an unknown tag: exit 1" "1" "$?"
t_eq "upgrade to an unknown tag: installation untouched" "v1.0.0" "$(ver)"
SHELL_ARCHIVE_URL="$(tar_of v1.1.0)" bash "$SHELL_TEST_ROOT/upgrade.sh" >/dev/null 2>&1
t_eq "upgrade (no version): to master, exit 0" "0" "$?"
t_eq "upgrade (no version): recorded as master@<short-sha>" "master@$master_sha" "$(ver)"
t_has "upgrade --help: usage" "Usage: upgrade.sh" "$(bash "$SHELL_TEST_ROOT/upgrade.sh" --help 2>&1)"

# a failed upgrade restores the previous installation, version record included
fresh
SHELL_ARCHIVE_URL="$(tar_of v1.0.0)" bash "$SHELL_TEST_ROOT/install.sh" v1.0.0 >/dev/null 2>&1
SHELL_ARCHIVE_URL="file://$T_HOME/bad.tar.gz" bash "$SHELL_TEST_ROOT/upgrade.sh" v1.1.0 >/dev/null 2>&1
t_eq "failed upgrade (bad archive): exit 1" "1" "$?"
t_eq "failed upgrade: version record intact" "v1.0.0" "$(ver)"
t_eq "failed upgrade: content intact" "v1.0.0" "$(marker)"
mv "$PROFILE" "$PROFILE.real"
mkdir "$PROFILE" # the profile cannot be written: the failure happens after the swap
out="$(SHELL_ARCHIVE_URL="$(tar_of v1.1.0)" bash "$SHELL_TEST_ROOT/upgrade.sh" v1.1.0 2>&1)"
t_eq "failure after the swap: exit 1" "1" "$?"
rmdir "$PROFILE"
mv "$PROFILE.real" "$PROFILE"
t_has "failure after the swap: says it was restored" "previous installation was restored" "$out"
t_eq "failure after the swap: previous version restored" "v1.0.0" "$(ver)"
t_eq "failure after the swap: previous content restored" "v1.0.0" "$(marker)"
t_rc "failure after the swap: no stray .bak" 1 test -e "$SHELL_INSTALL_DIR.bak"

# the recorded version is queryable from the library
fresh
SHELL_ARCHIVE_URL="$(tar_of v1.1.0)" bash "$SHELL_TEST_ROOT/install.sh" v1.1.0 >/dev/null 2>&1
out="$(bash --noprofile --norc -c "unset SHELL_DIR; export HOME='$HOME' NO_COLOR=1 SHELL_AUTO_INSTALL_DEPS=0; . \"\$SHELL_INSTALL_DIR/src/shell.sh\" && shell::version --current" 2>&1)"
t_eq "shell::version --current: the installed tag" "v1.1.0" "$out"
rm -f "$SHELL_INSTALL_DIR/.version"
out="$(bash --noprofile --norc -c "unset SHELL_DIR; export HOME='$HOME' NO_COLOR=1 SHELL_AUTO_INSTALL_DEPS=0; . \"\$SHELL_INSTALL_DIR/src/shell.sh\"; shell::version --current; echo rc=\$?" 2>&1)"
t_has "shell::version --current: nothing recorded -> 3" "rc=3" "$out"
fresh
export SHELL_REPO_URL="file://$T_HOME/no-remote.git" # the tests below re-run the installer and expect it to install
bash "$SHELL_TEST_ROOT/install.sh" >/dev/null 2>&1

# Profile selection on each platform (fake `uname`, so this runs anywhere).
mkdir -p "$HOME/fakebin"
for platform in Darwin Linux; do
	printf '#!/bin/sh\n[ "$1" = "-s" ] && echo %s || /usr/bin/uname "$@"\n' "$platform" >"$HOME/fakebin/uname"
	chmod +x "$HOME/fakebin/uname"
	rm -f "$HOME/.bash_profile" "$HOME/.bashrc"
	PATH="$HOME/fakebin:$PATH" SHELL=/bin/bash bash "$SHELL_TEST_ROOT/install.sh" >/dev/null 2>&1
	if [ "$platform" = "Darwin" ]; then want=".bash_profile"; else want=".bashrc"; fi
	t_rc "install: bash on $platform hooks ~/$want" 0 grep -q 'src/shell.sh' "$HOME/$want"
done
rm -f "$HOME/.bash_profile" "$HOME/.bashrc"
: >"$PROFILE"
bash "$SHELL_TEST_ROOT/install.sh" >/dev/null 2>&1

# Uninstall keeps user data by default, removes hook + install dir.
mkdir -p "$HOME/.shell-config" && echo k >"$HOME/.shell-config/key.conf"
SHELL_DIR="$SHELL_INSTALL_DIR" bash "$SHELL_INSTALL_DIR/uninstall.sh" >/dev/null 2>&1
t_eq "uninstall: exit 0" "0" "$?"
t_rc "uninstall: install dir removed" 1 test -e "$SHELL_INSTALL_DIR"
t_eq "uninstall: profile hook removed" "0" "$(grep -c 'src/shell.sh' "$PROFILE")"
t_rc "uninstall: profile backup written" 0 test -f "$PROFILE.shell-bak"
t_rc "uninstall: user data kept" 0 test -f "$HOME/.shell-config/key.conf"

# Refuses to delete a directory that is not a shell installation.
mkdir -p "$HOME/precious" && echo x >"$HOME/precious/file"
SHELL_DIR="$HOME/precious" bash "$SHELL_TEST_ROOT/uninstall.sh" >/dev/null 2>&1
t_eq "uninstall refuses a non-installation dir" "1" "$?"
t_rc "uninstall: precious dir intact" 0 test -f "$HOME/precious/file"

bash "$SHELL_TEST_ROOT/install.sh" >/dev/null 2>&1
SHELL_DIR="$SHELL_INSTALL_DIR" bash "$SHELL_INSTALL_DIR/uninstall.sh" --purge >/dev/null 2>&1
t_rc "uninstall --purge removes config" 1 test -e "$HOME/.shell-config"

t_done
