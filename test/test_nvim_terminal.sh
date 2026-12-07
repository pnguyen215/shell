#!/usr/bin/env bash
# The terminal of IDE mode: it must stay usable whatever else is on. Under a real headless Neovim: a terminal that is running a
# command survives the memory caps and `clean`, there is a way back to Normal mode that does not need <C-\>, the toggle falls back
# to the built-in :terminal when the plugin is missing, and no keymap profile maps anything the shell needs in Terminal mode.
# Nothing touches the network or a package manager.
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup
. "$SHELL_TEST_ROOT/test/support/nvim_toolkit.sh"
unset NVIM_APPNAME XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME NVIM
REAL_NVIM="$(command -v nvim 2>/dev/null || true)"
nv_fake_fzf
nv_fake_nvim

shell::nvim::plugin::sync() { return 0; }
C="$HOME/.config/nvim-work"
RT="$C/lua/shell_managed"
shell::nvim::profile::create work --preset standard >/dev/null 2>&1

if [ -z "$REAL_NVIM" ]; then
	printf 'skip: no real nvim on PATH (Lua checks need one)\n'
	t_done
	exit 0
fi

shell::nvim::feature::enable --profile work -y perf.memory perf.bigfile nav.goto >/dev/null 2>&1
nvrun() {
	"$REAL_NVIM" --headless -u NONE -i NONE --cmd "set rtp^=$C" -c "lua $1" -c "qa!" 2>&1 | tr -d '\r'
}
P="require('shell_managed.ide_perf')"

# A hidden terminal whose shell is running a command is work in progress: clean must keep it.
t_eq "clean keeps a hidden terminal that is running a command" "yes|-1" "$(nvrun "vim.o.hidden = true; vim.notify = function() end; vim.cmd('terminal sleep 30'); local b = vim.api.nvim_get_current_buf(); local j = vim.b.terminal_job_id; vim.cmd('enew'); $P.clean(); vim.wait(200); io.stdout:write((vim.api.nvim_buf_is_valid(b) and 'yes' or 'no') .. '|' .. vim.fn.jobwait({ j }, 0)[1]); vim.fn.jobstop(j)")"
t_eq "the terminal cap keeps terminals that are running commands" "4" "$(nvrun "vim.o.hidden = true; vim.notify = function() end; $P.memory_enable(); for _ = 1, 3 do vim.cmd('terminal sleep 30') end; vim.cmd('terminal sleep 30'); vim.wait(400); local n = 0; for _, b in ipairs(vim.api.nvim_list_bufs()) do if vim.bo[b].buftype == 'terminal' and vim.fn.jobwait({ vim.b[b].terminal_job_id }, 0)[1] == -1 then n = n + 1 end end; io.stdout:write(tostring(n)); vim.cmd('silent! %bwipeout!')")"
t_eq "a terminal owned by the toggle plugin is never closed by clean" "yes" "$(nvrun "vim.o.hidden = true; vim.notify = function() end; vim.cmd('terminal'); vim.bo.filetype = 'toggleterm'; local b = vim.api.nvim_get_current_buf(); vim.cmd('enew'); $P.clean(); io.stdout:write(vim.api.nvim_buf_is_valid(b) and 'yes' or 'no')")"
t_eq "an idle hidden plain terminal is still released" "no" "$(nvrun "vim.o.hidden = true; vim.notify = function() end; vim.cmd('terminal true'); local b = vim.api.nvim_get_current_buf(); vim.cmd('enew'); vim.wait(300); $P.clean(); io.stdout:write(vim.api.nvim_buf_is_valid(b) and 'yes' or 'no')")"
t_eq "a shell at its prompt is idle and is released" "no" "$(nvrun "vim.o.hidden = true; vim.notify = function() end; vim.o.shell = 'sh'; vim.cmd('terminal'); local b = vim.api.nvim_get_current_buf(); vim.wait(300); vim.cmd('enew'); $P.clean(); io.stdout:write(vim.api.nvim_buf_is_valid(b) and 'yes' or 'no')")"
t_eq "a shell with a running child process is kept" "yes" "$(nvrun "vim.o.hidden = true; vim.notify = function() end; vim.cmd([[terminal sh -c 'sleep 30; echo done']]); local b = vim.api.nvim_get_current_buf(); local j = vim.b.terminal_job_id; vim.wait(300); vim.cmd('enew'); $P.clean(); io.stdout:write(vim.api.nvim_buf_is_valid(b) and 'yes' or 'no'); vim.fn.jobstop(j)")"

# --- the terminal panel spec: way back to Normal mode, and the built-in :terminal as a fallback ---------------------------------------
SPEC="$SHELL_NVIM_REGISTRY_DIR/ide/terminal.lua"
spec_run() {
	"$REAL_NVIM" --headless -u NONE -i NONE -c "lua local spec = dofile('$SPEC'); local function key(lhs, mode) for _, k in ipairs(spec.keys) do if k[1] == lhs and (k.mode or 'n') == (mode or 'n') then return k end end end; $1" -c "qa!" 2>&1 | tr -d '\r'
}
t_eq "the panel key is a function with a fallback, not a bare command" "function" "$(spec_run "io.stdout:write(type(key([[<C-\\>]])[2]))")"
t_eq "without the plugin the toggle opens the built-in terminal" "terminal" "$(spec_run "vim.notify = function() end; key([[<C-\\>]])[2](); io.stdout:write(vim.bo.buftype)")"
t_has "and says why" "toggleterm" "$(spec_run "local m = ''; vim.notify = function(x) m = m .. x end; key([[<C-\\>]])[2](); io.stdout:write(m)")"
t_eq "<Esc><Esc> leaves Terminal mode in a terminal buffer" "<C-\\><C-n>" "$(spec_run "spec.init(); vim.cmd('terminal'); local m = vim.fn.maparg('<Esc><Esc>', 't', false, true); io.stdout:write(m.rhs or 'none')")"
t_eq "a lone <Esc> is not mapped: the shell keeps it" "" "$(spec_run "spec.init(); vim.cmd('terminal'); io.stdout:write(vim.fn.maparg('<Esc>', 't'))")"

t_done
