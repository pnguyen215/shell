#!/usr/bin/env bash
# The IDE Mode group of the control panel (shell::nvim::manage): every entry is registered with a plain-language
# description and runs an existing shell::nvim:: function, and the entries work through `manage --run`. fzf and nvim are fakes.
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup
. "$SHELL_TEST_ROOT/test/support/nvim_toolkit.sh"
unset NVIM_APPNAME XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME
nv_fake_fzf
nv_fake_nvim

PF="$SHELL_NVIM_IDE_PROJECTS_FILE"
shell::nvim::profile::create work --preset standard >/dev/null 2>&1
mkdir -p "$HOME/solo/.git"

# --- the entries -------------------------------------------------------------------------------------------
t_rc "manage --list shows the IDE group" 0 shell::nvim::manage --list
for id in preset components list open recent register unregister projects conflicts keys; do t_has "menu: 37-ide/$id" "37-ide/$id" "$T_OUT"; done
MENU="$(_shell::nvim::menu_entries)"
for id in preset components list open recent register unregister projects conflicts keys; do
	rec="$(printf '%s\n' "$MENU" | awk -F'\t' -v k="37-ide/$id" '$2 == k { print; exit }')"
	t_eq "menu 37-ide/$id: group" "IDE Mode" "$(_shell::nvim::rec_field "$rec" 3)"
	t_has "menu 37-ide/$id: plain-language description" " " "$(_shell::nvim::rec_field "$rec" 5)"
	t_eq "menu 37-ide/$id: the function exists" "yes" "$(_shell::nvim::menu_valid_run "$(_shell::nvim::rec_field "$rec" 6)" && echo yes || echo no)"
done
t_rc "manage --run: list through the menu id" 0 shell::nvim::manage --run 37-ide/list --profile work
t_rc "manage --run: register through the menu id" 0 shell::nvim::manage --run 37-ide/register "$HOME/solo"
t_has "menu register: it is registered" "$HOME/solo" "$(cat "$PF")"
t_rc "manage --run: unregister through the menu id" 0 shell::nvim::manage --run 37-ide/unregister "$HOME/solo"
t_lacks "menu unregister: it is gone" "$HOME/solo" "$(cat "$PF")"
t_rc "manage --run: recent" 0 shell::nvim::manage --run 37-ide/recent
t_rc "manage --run: conflicts" 0 shell::nvim::manage --run 37-ide/conflicts --profile work

# --- through the fzf menu: group, entry, then the picker that lists the registered roots ---------------------------------------
FAKE_FZF_DIR="$HOME/fzf"
mkdir -p "$FAKE_FZF_DIR"
export FAKE_FZF_DIR
fz() { cat "$FAKE_FZF_DIR/$1.$2" 2>/dev/null; }
shell::nvim::project::register -q "$HOME/solo"
FAKE_FZF_PICKS="g:37-ide
---
e:37-ide/unregister
---
$HOME/solo"
export FAKE_FZF_PICKS
t_rc "menu: IDE group, unregister, pick the root" 0 shell::nvim::manage --profile work </dev/null
t_has "menu: the group list has IDE Mode" "IDE Mode" "$(fz stdin 1)"
t_has "menu: the entries show label and description" "Open a project  -  Pick a project from your registered roots and recent list and open it in the IDE layout" "$(fz stdin 2)"
t_has "menu: the root picker lists the registered roots" "$HOME/solo" "$(fz stdin 3)"
t_lacks "menu: the chosen root was unregistered" "$HOME/solo" "$(cat "$PF")"

t_done
