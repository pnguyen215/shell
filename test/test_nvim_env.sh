#!/usr/bin/env bash
# shell::nvim::env::* : the prerequisite report, the installer (dry-run, confirmation, package mapping) and the
# Nerd Font probe. The tool probe and the package manager are mocked, so nothing is installed.
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup

# --- doubles ------------------------------------------------------------------
FAKE_HAVE="git curl cc make rg fd node python3 clipboard"
# Tools "installed" by the mock package manager are remembered in a file: t_rc runs commands in a subshell.
HAVE_ADDED="$HOME/have.added"
: >"$HAVE_ADDED"
set_have() {
	FAKE_HAVE="$1"
	: >"$HAVE_ADDED"
}
_shell::nvim::dep_have() {
	case " $FAKE_HAVE $(tr "\n" " " <"$HAVE_ADDED") " in *" $1 "*) return 0 ;; esac
	return 1
}
shell::package::manager() { printf '%s\n' "${FAKE_MANAGER:-apt}"; }
PKG_LOG="$HOME/pkg.log"
: >"$PKG_LOG"
shell::package::install() {
	printf '%s\n' "$*" >>"$PKG_LOG"
	case "$*" in -n*) return 0 ;; esac
	printf '%s\n' git curl cc make rg fd node python3 clipboard >>"$HAVE_ADDED"
	return 0
}
unset NVIM_APPNAME
export SHELL_NVIM_BIN="$HOME/none"

# --- check --------------------------------------------------------------------
t_rc "check: all required present" 0 shell::nvim::env::check
t_has "check: reports the package manager" "package manager: apt" "$T_OUT"
t_has "check: warns about the missing nvim" "nvim" "$T_OUT"
t_has "check: lists optional tools as optional" "lazygit (optional)" "$T_OUT"

set_have "git curl cc make node clipboard"
t_rc "check: missing required tools" 3 shell::nvim::env::check
t_has "check: names the missing tool" "missing  rg (required)" "$T_OUT"
t_has "check: names the second missing tool" "missing  python3 (required)" "$T_OUT"
t_rc "check --missing: rc 3" 3 shell::nvim::env::check --missing
t_eq "check --missing: names only" "rg
fd
python3" "$T_OUT"

set_have "git curl cc make node clipboard rg fd python3"
t_rc "check --missing: none missing" 0 shell::nvim::env::check --missing
t_eq "check --missing: prints nothing" "" "$T_OUT"
t_rc "check --optional: optional becomes required" 3 shell::nvim::env::check --optional
t_has "check --optional: names lazygit" "lazygit" "$T_OUT"
t_rc "check: unknown option" 2 shell::nvim::env::check --bogus
t_rc "check: help" 0 shell::nvim::env::check -h

# --- nvim older than the minimum ------------------------------------------------
cat >"$HOME/oldnvim" <<'F'
#!/bin/sh
echo "NVIM v0.9.5"
F
chmod +x "$HOME/oldnvim"
SHELL_NVIM_BIN="$HOME/oldnvim" t_rc "check: old nvim is a warning" 0 shell::nvim::env::check
t_has "check: says the nvim is too old" "older than" "$T_OUT"

# --- install ------------------------------------------------------------------
set_have "git curl cc make node clipboard"
: >"$PKG_LOG"
t_rc "install -n: prints, installs nothing" 0 shell::nvim::env::install -n
t_has "install -n: passes -n to the package layer" "-n ripgrep fd-find python3 python3-pip python3-venv" "$(cat "$PKG_LOG")"

: >"$PKG_LOG"
t_rc "install: refused without a terminal and without --yes" 2 shell::nvim::env::install
t_eq "install: nothing was installed when refused" "" "$(cat "$PKG_LOG")"

t_rc "install -y: installs the missing packages" 0 shell::nvim::env::install -y
t_has "install -y: apt names (fd-find, venv)" "ripgrep fd-find python3 python3-pip python3-venv" "$(cat "$PKG_LOG")"

: >"$PKG_LOG"
t_rc "install: idempotent when everything is present" 0 shell::nvim::env::install -y
t_has "install: says nothing to do" "Nothing to install" "$T_OUT"
t_eq "install: no package call the second time" "" "$(cat "$PKG_LOG")"

FAKE_MANAGER=brew
set_have "git curl make node clipboard rg fd python3"
: >"$PKG_LOG"
t_rc "install (brew): cc has no brew package" 3 shell::nvim::env::install -y
t_has "install (brew): hints xcode-select" "xcode-select --install" "$T_OUT"

FAKE_MANAGER=pacman
set_have "git curl cc make node clipboard rg python3"
: >"$PKG_LOG"
t_rc "install (pacman): fd is plain fd" 0 shell::nvim::env::install -y
t_has "install (pacman): package name" "fd" "$(cat "$PKG_LOG")"
t_lacks "install (pacman): not the Debian name" "fd-find" "$(cat "$PKG_LOG")"

t_rc "install: unknown option" 2 shell::nvim::env::install --bogus
t_rc "install: help" 0 shell::nvim::env::install -h

# --- font ---------------------------------------------------------------------
t_rc "font: none installed" 1 shell::nvim::env::font
t_has "font: warns and does not install" "No Nerd Font found" "$T_OUT"
t_rc "font -q: silent" 1 shell::nvim::env::font -q
t_eq "font -q: no output" "" "$T_OUT"
mkdir -p "$HOME/.local/share/fonts"
: >"$HOME/.local/share/fonts/JetBrainsMonoNerdFont-Regular.ttf"
t_rc "font: found" 0 shell::nvim::env::font
t_has "font: reports it" "Nerd Font: found" "$T_OUT"

t_done
