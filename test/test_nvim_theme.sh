#!/usr/bin/env bash
# shell::nvim::theme::* : list, apply (exclusive choice, managed Lua, plugin sync), current, reset, the statusline option,
# the fzf picker, drop-in themes and a hostile colorscheme name. The plugin sync is a recorder; fzf is a fake.
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup
. "$SHELL_TEST_ROOT/test/support/nvim_toolkit.sh"
unset NVIM_APPNAME XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME
nv_fake_fzf

SYNC_LOG="$HOME/sync.log"
: >"$SYNC_LOG"
SYNC_RC=0
shell::nvim::plugin::sync() {
	printf '%s\n' "$*" >>"$SYNC_LOG"
	return "$SYNC_RC"
}

C="$HOME/.config/nvim-work"
F="$SHELL_NVIM_PROFILES_DIR/work/features.conf"
M="$C/lua/plugins/zz_managed.lua"
MI="$C/lua/shell_managed/init.lua"
fz() { cat "$FAKE_FZF_DIR/$1.$2" 2>/dev/null; }
reset() {
	: >"$SYNC_LOG"
	SYNC_RC=0
	find "$FAKE_FZF_DIR" -type f -delete
	FAKE_FZF_PICKS=""
}
shell::nvim::profile::create work --preset standard >/dev/null 2>&1

# --- bad input -----------------------------------------------------------------
for fn in list apply current reset fzf; do
	t_rc "$fn: help" 0 shell::nvim::theme::$fn -h
	t_rc "$fn: unknown option" 2 shell::nvim::theme::$fn --bogus
done
t_rc "apply: no name" 2 shell::nvim::theme::apply --profile work
t_rc "apply: two names" 2 shell::nvim::theme::apply dracula nord
t_rc "apply: invalid name" 2 shell::nvim::theme::apply 'a b'
t_rc "apply: path-like name" 2 shell::nvim::theme::apply '../x'
t_rc "apply: unknown theme" 3 shell::nvim::theme::apply nope
t_has "apply: lists what exists" "dracula" "$T_OUT"
t_rc "apply: a feature that is not a theme" 3 shell::nvim::theme::apply statusline_follow
t_rc "apply: --profile without value" 2 shell::nvim::theme::apply --profile
t_eq "bad input wrote nothing" "no" "$([ -e "$F" ] && echo yes || echo no)"

# --- list and current -----------------------------------------------------------------
t_rc "list" 0 shell::nvim::theme::list --profile work
for n in dracula monokai tokyonight catppuccin gruvbox onedark nord; do t_has "list: $n" "$n" "$T_OUT"; done
t_has "list: Sublime look is described" "Sublime Text" "$T_OUT"
t_lacks "list: the statusline option is not a theme" "statusline_follow" "$T_OUT"
t_rc "list --names" 0 shell::nvim::theme::list --names
t_eq "list --names: seven" "7" "$(printf '%s\n' "$T_OUT" | grep -c .)"
t_rc "current: none" 0 shell::nvim::theme::current --profile work
t_eq "current: none by default" "none" "$T_OUT"

# --- apply -------------------------------------------------------------------------------
t_rc "apply -n" 0 shell::nvim::theme::apply -n dracula --profile work
t_eq "apply -n: nothing written" "no" "$([ -e "$F" ] && echo yes || echo no)"
t_has "apply -n: plugin sync is a dry run too" "-n --profile work" "$(cat "$SYNC_LOG")"
reset
t_rc "apply dracula" 0 shell::nvim::theme::apply dracula --profile work
t_eq "apply: current" "dracula" "$(shell::nvim::theme::current --profile work)"
t_has "apply: flag" "theme.dracula=on" "$(cat "$F")"
t_has "apply: plugin spec in the managed layer" '"Mofiqul/dracula.nvim"' "$(cat "$M")"
t_has "apply: colorscheme applied after all plugins" 'pcall(vim.cmd.colorscheme, "dracula")' "$(cat "$M")"
t_has "apply: waits for LazyDone" 'pattern = "LazyDone"' "$(cat "$M")"
t_has "apply: Lua helper knows the theme" 'M.theme = "dracula"' "$(cat "$MI")"
t_has "apply: other themes disabled" '{ "tanvirtin/monokai.nvim", enabled = false }' "$(cat "$M")"
t_has "apply: plugin sync ran for the profile" "--profile work" "$(cat "$SYNC_LOG")"
t_rc "list marks the active theme" 0 shell::nvim::theme::list --profile work
t_has "list: marker" "*  dracula" "$T_OUT"
reset
t_rc "apply again: already active" 0 shell::nvim::theme::apply dracula --profile work
t_has "apply again: says so" "already on" "$T_OUT"
t_rc "apply monokai (Sublime look)" 0 shell::nvim::theme::apply theme.monokai --profile work
t_eq "exclusive: monokai is current" "monokai" "$(shell::nvim::theme::current --profile work)"
t_has "exclusive: dracula off" "theme.dracula=off" "$(cat "$F")"
t_has "exclusive: dracula plugin disabled" '{ "Mofiqul/dracula.nvim", enabled = false }' "$(cat "$M")"
t_has "exclusive: monokai spec" '"tanvirtin/monokai.nvim", name = "monokai"' "$(cat "$M")"
t_has "exclusive: monokai colorscheme" 'colorscheme, "monokai"' "$(cat "$M")"
t_lacks "exclusive: one colorscheme only" '"dracula")' "$(cat "$M")"
reset
t_rc "apply --no-sync" 0 shell::nvim::theme::apply nord --profile work --no-sync
t_eq "no-sync: no plugin sync" "" "$(cat "$SYNC_LOG")"
t_eq "no-sync: still applied" "nord" "$(shell::nvim::theme::current --profile work)"
reset
SYNC_RC=1
t_rc "apply: a failing sync is a warning" 0 shell::nvim::theme::apply gruvbox --profile work
t_has "apply: failing sync is explained" "installed at the next Neovim start" "$T_OUT"
t_eq "apply: choice kept" "gruvbox" "$(shell::nvim::theme::current --profile work)"
reset

# --- statusline follows the theme ------------------------------------------------------------
t_lacks "statusline: not forced by default" 'opts = { options = { theme = "auto" } }' "$(cat "$M")"
t_rc "statusline: switch on" 0 shell::nvim::feature::enable --profile work theme.statusline_follow
t_has "statusline: spec added" 'opts = { options = { theme = "auto" } }' "$(cat "$M")"
t_rc "statusline: switch off" 0 shell::nvim::feature::disable --profile work theme.statusline_follow
t_lacks "statusline: spec gone" 'opts = { options = { theme = "auto" } }' "$(cat "$M")"
t_rc "statusline: needs the statusline" 0 shell::nvim::feature::disable --profile work -y ui.statusline
t_rc "statusline: switching it on needs the statusline" 2 shell::nvim::feature::enable --profile work theme.statusline_follow </dev/null
t_rc "statusline: accepted with -y" 0 shell::nvim::feature::enable --profile work -y theme.statusline_follow
t_has "statusline: both on" "ui.statusline=on" "$(cat "$F")"
reset

# --- reset ---------------------------------------------------------------------------------------
t_rc "reset" 0 shell::nvim::theme::reset --profile work
t_eq "reset: no theme" "none" "$(shell::nvim::theme::current --profile work)"
t_lacks "reset: no colorscheme call" "LazyDone" "$(cat "$M")"
t_has "reset: Lua helper has no theme" "M.theme = nil" "$(cat "$MI")"
t_rc "reset again" 0 shell::nvim::theme::reset --profile work
t_has "reset again: says so" "No managed theme" "$T_OUT"
shell::nvim::theme::apply dracula --profile work --no-sync >/dev/null 2>&1
t_rc "reset -n" 0 shell::nvim::theme::reset -n --profile work
t_eq "reset -n: unchanged" "dracula" "$(shell::nvim::theme::current --profile work)"

# --- fzf picker --------------------------------------------------------------------------------------
reset
export FAKE_FZF_PREVIEW=nord
t_rc "fzf: Esc changes nothing" 0 shell::nvim::theme::fzf --profile work
unset FAKE_FZF_PREVIEW
t_eq "fzf: still dracula" "dracula" "$(shell::nvim::theme::current --profile work)"
t_has "fzf: list shows descriptions" "Nord: calm arctic blues and greys" "$(fz stdin 1)"
t_has "fzf: the active one is marked" "* dracula" "$(fz stdin 1)"
t_has "fzf: header says which is active" "Active: dracula" "$(fz args 1)"
t_has "fzf: preview describes the pick" "Colorscheme: nord" "$(fz preview 1)"
t_has "fzf: preview names the plugin" "Plugin: gbprod/nord.nvim" "$(fz preview 1)"
reset
FAKE_FZF_PICKS="nord"
t_rc "fzf: pick applies" 0 shell::nvim::theme::fzf --profile work
t_eq "fzf: applied" "nord" "$(shell::nvim::theme::current --profile work)"
t_has "fzf: plugin sync ran" "--profile work" "$(cat "$SYNC_LOG")"
reset
FAKE_FZF_PICKS="onedark"
t_rc "fzf -n: only prints" 0 shell::nvim::theme::fzf --profile work -n
t_eq "fzf -n: unchanged" "nord" "$(shell::nvim::theme::current --profile work)"
t_has "fzf -n: says what it would do" "would set theme.onedark=on" "$T_OUT"

# --- the manager header shows the theme --------------------------------------------------------------------
t_has "manage header: theme" "theme: nord" "$(_shell::nvim::menu_header work)"
t_rc "manage: theme entries are registered" 0 shell::nvim::manage --list
t_has "manage: Themes group" "30-themes/pick" "$T_OUT"

# --- drop-in themes and hostile names ------------------------------------------------------------------------
RD="$SHELL_NVIM_REGISTRY_USER_DIR"
mkdir -p "$RD"
printf '{ "me/mine.nvim", lazy = false },\n' >"$RD/mine.lua"
cat >"$RD/themes.conf" <<'REG'
[feature theme.mine]
group = theme
desc = My own theme
default = off
exclusive = theme
plugin = me/mine.nvim
spec = mine.lua
colorscheme = my-scheme

[feature theme.evil]
group = theme
desc = Hostile colorscheme name
default = off
exclusive = theme
colorscheme = x"); os.exit() --
REG
t_rc "drop-in: theme is listed" 0 shell::nvim::theme::list --names
t_has "drop-in: mine" "mine" "$T_OUT"
t_rc "drop-in: apply" 0 shell::nvim::theme::apply mine --profile work --no-sync
t_has "drop-in: colorscheme" 'colorscheme, "my-scheme"' "$(cat "$M")"
t_rc "hostile colorscheme name: applied but ignored" 0 shell::nvim::theme::apply evil --profile work --no-sync
t_has "hostile: warned" "ignoring the colorscheme name" "$T_OUT"
t_lacks "hostile: nothing injected into Lua" "os.exit" "$(cat "$M")"
t_lacks "hostile: nothing in the helper either" "os.exit" "$(cat "$MI")"

t_done
