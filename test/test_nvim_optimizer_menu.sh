#!/usr/bin/env bash
# The control panel (shell::nvim::manage) entries of the IDE navigation, keymap, git history, performance and alias features:
# each is registered with a group, a plain-language description and an existing function, appears in `manage --list`, runs through
# `manage --run`, and the groups open through the fzf menu. fzf and nvim are fakes.
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup
. "$SHELL_TEST_ROOT/test/support/nvim_toolkit.sh"
unset NVIM_APPNAME XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME NVIM
nv_fake_fzf
nv_fake_nvim
shell::nvim::plugin::sync() { return 0; }
shell::nvim::profile::create work --preset standard >/dev/null 2>&1

IDS="38-nav/features 38-nav/keymap 38-nav/cheat 38-nav/conflicts 39-gitview/features 41-perf/features 41-perf/perf 41-perf/status 41-perf/clean 41-perf/limits 37-ide/unregister-many 37-ide/aliases 37-ide/aliases-on"
t_rc "manage --list" 0 shell::nvim::manage --list
LIST="$T_OUT"
MENU="$(_shell::nvim::menu_entries)"
for id in $IDS; do
	t_has "menu: $id is listed" "$id" "$LIST"
	rec="$(printf '%s\n' "$MENU" | awk -F'\t' -v k="$id" '$2 == k { print; exit }')"
	t_has "menu $id: plain-language description" " " "$(_shell::nvim::rec_field "$rec" 5)"
	t_eq "menu $id: the function exists" "yes" "$(_shell::nvim::menu_valid_run "$(_shell::nvim::rec_field "$rec" 6)" && echo yes || echo no)"
done
for g in "Navigation and Keymaps" "Git History" "Performance and Memory"; do
	t_has "group: $g" "$g" "$LIST"
done
t_has "the groups sort after IDE Mode" "37-ide" "$LIST"

# --- running entries -------------------------------------------------------------------------------------------------------------------
t_rc "run: keymap cheat sheet" 0 shell::nvim::manage --run 38-nav/cheat --profile work
t_has "cheat sheet printed" "Keymap profile: default" "$T_OUT"
t_rc "run: keymap conflicts" 0 shell::nvim::manage --run 38-nav/conflicts --profile work
t_rc "run: aliases list" 0 shell::nvim::manage --run 37-ide/aliases
t_has "aliases listed" "ALIAS" "$T_OUT"
t_rc "run: limits" 0 shell::nvim::manage --run 41-perf/limits
t_has "limits listed" "perf.max_terminals" "$T_OUT"
t_rc "run: aliases enable" 0 shell::nvim::manage --run 37-ide/aliases-on
t_eq "alias file written" "yes" "$([ -f "$SHELL_NVIM_IDE_ALIASES_FILE" ] && echo yes || echo no)"
rm -f "$SHELL_NVIM_IDE_ALIASES_FILE"
mkdir -p "$HOME/solo/.git"
shell::nvim::project::register -q "$HOME/solo"
FAKE_FZF_DIR="$HOME/fzf"
mkdir -p "$FAKE_FZF_DIR"
export FAKE_FZF_DIR
FAKE_FZF_PICKS="$HOME/solo"
export FAKE_FZF_PICKS
t_rc "run: unregister several through the picker" 0 shell::nvim::manage --run 37-ide/unregister-many -y
t_lacks "the root is gone" "$HOME/solo" "$(cat "$SHELL_NVIM_IDE_PROJECTS_FILE")"
unset FAKE_FZF_PICKS

# --- through the fzf menu ----------------------------------------------------------------------------------------------------------------
fz() { cat "$FAKE_FZF_DIR/$1.$2" 2>/dev/null; }
rm -rf "$FAKE_FZF_DIR"
mkdir -p "$FAKE_FZF_DIR"
FAKE_FZF_PICKS="g:41-perf
---
e:41-perf/features
---
perf.memory"
export FAKE_FZF_PICKS
t_rc "menu: Performance group, pick features" 0 shell::nvim::manage --profile work </dev/null
t_has "menu: the group list has Performance and Memory" "Performance and Memory" "$(fz stdin 1)"
t_has "menu: the entries carry their descriptions" "Measure startup  -  Time Neovim startup" "$(fz stdin 2)"
t_has "menu: the feature picker lists the perf features" "perf.memory" "$(fz stdin 3)"
unset FAKE_FZF_PICKS

t_done
