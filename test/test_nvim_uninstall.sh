#!/usr/bin/env bash
# shell::nvim::uninstall::* : binary (link, pointers, --purge), profile (delegates to profile::delete) and clean
# (cache/state/data parts). Covers dry-run, confirmation, refusal to touch a foreign `nvim`, and bad input.
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup
unset NVIM_APPNAME XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME

C="$HOME/.config"
D="$HOME/.local/share"
S="$HOME/.local/state"
K="$HOME/.cache"
H="$HOME/.local/share/shell-nvim"
B="$HOME/.local/bin"
exists() { [ -e "$1" ] || [ -L "$1" ] && echo yes || echo no; }

mk_install() {
	mkdir -p "$H/versions/v0.11.4/bin" "$H/versions/v0.12.0/bin" "$B"
	printf '#!/bin/sh\n' >"$H/versions/v0.12.0/bin/nvim"
	chmod +x "$H/versions/v0.12.0/bin/nvim"
	ln -sfn versions/v0.12.0 "$H/current"
	printf 'v0.11.4\n' >"$H/previous"
	ln -sfn "$H/current/bin/nvim" "$B/nvim"
}

# --- binary ---------------------------------------------------------------------
t_rc "binary: help" 0 shell::nvim::uninstall::binary -h
t_rc "binary: unknown option" 2 shell::nvim::uninstall::binary --bogus
t_rc "binary: --prefix without value" 2 shell::nvim::uninstall::binary --prefix
t_rc "binary: nothing installed" 0 shell::nvim::uninstall::binary -y
t_has "binary: says so" "No toolkit-managed Neovim" "$T_OUT"

mk_install
t_rc "binary: needs confirmation without a terminal" 2 shell::nvim::uninstall::binary </dev/null
t_eq "binary: declined kept the link" "yes" "$(exists "$B/nvim")"
t_rc "binary -n" 0 shell::nvim::uninstall::binary -n
t_eq "binary -n: link kept" "yes" "$(exists "$B/nvim")"
t_eq "binary -n: current kept" "yes" "$(exists "$H/current")"
t_rc "binary -y" 0 shell::nvim::uninstall::binary -y
t_eq "binary: link removed" "no" "$(exists "$B/nvim")"
t_eq "binary: current removed" "no" "$(exists "$H/current")"
t_eq "binary: previous removed" "no" "$(exists "$H/previous")"
t_eq "binary: versions kept" "yes" "$(exists "$H/versions/v0.12.0")"
t_rc "binary: second run is a no-op" 0 shell::nvim::uninstall::binary -y

mk_install
t_rc "binary --purge" 0 shell::nvim::uninstall::binary -y --purge
t_eq "purge: versions gone" "no" "$(exists "$H/versions")"
t_eq "purge: empty install dir gone" "no" "$(exists "$H")"

# A foreign nvim is never touched.
mkdir -p "$B"
printf '#!/bin/sh\n' >"$B/nvim"
t_rc "binary: regular file is left alone" 0 shell::nvim::uninstall::binary -y
t_has "binary: warns about it" "not a toolkit symlink" "$T_OUT"
t_eq "binary: regular file kept" "yes" "$(exists "$B/nvim")"
rm -f "$B/nvim"
ln -s /usr/bin/true "$B/nvim"
t_rc "binary: foreign symlink is left alone" 0 shell::nvim::uninstall::binary -y
t_eq "binary: foreign symlink kept" "yes" "$(exists "$B/nvim")"
rm -f "$B/nvim"

# --- profile --------------------------------------------------------------------
mkdir -p "$C/nvim-work" "$D/nvim-work" "$S/nvim-work" "$K/nvim-work"
printf 'c\n' >"$C/nvim-work/init.lua"
t_rc "profile: no name" 2 shell::nvim::uninstall::profile
t_rc "profile: missing" 3 shell::nvim::uninstall::profile ghost
t_rc "profile -n" 0 shell::nvim::uninstall::profile -n work
t_eq "profile -n: kept" "yes" "$(exists "$C/nvim-work")"
t_rc "profile -y" 0 shell::nvim::uninstall::profile -y work
t_eq "profile: config removed" "no" "$(exists "$C/nvim-work")"
t_eq "profile: data removed" "no" "$(exists "$D/nvim-work")"
t_eq "profile: config archived" "1" "$(find "$SHELL_NVIM_BACKUP_DIR" -name 'nvim-work-*.tar.gz' | wc -l | tr -d ' ')"

# --- clean ----------------------------------------------------------------------
mkdir -p "$C/nvim-a" "$D/nvim-a" "$S/nvim-a" "$K/nvim-a" "$C/nvim-b" "$K/nvim-b"
printf 'c\n' >"$C/nvim-a/init.lua"
t_rc "clean: help" 0 shell::nvim::uninstall::clean -h
t_rc "clean: unknown option" 2 shell::nvim::uninstall::clean --bogus
t_rc "clean: config is not a part" 2 shell::nvim::uninstall::clean --what config
t_rc "clean: unknown part" 2 shell::nvim::uninstall::clean --what junk
t_rc "clean: --what without value" 2 shell::nvim::uninstall::clean --what
t_rc "clean: invalid profile" 2 shell::nvim::uninstall::clean --profile 'a/b' -y
t_rc "clean: needs confirmation without a terminal" 2 shell::nvim::uninstall::clean --profile a </dev/null
t_rc "clean -n" 0 shell::nvim::uninstall::clean -n --profile a
t_eq "clean -n: cache kept" "yes" "$(exists "$K/nvim-a")"
t_rc "clean: default is cache and state" 0 shell::nvim::uninstall::clean -y --profile a
t_eq "clean: cache removed" "no" "$(exists "$K/nvim-a")"
t_eq "clean: state removed" "no" "$(exists "$S/nvim-a")"
t_eq "clean: data kept" "yes" "$(exists "$D/nvim-a")"
t_eq "clean: config kept" "yes" "$(exists "$C/nvim-a/init.lua")"
t_rc "clean: nothing left" 0 shell::nvim::uninstall::clean -y --profile a
t_has "clean: says so" "Nothing to clean" "$T_OUT"
t_rc "clean: data on request" 0 shell::nvim::uninstall::clean -y --profile a --what data
t_eq "clean: data removed" "no" "$(exists "$D/nvim-a")"
t_rc "clean --all" 0 shell::nvim::uninstall::clean -y --all
t_eq "clean --all: other profile cache removed" "no" "$(exists "$K/nvim-b")"
t_eq "clean --all: configs kept" "yes" "$(exists "$C/nvim-b")"
t_eq "clean: XDG base dirs intact" "yes" "$(exists "$K")"

t_done
