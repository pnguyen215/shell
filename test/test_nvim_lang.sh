#!/usr/bin/env bash
# shell::nvim::lang::* : language presets as registry features (list, enable, disable, status, install_tools, fzf), the
# missing-runtime report, the recommended bundle, dry-run, and the generated Lua. The plugin sync, Mason sync and fzf are fakes.
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup
. "$SHELL_TEST_ROOT/test/support/nvim_toolkit.sh"
unset NVIM_APPNAME XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME
nv_fake_fzf

SYNC_LOG="$HOME/sync.log"
TOOLS_LOG="$HOME/tools.log"
: >"$SYNC_LOG"
: >"$TOOLS_LOG"
shell::nvim::plugin::sync() {
	printf '%s\n' "$*" >>"$SYNC_LOG"
	return 0
}
shell::nvim::tools::sync() {
	printf '%s\n' "$*" >>"$TOOLS_LOG"
	return 0
}
# The machine "has" only the executables listed in HAVE (the real lookup is tested separately below).
HAVE=""
_shell::nvim::have_bin() {
	case " $HAVE " in *" $1 "*) return 0 ;; esac
	return 1
}

C="$HOME/.config/nvim-work"
F="$SHELL_NVIM_PROFILES_DIR/work/features.conf"
M="$C/lua/plugins/zz_managed.lua"
state() { shell::nvim::feature::status --profile work --format keys | sed -n "s/^$1=//p"; }
shell::nvim::profile::create work --preset standard >/dev/null 2>&1

# --- bad input ---------------------------------------------------------------------
for fn in list enable disable status install_tools fzf; do
	t_rc "$fn: help" 0 shell::nvim::lang::$fn -h
	t_rc "$fn: unknown option" 2 shell::nvim::lang::$fn --bogus
done
t_rc "enable: no language" 2 shell::nvim::lang::enable --profile work
t_rc "enable: unknown language" 3 shell::nvim::lang::enable --profile work cobol
t_has "enable: lists the languages" "python" "$T_OUT"
t_rc "enable: --profile without value" 2 shell::nvim::lang::enable --profile
t_rc "disable: no language" 2 shell::nvim::lang::disable --profile work
t_rc "disable: unknown language" 3 shell::nvim::lang::disable --profile work cobol
t_rc "enable: a key of another group" 3 shell::nvim::lang::enable --profile work tools.git
t_eq "bad input wrote no flags" "no" "$([ -e "$F" ] && echo yes || echo no)"

# --- list ----------------------------------------------------------------------------------
t_rc "list" 0 shell::nvim::lang::list --profile work
for n in python go java css html javascript react bash c recommended; do t_has "list: lang.$n" "lang.$n" "$T_OUT"; done
t_has "list: shows what is missing" "python3" "$T_OUT"
t_rc "list --enabled: none yet" 0 shell::nvim::lang::list --profile work --enabled
t_lacks "list --enabled: nothing listed" "lang.go" "$T_OUT"

# --- enable ----------------------------------------------------------------------------------
t_rc "enable -n" 0 shell::nvim::lang::enable -n -y --profile work python
t_eq "enable -n: nothing written" "no" "$([ -e "$F" ] && echo yes || echo no)"
t_lacks "enable -n: managed layer untouched" "shell-lang-python" "$(cat "$M")"
HAVE="python3 node npm"
t_rc "enable python (runtimes present)" 0 shell::nvim::lang::enable -y --profile work python
t_eq "enable: flag on" "on" "$(state lang.python)"
t_has "enable: spec injected" "shell-lang-python" "$(cat "$M")"
t_has "enable: parser requested" '"python", "toml"' "$(cat "$M")"
t_has "enable: formatter" 'ruff_format' "$(cat "$M")"
t_has "enable: linter" 'm.lint({ python' "$(cat "$M")"
t_has "enable: indent" 'shiftwidth = 4' "$(cat "$M")"
t_has "enable: debug adapter" 'debugpy' "$(cat "$M")"
t_lacks "enable: other languages stay out" "shell-lang-go" "$(cat "$M")"
t_has "enable: helpers are in the managed layer" "function M.lint" "$(cat "$C/lua/shell_managed/init.lua")"
t_has "enable: language feature recorded" '["lang.python"] = true' "$(cat "$C/lua/shell_managed/init.lua")"
t_lacks "enable: no missing-runtime warning when present" "needs" "$T_OUT"

HAVE=""
t_rc "enable go with runtimes missing still succeeds" 0 shell::nvim::lang::enable -y --profile work go
t_eq "enable: flag on despite missing runtime" "on" "$(state lang.go)"
t_has "enable: missing runtime reported" "lang.go needs go cc" "$T_OUT"
t_has "enable: install hint shown" "go.dev/dl" "$T_OUT"
t_has "enable: gofumpt formatter" "gofumpt" "$(cat "$M")"
t_has "enable: tabs for Go" "expandtab = false" "$(cat "$M")"

# --- react needs javascript, the bundle needs everything -----------------------------------------
t_rc "enable react pulls in javascript" 0 shell::nvim::lang::enable -y --profile work react
t_eq "react: javascript came along" "on" "$(state lang.javascript)"
t_has "react: spec injected" "shell-lang-react" "$(cat "$M")"
t_rc "disable javascript alone asks about react (no tty: refused)" 2 shell::nvim::lang::disable --profile work javascript
t_eq "refused disable changed nothing" "on" "$(state lang.javascript)"
t_rc "disable javascript --cascade" 0 shell::nvim::lang::disable -y --cascade --profile work javascript
t_eq "cascade: react is off too" "off" "$(state lang.react)"
t_lacks "cascade: javascript spec gone" "shell-lang-javascript" "$(cat "$M")"

t_rc "enable --recommended" 0 shell::nvim::lang::enable -y --recommended --profile work
for n in python go java css html javascript react bash c; do t_eq "recommended: $n on" "on" "$(state lang.$n)"; done
t_eq "recommended: bundle on" "on" "$(state lang.recommended)"
t_has "recommended: java runtime reported" "lang.java needs java javac" "$T_OUT"
t_rc "disable --all" 0 shell::nvim::lang::disable -y --all --profile work
for n in python go java css html javascript react bash c recommended; do t_eq "disable --all: $n off" "off" "$(state lang.$n)"; done
t_lacks "disable --all: no language spec left" "shell-lang-" "$(cat "$M")"
t_rc "disable -n changes nothing" 0 shell::nvim::lang::disable -n -y --profile work go
t_rc "enable --sync passes through" 0 shell::nvim::lang::enable -y --sync --profile work bash
t_has "enable --sync: plugin sync ran" "--profile work" "$(tail -1 "$SYNC_LOG")"

# --- status ----------------------------------------------------------------------------------
shell::nvim::lang::disable -y --all --profile work >/dev/null 2>&1
t_rc "status: nothing enabled" 0 shell::nvim::lang::status --profile work
t_has "status: says so" "No language is enabled" "$T_OUT"
HAVE=""
shell::nvim::lang::enable -y --profile work bash c >/dev/null 2>&1
t_rc "status: missing runtimes is rc 3" 3 shell::nvim::lang::status --profile work
t_has "status: names the missing executables" "lang.bash needs node npm" "$T_OUT"
t_has "status: second language too" "lang.c needs cc make" "$T_OUT"
HAVE="node npm cc make"
t_rc "status: everything present" 0 shell::nvim::lang::status --profile work
t_has "status: lists the enabled" "lang.bash" "$T_OUT"

# --- install_tools --------------------------------------------------------------------------------
: >"$TOOLS_LOG"
t_rc "install_tools: enabled languages" 0 shell::nvim::lang::install_tools --profile work
t_has "install_tools: bash maps to shell" "--lang shell,c" "$(cat "$TOOLS_LOG")"
: >"$TOOLS_LOG"
shell::nvim::lang::enable -y --profile work css html react >/dev/null 2>&1
t_rc "install_tools: named, with options" 0 shell::nvim::lang::install_tools --profile work -n --timeout 60 html react
t_has "install_tools: web and js" "--lang web,js" "$(cat "$TOOLS_LOG")"
t_has "install_tools: dry run forwarded" "-n" "$(cat "$TOOLS_LOG")"
t_has "install_tools: timeout forwarded" "--timeout 60" "$(cat "$TOOLS_LOG")"
t_rc "install_tools: unknown language" 3 shell::nvim::lang::install_tools --profile work cobol
shell::nvim::lang::disable -y --all --profile work >/dev/null 2>&1
: >"$TOOLS_LOG"
t_rc "install_tools: nothing enabled" 0 shell::nvim::lang::install_tools --profile work
t_eq "install_tools: nothing installed" "" "$(cat "$TOOLS_LOG")"
: >"$TOOLS_LOG"
t_rc "enable --install-tools" 0 shell::nvim::lang::enable -y --install-tools --profile work go
t_has "enable --install-tools: go tools" "--lang go" "$(cat "$TOOLS_LOG")"

# --- picker ----------------------------------------------------------------------------------
FAKE_FZF_PICKS=""
t_rc "fzf: Esc leaves" 0 shell::nvim::lang::fzf --profile work
t_has "fzf: only languages" "lang.python" "$(cat "$FAKE_FZF_DIR/stdin.1")"
t_lacks "fzf: no other group" "tools.git" "$(cat "$FAKE_FZF_DIR/stdin.1")"
t_has "fzf: multi-select" "--multi" "$(cat "$FAKE_FZF_DIR/args.1")"

# --- real executable lookup ----------------------------------------------------------------------
unset -f _shell::nvim::have_bin
. "$SHELL_TEST_ROOT/src/nvim/preset.sh"
BIN="$HOME/bin-fd"
mkdir -p "$BIN"
printf '#!/bin/sh\n' >"$BIN/fdfind"
chmod +x "$BIN/fdfind"
OLDPATH="$PATH"
PATH="$BIN:$PATH"
t_rc "have_bin: either name of a|b" 0 _shell::nvim::have_bin 'fd|fdfind'
t_rc "have_bin: none of them" 1 _shell::nvim::have_bin 'nope-one|nope-two'
PATH="$OLDPATH"
t_done
