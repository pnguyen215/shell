#!/usr/bin/env bash
# Backup round trip of everything the IDE optimizer features keep: limits.conf, the alias file, the generated runtime and
# keymap data, the project registry, recent list and sessions. Secrets stay excluded and the transient registry lock is not
# archived. nvim and the plugin sync are fakes.
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup
. "$SHELL_TEST_ROOT/test/support/nvim_toolkit.sh"
unset NVIM_APPNAME XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME NVIM
nv_fake_nvim
shell::nvim::plugin::sync() { return 0; }
C="$HOME/.config/nvim-work"
RT="$C/lua/shell_managed"
exists() { [ -e "$1" ] && echo yes || echo no; }
state() { shell::nvim::feature::status --profile work --format keys | sed -n "s/^$1=//p"; }
shell::nvim::profile::create work --preset standard >/dev/null 2>&1

shell::nvim::ide::apply full -y -q --profile work
shell::nvim::ide::keymap use vscode -y -q --profile work
shell::nvim::ide::limits set perf.max_terminals 5 --profile work >/dev/null 2>&1
shell::nvim::ide::alias enable -q
mkdir -p "$HOME/p/.git" "$SHELL_NVIM_IDE_SESSION_DIR/nvim-work"
shell::nvim::project::register -q "$HOME/p"
shell::nvim::project::open --profile work --clean "$HOME/p" >/dev/null 2>&1
printf 'session\n' >"$SHELL_NVIM_IDE_SESSION_DIR/nvim-work/p.vim"
printf 'token=abc\n' >"$SHELL_NVIM_IDE_DIR/api_token.txt"
mkdir -p "$SHELL_NVIM_IDE_DIR/.lock"
printf '1\n' >"$SHELL_NVIM_IDE_DIR/.lock/pid"

LIMITS_BEFORE="$(cat "$SHELL_NVIM_IDE_LIMITS_FILE")"
ALIASES_BEFORE="$(cat "$SHELL_NVIM_IDE_ALIASES_FILE")"
DATA_BEFORE="$(cat "$RT/ide_keymaps_data.lua")"
IDELUA_BEFORE="$(cat "$RT/ide.lua")"
PROJECTS_BEFORE="$(cat "$SHELL_NVIM_IDE_PROJECTS_FILE")"

t_rc "backup::create" 0 shell::nvim::backup::create --profile work --what "config managed"
A="$(printf '%s\n' "$T_OUT" | tail -n 1)"
MANAGED="$(tar -xzOf "$A" managed.tar 2>/dev/null | tar -tf - 2>/dev/null)"
CONFIG="$(tar -xzOf "$A" config.tar 2>/dev/null | tar -tf - 2>/dev/null)"
t_has "archive: limits.conf" "nvim/ide/limits.conf" "$MANAGED"
t_has "archive: aliases.sh" "nvim/ide/aliases.sh" "$MANAGED"
t_has "archive: projects.conf" "nvim/ide/projects.conf" "$MANAGED"
t_has "archive: sessions" "nvim/ide/sessions/nvim-work/p.vim" "$MANAGED"
t_has "archive: the keymap data (generated Lua)" "lua/shell_managed/ide_keymaps_data.lua" "$CONFIG"
t_has "archive: the runtime (generated Lua)" "lua/shell_managed/ide_nav.lua" "$CONFIG"
t_has "archive: the managed settings" "lua/shell_managed/ide.lua" "$CONFIG"
t_lacks "archive: secrets stay out" "api_token.txt" "$MANAGED"
t_lacks "archive: the transient registry lock stays out" ".lock" "$MANAGED"

rm -rf "$SHELL_NVIM_IDE_DIR" "$SHELL_NVIM_PROFILES_DIR/work" "$RT"
t_eq "wiped: limits gone" "no" "$(exists "$SHELL_NVIM_IDE_LIMITS_FILE")"
t_rc "backup::restore" 0 shell::nvim::backup::restore -y --force --profile work "$A"
t_eq "restored: limits.conf" "$LIMITS_BEFORE" "$(cat "$SHELL_NVIM_IDE_LIMITS_FILE")"
t_eq "restored: aliases.sh" "$ALIASES_BEFORE" "$(cat "$SHELL_NVIM_IDE_ALIASES_FILE")"
t_eq "restored: keymap data" "$DATA_BEFORE" "$(cat "$RT/ide_keymaps_data.lua")"
t_eq "restored: managed settings" "$IDELUA_BEFORE" "$(cat "$RT/ide.lua")"
t_eq "restored: projects" "$PROJECTS_BEFORE" "$(cat "$SHELL_NVIM_IDE_PROJECTS_FILE")"
t_eq "restored: session" "session" "$(cat "$SHELL_NVIM_IDE_SESSION_DIR/nvim-work/p.vim")"
t_eq "restored: the keymap profile flag" "on" "$(state keymap.vscode)"
t_eq "restored: a navigation flag" "on" "$(state nav.goto)"
t_eq "restored: the limit is in effect" "5" "$(shell::nvim::ide::limits get perf.max_terminals)"
t_eq "restored: the aliases file still has its header" "GENERATED" "$(head -n 1 "$SHELL_NVIM_IDE_ALIASES_FILE" | grep -o GENERATED)"

t_done
