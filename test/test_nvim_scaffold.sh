#!/usr/bin/env bash
# shell::nvim::scaffold : presets, groups, picker, dry-run, never overwriting, the manifest and --status.
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup
unset NVIM_APPNAME XDG_CONFIG_HOME

C="$HOME/.config"
has() { [ -e "$1" ] && echo yes || echo no; }

# --- the selection -----------------------------------------------------------------
t_rc "list: minimal" 0 shell::nvim::scaffold --preset minimal --list
min="$T_OUT"
t_has "minimal: entry point" "init.lua" "$min"
t_has "minimal: treesitter" "lua/plugins/treesitter.lua" "$min"
t_has "minimal: the telescope picker" "lua/plugins/picker-telescope.lua" "$min"
t_lacks "minimal: no lsp" "lua/plugins/lsp.lua" "$min"
t_lacks "minimal: no dap" "lua/plugins/dap.lua" "$min"
t_has "minimal: the user layer" "lua/user/init.lua" "$min"
t_has "minimal: the tool list file" "mason-tools.txt" "$min"
t_rc "list: standard" 0 shell::nvim::scaffold --list
std="$T_OUT"
for f in lsp completion git format lint; do t_has "standard: $f" "lua/plugins/$f.lua" "$std"; done
t_has "standard: shared lsp setup" "lua/config/lsp.lua" "$std"
t_lacks "standard: no dap" "lua/plugins/dap.lua" "$std"
t_rc "list: full" 0 shell::nvim::scaffold --preset full --list
t_has "full: dap" "lua/plugins/dap.lua" "$T_OUT"
t_rc "list: fzf-lua picker" 0 shell::nvim::scaffold --preset minimal --picker fzf-lua --list
t_has "picker: fzf-lua" "lua/plugins/picker-fzf-lua.lua" "$T_OUT"
t_lacks "picker: not telescope" "picker-telescope" "$T_OUT"
t_rc "list: --with and --without" 0 shell::nvim::scaffold --preset minimal --with git,dap --without statusline,whichkey --list
t_has "with: git added" "lua/plugins/git.lua" "$T_OUT"
t_has "with: dap added" "lua/plugins/dap.lua" "$T_OUT"
t_lacks "without: statusline removed" "statusline.lua" "$T_OUT"
t_lacks "without: whichkey removed" "whichkey.lua" "$T_OUT"
t_has "without: treesitter kept" "treesitter.lua" "$T_OUT"

t_rc "bad preset" 2 shell::nvim::scaffold --preset huge --list
t_rc "bad picker" 2 shell::nvim::scaffold --picker ctrlp --list
t_rc "bad group" 2 shell::nvim::scaffold --with bogus --list
t_rc "bad group in --without" 2 shell::nvim::scaffold --without "git bogus" --list
t_rc "unknown option" 2 shell::nvim::scaffold --bogus
t_rc "option without value" 2 shell::nvim::scaffold --preset
t_rc "relative --dir" 2 shell::nvim::scaffold --dir rel/dir
t_rc "invalid profile" 2 shell::nvim::scaffold --profile "../x"
t_rc "help" 0 shell::nvim::scaffold -h

# --- writing -------------------------------------------------------------------------
shell::nvim::profile::create work >/dev/null 2>&1
W="$C/nvim-work"
t_rc "dry-run" 0 shell::nvim::scaffold -n --profile work --preset minimal
t_has "dry-run: says what would be created" "would create: $W/init.lua" "$T_OUT"
t_eq "dry-run wrote nothing" "no" "$(has "$W/init.lua")"
t_eq "dry-run wrote no manifest" "no" "$(has "$W/.shell-nvim.manifest")"

t_rc "scaffold minimal" 0 shell::nvim::scaffold --profile work --preset minimal
t_eq "init.lua is a file" "yes" "$([ -f "$W/init.lua" ] && echo yes || echo no)"
t_eq "init.lua is not a directory" "no" "$([ -d "$W/init.lua" ] && echo yes || echo no)"
t_eq "core options" "yes" "$(has "$W/lua/core/options.lua")"
t_eq "core keymaps" "yes" "$(has "$W/lua/core/keymaps.lua")"
t_eq "core autocmds" "yes" "$(has "$W/lua/core/autocmds.lua")"
t_eq "plugin manager bootstrap" "yes" "$(has "$W/lua/config/lazy.lua")"
t_has "bootstrap pins a lockfile" "lazy-lock.json" "$(cat "$W/lua/config/lazy.lua")"
t_eq "user layer" "yes" "$(has "$W/lua/user/init.lua")"
t_eq "no lsp in minimal" "no" "$(has "$W/lua/plugins/lsp.lua")"
t_eq "no temp files left" "0" "$(find "$W" -name '*.tmp.*' | wc -l | tr -d ' ')"
t_eq "manifest: one line per file" "$(shell::nvim::scaffold --preset minimal --list | wc -l | tr -d ' ')" "$(wc -l <"$W/.shell-nvim.manifest" | tr -d ' ')"

# --- never overwritten -----------------------------------------------------------------
printf -- '-- my keymaps\n' >"$W/lua/core/keymaps.lua"
printf -- '-- my plugin\n' >"$W/lua/plugins/mine.lua"
printf 'sentinel\n' >"$HOME/elsewhere.lua"
rm -f "$W/lua/user/init.lua" && ln -s "$HOME/elsewhere.lua" "$W/lua/user/init.lua"
t_rc "scaffold again: idempotent" 0 shell::nvim::scaffold --profile work --preset minimal
t_has "scaffold again: nothing created" "0 file(s) created" "$T_OUT"
t_eq "edited file untouched" "-- my keymaps" "$(cat "$W/lua/core/keymaps.lua")"
t_eq "extra plugin file untouched" "-- my plugin" "$(cat "$W/lua/plugins/mine.lua")"
t_eq "symlinked file not written through" "sentinel" "$(cat "$HOME/elsewhere.lua")"

t_rc "scaffold a bigger preset adds only what is absent" 0 shell::nvim::scaffold --profile work --preset full
t_eq "bigger preset: lsp added" "yes" "$(has "$W/lua/plugins/lsp.lua")"
t_eq "bigger preset: dap added" "yes" "$(has "$W/lua/plugins/dap.lua")"
t_eq "bigger preset: edit still intact" "-- my keymaps" "$(cat "$W/lua/core/keymaps.lua")"
rm "$W/lua/plugins/git.lua"
t_rc "a deleted file is recreated alone" 0 shell::nvim::scaffold --profile work --preset full
t_has "recreated one file" "1 file(s) created" "$T_OUT"
t_eq "git plugin is back" "yes" "$(has "$W/lua/plugins/git.lua")"

# --- status -----------------------------------------------------------------------------
t_rc "status" 0 shell::nvim::scaffold --profile work --status
t_has "status: edited file" "edited     lua/core/keymaps.lua" "$T_OUT"
t_has "status: untouched file" "unchanged  init.lua" "$T_OUT"
rm "$W/lua/plugins/dap.lua"
t_rc "status: after a deletion" 0 shell::nvim::scaffold --profile work --status
t_has "status: missing file" "missing    lua/plugins/dap.lua" "$T_OUT"
t_rc "status: no manifest" 3 shell::nvim::scaffold --dir "$HOME/nowhere" --status

# --- the active profile and --dir ---------------------------------------------------------
shell::nvim::profile::create other >/dev/null 2>&1
shell::nvim::profile::switch other >/dev/null 2>&1
shell::nvim::scaffold --preset minimal >/dev/null 2>&1
t_eq "default target is the active profile" "yes" "$(has "$C/nvim-other/init.lua")"
shell::nvim::profile::switch default >/dev/null 2>&1
t_rc "scaffold into a directory" 0 shell::nvim::scaffold --dir "$HOME/some where" --preset minimal
t_eq "--dir with a space" "yes" "$(has "$HOME/some where/init.lua")"
t_rc "profile create --preset" 0 shell::nvim::profile::create viapreset --preset minimal
t_eq "create --preset scaffolds" "yes" "$(has "$C/nvim-viapreset/lua/plugins/treesitter.lua")"
t_rc "profile create -n --preset" 0 shell::nvim::profile::create -n dry --preset minimal
t_eq "create -n --preset writes nothing" "no" "$(has "$C/nvim-dry")"

# --- templates ------------------------------------------------------------------------------
empty="$HOME/no-templates"
mkdir -p "$empty"
SHELL_NVIM_TEMPLATE_DIR="$empty" t_rc "missing templates" 3 shell::nvim::scaffold --dir "$HOME/x" --preset minimal
t_eq "missing templates wrote no partial config" "no" "$(has "$HOME/x/init.lua")"
for f in $(shell::nvim::scaffold --preset full --picker telescope --list) lua/plugins/picker-fzf-lua.lua; do
	[ -s "$SHELL_NVIM_TEMPLATE_DIR/$f" ] && t_ok || t_bad "template exists: $f"
done
if command -v luac >/dev/null 2>&1 || command -v luajit >/dev/null 2>&1; then
	chk="$(command -v luac || command -v luajit)"
	for f in $(cd "$SHELL_NVIM_TEMPLATE_DIR" && find . -name '*.lua' | sed 's|^\./||'); do
		case "$chk" in *luac) "$chk" -p "$SHELL_NVIM_TEMPLATE_DIR/$f" 2>/dev/null ;; *) "$chk" -bl "$SHELL_NVIM_TEMPLATE_DIR/$f" >/dev/null 2>&1 ;; esac && t_ok || t_bad "lua syntax: $f"
	done
fi

t_done
