#!/usr/bin/env bash
# The diagnostics of IDE mode: shell::nvim::ide::doctor (one report, no secrets), ::bisect (features off for one run, saved flags
# and config untouched) and ::termkeys (Terminal-mode keymaps and autocmds), plus the timeout fallback they rely on when the system has
# no `timeout` (macOS). nvim is a fake except for the termkeys check, which needs a real one. No network, no package manager.
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup
. "$SHELL_TEST_ROOT/test/support/nvim_toolkit.sh"
unset NVIM_APPNAME XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME SHELL_NVIM_FLAGS_OFF
REAL_NVIM="$(command -v nvim 2>/dev/null || true)"
nv_fake_fzf
nv_fake_nvim
shell::nvim::plugin::sync() { return 0; }
shell::nvim::profile::create work --preset standard >/dev/null 2>&1
C="$HOME/.config/nvim-work"
FLAGS="$(_shell::nvim::flags_file work)"
sum() { find "$1" -type f | LC_ALL=C sort | while IFS= read -r f; do
	printf '%s ' "$f"
	cksum <"$f"
done; }

# --- the timeout fallback ------------------------------------------------------------------------------------------------------------
BASH_BIN="$(command -v bash)"
NOTO="$HOME/notimeout"
mkdir -p "$NOTO"
for b in sleep sh bash mktemp rm kill cat printf true false dirname tr date uname; do p="$(command -v "$b" 2>/dev/null)" && [ -x "$p" ] && ln -sf "$p" "$NOTO/$b"; done
t_rc "without timeout: a command that finishes keeps its status" 0 env PATH="$NOTO" "$BASH_BIN" -c ". $SHELL_TEST_ROOT/src/shell.sh >/dev/null 2>&1; _shell::nvim::with_timeout 5 true"
t_rc "without timeout: its failure status is kept" 1 env PATH="$NOTO" "$BASH_BIN" -c ". $SHELL_TEST_ROOT/src/shell.sh >/dev/null 2>&1; _shell::nvim::with_timeout 5 false"
start=$(date +%s)
rc=0
env PATH="$NOTO" "$BASH_BIN" -c ". $SHELL_TEST_ROOT/src/shell.sh >/dev/null 2>&1; _shell::nvim::with_timeout 1 sleep 20" || rc=$?
t_eq "without timeout: a command that runs too long is stopped with 124" "124" "$rc"
t_eq "without timeout: and it is stopped in time" "yes" "$([ $(($(date +%s) - start)) -lt 10 ] && echo yes || echo no)"

# --- flags off for one run ----------------------------------------------------------------------------------------------------------
shell::nvim::feature::enable --profile work -y ide.terminal nav.goto perf.bigfile >/dev/null 2>&1
t_eq "flag_state honours the one-run list by key" "off" "$(SHELL_NVIM_FLAGS_OFF=ide.terminal _shell::nvim::flag_state work ide.terminal)"
t_eq "and by group" "off" "$(SHELL_NVIM_FLAGS_OFF=nav _shell::nvim::flag_state work nav.goto)"
t_eq "other features are unaffected" "on" "$(SHELL_NVIM_FLAGS_OFF=nav _shell::nvim::flag_state work ide.terminal)"

# --- bisect -------------------------------------------------------------------------------------------------------------------------
t_rc "bisect: nothing to switch off" 2 shell::nvim::ide::bisect --profile work
t_rc "bisect: unknown feature" 2 shell::nvim::ide::bisect --profile work --off nope.nothing
t_rc "bisect: help" 0 shell::nvim::ide::bisect -h
t_rc "bisect: dry run" 0 shell::nvim::ide::bisect --profile work --safe -n
t_has "bisect: dry run says what is off" "ide,nav,keymap,gitview,perf" "$T_OUT"
before="$(sum "$C")"
flags_before="$(cat "$FLAGS")"
: >"$FAKE_NVIM_LOG"
cat >"$HOME/fakebin/hook.sh" <<'HOOK'
cp "$XDG_CONFIG_HOME/${NVIM_APPNAME}/lua/shell_managed/init.lua" "$HOME/seen-init.lua" 2>/dev/null
printf 'XDG_CONFIG_HOME=%s\n' "$XDG_CONFIG_HOME" >>"$HOME/seen-env"
HOOK
export FAKE_NVIM_HOOK="$HOME/fakebin/hook.sh"
rm -f "$HOME/seen-init.lua" "$HOME/seen-env"
t_rc "bisect --safe starts nvim" 0 shell::nvim::ide::bisect --profile work --safe
unset FAKE_NVIM_HOOK
t_has "the copy had the terminal off" '["ide.terminal"] = false' "$(cat "$HOME/seen-init.lua" 2>/dev/null)"
t_has "and navigation off" '["nav.goto"] = false' "$(cat "$HOME/seen-init.lua" 2>/dev/null)"
t_has "nvim ran from a temporary config home" "shell-nvim-bisect" "$(cat "$HOME/seen-env" 2>/dev/null)"
t_eq "the real config is untouched" "$before" "$(sum "$C")"
t_eq "the saved flags are untouched" "$flags_before" "$(cat "$FLAGS")"
t_eq "the temporary copy is removed" "0" "$(find "$(shell::os::temp_dir)" -maxdepth 1 -name 'shell-nvim-bisect.*' 2>/dev/null | wc -l | tr -d ' ')"
t_has "arguments after -- reach nvim" "ARGS=--clean file.txt" "$(
	shell::nvim::ide::bisect --profile work --off perf -- --clean file.txt >/dev/null 2>&1
	cat "$FAKE_NVIM_LOG"
)"

# --- doctor -------------------------------------------------------------------------------------------------------------------------
export ANTHROPIC_API_KEY="sk-secret-value-123" OPENAI_API_KEY="sk-other-456" GITHUB_TOKEN="ghp_tokenvalue789"
rep="$(shell::nvim::ide::doctor --profile work 2>&1)"
t_has "doctor: system section" "== System ==" "$rep"
t_has "doctor: shell section" "== Shell and terminal ==" "$rep"
t_has "doctor: architecture" "$(uname -m)" "$rep"
t_has "doctor: the profile" "work (NVIM_APPNAME=nvim-work)" "$rep"
t_has "doctor: the keymap profile" "keymap profile:" "$rep"
t_has "doctor: enabled features" "ide.terminal" "$rep"
t_has "doctor: PATH of this shell" "this shell:" "$rep"
t_has "doctor: tools" "git:" "$rep"
t_has "doctor: ends" "(end of report)" "$rep"
t_lacks "doctor: no API key" "sk-secret-value-123" "$rep"
t_lacks "doctor: no other key" "sk-other-456" "$rep"
t_lacks "doctor: no token" "ghp_tokenvalue789" "$rep"
t_rc "doctor: --no-nvim" 0 shell::nvim::ide::doctor --profile work --no-nvim
t_has "doctor: --no-nvim skips Neovim" "(skipped)" "$T_OUT"
t_rc "doctor: unknown option" 2 shell::nvim::ide::doctor --bogus
t_rc "doctor: help" 0 shell::nvim::ide::doctor -h
unset ANTHROPIC_API_KEY OPENAI_API_KEY GITHUB_TOKEN

# --- termkeys -----------------------------------------------------------------------------------------------------------------------
t_rc "termkeys: help" 0 shell::nvim::ide::termkeys -h
t_rc "termkeys: unknown option" 2 shell::nvim::ide::termkeys --bogus
t_rc "termkeys: dry run" 0 shell::nvim::ide::termkeys --profile work -n
if [ -n "$REAL_NVIM" ]; then
	SHELL_NVIM_BIN="$REAL_NVIM"
	export SHELL_NVIM_BIN
	cat >"$C/init.lua" <<'LUA'
vim.keymap.set("t", "<C-r>", "<C-r>", { desc = "test mapping that steals a shell key" })
vim.keymap.set("t", "<C-\\><C-\\>", "<C-\\><C-n>", { desc = "test toggle" })
vim.api.nvim_create_autocmd("TermOpen", { group = vim.api.nvim_create_augroup("probe", {}), callback = function() end, desc = "probe autocmd" })
LUA
	out="$(shell::nvim::ide::termkeys --profile work 2>&1)"
	t_has "termkeys: lists a terminal keymap" "test toggle" "$out"
	t_has "termkeys: marks a key the shell needs" "[!] the shell uses this key: history search" "$out"
	t_has "termkeys: lists the autocmds" "probe autocmd" "$out"
	unset SHELL_NVIM_BIN
fi

t_done
