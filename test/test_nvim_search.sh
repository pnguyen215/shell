#!/usr/bin/env bash
# shell::nvim::search::* : search and replace presets (list, apply, remove, deps, fzf), exclusive pairs, the ripgrep and fd
# report, and keymap conflicts with core, language and drop-in features. The plugin sync and fzf are fakes.
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup
. "$SHELL_TEST_ROOT/test/support/nvim_toolkit.sh"
unset NVIM_APPNAME XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME
nv_fake_fzf

SYNC_LOG="$HOME/sync.log"
: >"$SYNC_LOG"
shell::nvim::plugin::sync() {
	printf '%s\n' "$*" >>"$SYNC_LOG"
	return 0
}
HAVE="rg fd fzf sed"
_shell::nvim::have_bin() {
	local alt
	for alt in $(printf '%s' "$1" | tr '|' ' '); do
		case " $HAVE " in *" $alt "*) return 0 ;; esac
	done
	return 1
}

C="$HOME/.config/nvim-work"
F="$SHELL_NVIM_PROFILES_DIR/work/features.conf"
M="$C/lua/plugins/zz_managed.lua"
state() { shell::nvim::feature::status --profile work --format keys | sed -n "s/^$1=//p"; }
shell::nvim::profile::create work --preset standard >/dev/null 2>&1

# --- bad input -----------------------------------------------------------------------
for fn in list apply remove deps fzf; do
	t_rc "$fn: help" 0 shell::nvim::search::$fn -h
	t_rc "$fn: unknown option" 2 shell::nvim::search::$fn --bogus
done
t_rc "apply: no preset" 2 shell::nvim::search::apply --profile work
t_rc "apply: unknown preset" 3 shell::nvim::search::apply --profile work grep9000
t_has "apply: lists the presets" "grugfar" "$T_OUT"
t_rc "apply: a lang key is not a search preset" 3 shell::nvim::search::apply --profile work lang.python
t_rc "apply: all is refused" 2 shell::nvim::search::apply --profile work all
t_rc "remove: no preset" 2 shell::nvim::search::remove --profile work
t_rc "apply: --profile without value" 2 shell::nvim::search::apply --profile
t_eq "bad input wrote no flags" "no" "$([ -e "$F" ] && echo yes || echo no)"

# --- list ------------------------------------------------------------------------------------
t_rc "list" 0 shell::nvim::search::list --profile work
for n in telescope fzflua grugfar spectre flash quickfix; do t_has "list: search.$n" "search.$n" "$T_OUT"; done
t_lacks "list: only search presets" "lang.python" "$T_OUT"

# --- apply -------------------------------------------------------------------------------------
t_rc "apply -n" 0 shell::nvim::search::apply -n -y --profile work telescope
t_eq "apply -n: nothing written" "no" "$([ -e "$F" ] && echo yes || echo no)"
t_rc "apply telescope grugfar flash quickfix" 0 shell::nvim::search::apply -y --profile work telescope grugfar flash quickfix
for n in telescope grugfar flash quickfix; do t_eq "apply: $n on" "on" "$(state search.$n)"; done
t_has "apply: telescope keys" '"<leader>sg"' "$(cat "$M")"
t_has "apply: grug-far spec" "MagicDuck/grug-far.nvim" "$(cat "$M")"
t_has "apply: flash spec" "folke/flash.nvim" "$(cat "$M")"
t_has "apply: quickfix spec" "nvim-bqf" "$(cat "$M")"
t_has "apply: quickfix toggle helper exists" "function M.toggle_list" "$(cat "$C/lua/shell_managed/init.lua")"
t_lacks "apply: the other replace tool stays out" "nvim-spectre" "$(sed -n '/^return/,$p' "$M" | grep -v 'enabled = false')"
t_lacks "apply: no missing tools when present" "needs" "$T_OUT"

# exclusive pairs: choosing one switches the other off
t_rc "apply spectre replaces grug-far" 0 shell::nvim::search::apply -y --profile work spectre
t_eq "exclusive: spectre on" "on" "$(state search.spectre)"
t_eq "exclusive: grug-far off" "off" "$(state search.grugfar)"
t_rc "apply fzflua replaces telescope" 0 shell::nvim::search::apply -y --profile work fzflua
t_eq "exclusive: fzf-lua on" "on" "$(state search.fzflua)"
t_eq "exclusive: telescope off" "off" "$(state search.telescope)"
t_has "exclusive: fzf-lua keys injected" "FzfLua grep_cword" "$(cat "$M")"

# missing ripgrep / fd / fzf are reported, not hidden
HAVE=""
t_rc "apply with missing tools still succeeds" 0 shell::nvim::search::apply -y --profile work grugfar
t_has "missing rg reported" "search.grugfar needs rg" "$T_OUT"
t_has "install hint shown" "ripgrep" "$T_OUT"
t_rc "deps: nothing installed" 3 shell::nvim::search::deps
t_has "deps: ripgrep" "ripgrep (rg) is missing" "$T_OUT"
t_has "deps: fd" "fd is missing" "$T_OUT"
HAVE="rg"
t_rc "deps: fd only missing" 3 shell::nvim::search::deps
HAVE="rg fdfind"
t_rc "deps: fdfind counts as fd" 0 shell::nvim::search::deps
t_has "deps: reports both found" "fd is installed" "$T_OUT"
HAVE="rg fd fzf sed"

# --- keymap conflicts ----------------------------------------------------------------------------
mkdir -p "$SHELL_NVIM_REGISTRY_USER_DIR"
cat >"$SHELL_NVIM_REGISTRY_USER_DIR/clash.conf" <<'CONF'
[feature test.motion]
group   = test
desc    = Another plugin that wants s
default = off
key     = n s Other: substitute motion

[feature test.picker]
group   = test
desc    = A picker that takes the grep-word key
default = off
key     = n <leader>sg Other: grep

[feature test.runner]
group   = test
desc    = A runner that takes the Python run key
default = off
key     = n <leader>lp Other: run
CONF
t_rc "conflicts: clean so far" 0 shell::nvim::keymap::conflicts --profile work -q
shell::nvim::feature::enable -y --profile work test.motion >/dev/null 2>&1
t_rc "apply flash reports the clash with s" 0 shell::nvim::search::apply -y --profile work flash
t_has "conflict: key and both owners named" "test.motion" "$T_OUT"
t_has "conflict: flash is the other owner" "search.flash" "$T_OUT"
t_rc "conflicts: rc 7" 7 shell::nvim::keymap::conflicts --profile work
shell::nvim::feature::disable -y --profile work test.motion >/dev/null 2>&1

shell::nvim::feature::enable -y --profile work test.picker >/dev/null 2>&1
t_rc "conflicts: search picker key against another feature" 7 shell::nvim::keymap::conflicts --profile work
t_has "conflict: <leader>sg" "<leader>sg" "$T_OUT"
t_has "conflict: owner is the picker preset" "search.fzflua" "$T_OUT"
shell::nvim::feature::disable -y --profile work test.picker >/dev/null 2>&1

HAVE="python3 node npm"
shell::nvim::lang::enable -y --profile work python >/dev/null 2>&1
shell::nvim::feature::enable -y --profile work test.runner >/dev/null 2>&1
t_rc "conflicts: a language key against another feature" 7 shell::nvim::keymap::conflicts --profile work
t_has "conflict: <leader>lp" "<leader>lp" "$T_OUT"
t_has "conflict: owners include the language" "lang.python" "$T_OUT"
shell::nvim::feature::disable -y --profile work test.runner >/dev/null 2>&1
t_rc "conflicts: none after removing the clash" 0 shell::nvim::keymap::conflicts --profile work -q

# the shipped presets do not clash with each other or with the starter keys
shell::nvim::lang::enable -y --recommended --profile work >/dev/null 2>&1
shell::nvim::search::apply -y --profile work telescope grugfar flash quickfix >/dev/null 2>&1
shell::nvim::feature::enable -y --profile work debug.dap >/dev/null 2>&1
t_rc "shipped presets: no conflicts, even with every language" 0 shell::nvim::keymap::conflicts --profile work -q

# --- remove -----------------------------------------------------------------------------------------
t_rc "remove flash" 0 shell::nvim::search::remove -y --profile work flash
t_eq "remove: flash off" "off" "$(state search.flash)"
t_lacks "remove: flash spec gone" "Flash: jump" "$(cat "$M")"
t_rc "remove -n changes nothing" 0 shell::nvim::search::remove -n -y --profile work quickfix
t_eq "remove -n: quickfix still on" "on" "$(state search.quickfix)"
t_rc "remove all" 0 shell::nvim::search::remove -y --profile work all
for n in telescope fzflua grugfar spectre flash quickfix; do t_eq "remove all: $n off" "off" "$(state search.$n)"; done
t_rc "apply --sync" 0 shell::nvim::search::apply -y --sync --profile work flash
t_has "apply --sync: plugin sync ran" "--profile work" "$(tail -1 "$SYNC_LOG")"

# --- picker ---------------------------------------------------------------------------------------------
FAKE_FZF_PICKS=""
t_rc "fzf: Esc leaves" 0 shell::nvim::search::fzf --profile work
t_has "fzf: search presets listed" "search.grugfar" "$(cat "$FAKE_FZF_DIR/stdin.1")"
t_lacks "fzf: no other group" "lang.python" "$(cat "$FAKE_FZF_DIR/stdin.1")"
t_done
