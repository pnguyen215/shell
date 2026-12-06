#!/usr/bin/env bash
# Performance and memory of IDE mode: shell::nvim::ide::perf (startup against a budget, slowest plugins), status and clean of a
# running Neovim, the perf.* features and their presets, and the Lua runtime (large files, hidden-buffer and terminal caps, bounded
# sessions and undo, search excludes) under a real headless Neovim when one is installed. nvim is a fake for the startup
# measurements; nothing touches the network or a package manager.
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
state() { shell::nvim::feature::status --profile work --format keys | sed -n "s/^$1=//p"; }
shell::nvim::profile::create work --preset standard >/dev/null 2>&1
REG="$SHELL_NVIM_REGISTRY_DIR"

# --- registry, presets ------------------------------------------------------------------------------------------------------------
for k in perf.bigfile perf.memory; do
	rec="$(_shell::nvim::feature_record "$k")"
	t_eq "$k: default off" "off" "$(_shell::nvim::rec_field "$rec" 5)"
	t_has "$k: plain-language description" " " "$(_shell::nvim::rec_field "$rec" 4)"
	t_eq "$k: spec exists" "yes" "$([ -f "$REG/$(_shell::nvim::rec_field "$rec" 9)" ] && echo yes || echo no)"
done
t_rc "apply full" 0 shell::nvim::ide::apply full -y --profile work
for k in nav.goto nav.hover nav.calls perf.bigfile perf.memory gitview.history gitview.blame gitview.graph gitview.diff; do
	t_eq "full turns $k on" "on" "$(state "$k")"
done
t_eq "full does not turn the mouse on" "off" "$(state nav.mouse)"
t_rc "apply minimal" 0 shell::nvim::ide::apply minimal -y --profile work
for k in nav.goto nav.hover nav.calls perf.bigfile perf.memory gitview.history gitview.blame gitview.graph gitview.diff; do
	t_eq "minimal turns $k off again (a preset is exact)" "off" "$(state "$k")"
done
t_rc "apply standard" 0 shell::nvim::ide::apply standard -y --profile work
t_eq "standard: navigation and large-file protection" "onononoff" "$(state nav.goto)$(state nav.hover)$(state perf.bigfile)$(state perf.memory)"
t_rc "ide list shows the new components" 0 shell::nvim::ide::list --profile work
t_has "list: perf.memory" "perf.memory" "$T_OUT"
t_has "list: gitview.diff" "gitview.diff" "$(shell::nvim::ide::list --profile work)"

# --- startup measurements ----------------------------------------------------------------------------------------------------------
nv_perf_hook() {
	export FAKE_NVIM_HOOK="$HOME/fakebin/perf-hook.sh" FAKE_RUN_COUNT="$HOME/run-count"
	: >"$FAKE_RUN_COUNT"
	cat >"$FAKE_NVIM_HOOK" <<'HOOK'
case "$*" in
*--startuptime*)
	prev=""
	for a in "$@"; do
		[ "$prev" = "--startuptime" ] && log="$a"
		prev="$a"
	done
	echo x >>"$FAKE_RUN_COUNT"
	n="$(wc -l <"$FAKE_RUN_COUNT" | tr -d ' ')"
	ms="$(printf '%s\n' $FAKE_STARTUP_MS | sed -n "${n}p")"
	[ -n "$ms" ] || ms="$(printf '%s\n' $FAKE_STARTUP_MS | tail -n 1)"
	{
		printf '000.010  000.010: --- NVIM STARTING ---\n'
		printf '010.000  001.000  000.400: sourcing /h/.local/share/nvim-work/lazy/tiny.nvim/plugin/tiny.lua\n'
		printf '020.000  040.000  038.000: sourcing /h/.local/share/nvim-work/lazy/telescope.nvim/plugin/telescope.lua\n'
		printf '021.000  002.000  002.000: sourcing /h/.local/share/nvim-work/lazy/telescope.nvim/plugin/other.lua\n'
		printf '022.000  012.000  012.000: sourcing /h/.local/share/nvim-work/lazy/lualine.nvim/plugin/lualine.lua\n'
		printf '%s  000.100: VimEnter autocommands\n' "${FAKE_FIRST_MS:-060.000}"
		printf '%s  000.001: --- NVIM STARTED ---\n' "$ms"
	} >"$log"
	;;
esac
HOOK
}
nv_perf_hook
export FAKE_STARTUP_MS="100.000" FAKE_FIRST_MS="060.000"
t_rc "perf within the budget" 0 shell::nvim::ide::perf --profile work --runs 1
t_has "perf: total" "total startup" "$T_OUT"
t_has "perf: the measured total" "100.0 ms" "$T_OUT"
t_has "perf: first usable editor" "first usable editor" "$T_OUT"
t_has "perf: first editor value" "60.0 ms" "$T_OUT"
t_has "perf: ok" "ok" "$T_OUT"
t_has "perf: lists the slowest plugin first" "telescope.nvim" "$(shell::nvim::ide::perf --profile work --runs 1 --top 1)"
t_lacks "perf: --top 1 lists one" "lualine.nvim" "$(shell::nvim::ide::perf --profile work --runs 1 --top 1)"
t_has "perf: self times of one plugin are added up" "40.0 ms" "$(shell::nvim::ide::perf --profile work --runs 1)"
t_has "perf: a slow plugin is flagged" "SLOW" "$(shell::nvim::ide::perf --profile work --runs 1)"
t_lacks "perf: a fast plugin is not" "tiny.nvim                      0.4 ms   SLOW" "$(shell::nvim::ide::perf --profile work --runs 1)"
t_rc "perf -q" 0 shell::nvim::ide::perf --profile work --runs 1 -q
t_lacks "perf -q: no plugin list" "Slowest plugins" "$T_OUT"
: >"$FAKE_RUN_COUNT"
export FAKE_STARTUP_MS="300.000"
t_rc "perf over the budget" 1 shell::nvim::ide::perf --profile work --runs 1
t_has "perf: says OVER" "OVER" "$T_OUT"
t_has "perf: says what to do" "shell::nvim::ide::limits set perf.startup_budget_ms" "$T_OUT"
t_rc "perf with a larger --budget" 0 shell::nvim::ide::perf --profile work --runs 1 --budget 400
export FAKE_STARTUP_MS="100.000" FAKE_FIRST_MS="150.000"
t_rc "perf: the first-editor budget alone can fail it" 1 shell::nvim::ide::perf --profile work --runs 1
t_has "perf: first editor OVER" "OVER" "$T_OUT"
shell::nvim::ide::limits set perf.first_editor_budget_ms 200 --profile work >/dev/null 2>&1
t_rc "perf: the budget is configurable" 0 shell::nvim::ide::perf --profile work --runs 1
shell::nvim::ide::limits reset perf.first_editor_budget_ms --profile work >/dev/null 2>&1
export FAKE_FIRST_MS="060.000" FAKE_STARTUP_MS="100.000 200.000 300.000"
: >"$FAKE_RUN_COUNT"
t_has "perf: the median of several runs" "200.0 ms" "$(shell::nvim::ide::perf --profile work --runs 3)"
t_rc "perf: unknown option" 2 shell::nvim::ide::perf --bogus
t_rc "perf: --runs 0" 2 shell::nvim::ide::perf --runs 0
t_rc "perf: --runs not a number" 2 shell::nvim::ide::perf --runs many
t_rc "perf: --runs too large" 2 shell::nvim::ide::perf --runs 500
t_rc "perf: --budget not a number" 2 shell::nvim::ide::perf --budget soon
t_rc "perf: --top without a value" 2 shell::nvim::ide::perf --top
t_rc "perf: unknown profile" 3 shell::nvim::ide::perf --profile ghost --runs 1
: >"$FAKE_RUN_COUNT"
t_rc "perf -n" 0 shell::nvim::ide::perf --profile work -n
t_has "perf -n: the command" "--startuptime" "$T_OUT"
t_eq "perf -n: nothing ran" "0" "$(wc -l <"$FAKE_RUN_COUNT" | tr -d ' ')"
t_rc "perf: help" 0 shell::nvim::ide::perf -h

# --- status and clean of a running Neovim -----------------------------------------------------------------------------------------------
unset FAKE_NVIM_HOOK
: >"$FAKE_NVIM_LOG"
export FAKE_NVIM_OUT="buffers=4 listed=3 hidden=2 modified=1 lsp_clients=1 terminals=2"
t_rc "status with --server" 0 shell::nvim::ide::status --server /tmp/test.sock
t_has "status: the counts" "buffers=4 listed=3 hidden=2 modified=1 lsp_clients=1 terminals=2" "$T_OUT"
t_has "status: the limits" "max_terminals=3" "$T_OUT"
t_has "status asked the server" "--server /tmp/test.sock --remote-expr" "$(cat "$FAKE_NVIM_LOG")"
t_rc "status from inside Neovim (\$NVIM)" 0 env NVIM=/tmp/inside.sock bash -c ". '$SHELL_SRC_DIR/shell.sh' >/dev/null 2>&1; PATH='$PATH' shell::nvim::ide::status"
export FAKE_NVIM_RC=1
t_rc "status: nobody answers" 0 shell::nvim::ide::status --server /tmp/dead.sock
t_has "status: says so and still shows the limits" "No running Neovim answered" "$T_OUT"
unset FAKE_NVIM_RC
t_rc "status -n" 0 shell::nvim::ide::status --server /tmp/test.sock -n
t_has "status -n: the command" "[dry-run] nvim --server /tmp/test.sock" "$T_OUT"
t_rc "status: --server without a value" 2 shell::nvim::ide::status --server
t_rc "status: unknown option" 2 shell::nvim::ide::status --bogus
t_rc "clean without --yes and without a terminal" 2 shell::nvim::ide::clean --server /tmp/test.sock
export FAKE_NVIM_OUT="Released 2 hidden buffer(s)"
t_rc "clean -y" 0 shell::nvim::ide::clean -y --server /tmp/test.sock
t_has "clean: reports" "Released idle resources" "$T_OUT"
t_rc "clean -n" 0 shell::nvim::ide::clean -n --server /tmp/test.sock
t_has "clean -n: the command" "[dry-run] nvim --server /tmp/test.sock --remote-expr clean()" "$T_OUT"
export FAKE_NVIM_RC=1
t_rc "clean: nobody answers" 0 shell::nvim::ide::clean -y --server /tmp/dead.sock
t_has "clean: says so" "nothing to clean" "$T_OUT"
unset FAKE_NVIM_RC FAKE_NVIM_OUT
t_rc "clean: unknown option" 2 shell::nvim::ide::clean --bogus
t_rc "clean: help" 0 shell::nvim::ide::clean -h
t_rc "status: help" 0 shell::nvim::ide::status -h

# --- the Lua runtime under a real Neovim -------------------------------------------------------------------------------------------------
if [ -n "$REAL_NVIM" ]; then
	shell::nvim::feature::enable --profile work -y perf.bigfile perf.memory >/dev/null 2>&1
	t_eq "runtime perf module written" "yes" "$([ -f "$RT/ide_perf.lua" ] && echo yes || echo no)"
	nvrun() {
		"$REAL_NVIM" --headless -u NONE -i NONE --cmd "set rtp^=$C" -c "lua $1" -c "qa!" 2>&1 | tr -d '\r'
	}
	D="$HOME/files"
	mkdir -p "$D"
	for i in 1 2 3 4 5 6; do printf 'file %s\n' "$i" >"$D/f$i.txt"; done
	head -c 3200000 /dev/zero | tr '\0' 'a' | fold -w 80 >"$D/big.txt"
	awk 'BEGIN { for (i = 0; i < 4000; i++) printf "x"; printf "\n" }' >"$D/long.txt"
	P="require('shell_managed.ide_perf')"
	t_eq "large file by size: heavy features off" "true|off|false" "$(nvrun "$P.bigfile_enable(); vim.notify = function() end; vim.cmd('edit $D/big.txt'); io.stdout:write(tostring(vim.b.shell_bigfile) .. '|' .. vim.bo.syntax .. '|' .. tostring(vim.bo.swapfile))")"
	t_eq "large file by line length" "true" "$(nvrun "$P.bigfile_enable(); vim.notify = function() end; vim.cmd('edit $D/long.txt'); io.stdout:write(tostring(vim.b.shell_bigfile))")"
	t_eq "a normal file is left alone" "nil" "$(nvrun "$P.bigfile_enable(); vim.cmd('edit $D/f1.txt'); io.stdout:write(tostring(vim.b.shell_bigfile))")"
	t_has "the user is told, and how to change the limit" "shell::nvim::ide::limits" "$(nvrun "$P.bigfile_enable(); local m = ''; vim.notify = function(x) m = m .. x end; vim.cmd('edit $D/big.txt'); io.stdout:write(m)")"
	t_has "navigation refuses a large file with a reason" "large file" "$(nvrun "$P.bigfile_enable(); local m = ''; vim.notify = function(x) m = m .. x end; vim.cmd('edit $D/big.txt'); require('shell_managed.ide_nav').definition(); io.stdout:write(m:lower())")"
	shell::nvim::ide::limits set perf.bigfile_mb 10 --profile work >/dev/null 2>&1
	t_eq "the size limit is configurable" "nil" "$(nvrun "$P.bigfile_enable(); vim.cmd('edit $D/big.txt'); io.stdout:write(tostring(vim.b.shell_bigfile))")"
	shell::nvim::ide::limits reset perf.bigfile_mb --profile work >/dev/null 2>&1
	shell::nvim::ide::limits set perf.max_hidden_buffers 2 --profile work >/dev/null 2>&1
	t_eq "hidden buffers beyond the cap are closed, oldest first" "3|2" "$(nvrun "vim.o.hidden = true; for i = 1, 5 do vim.cmd('edit $D/f' .. i .. '.txt'); vim.b.shell_last_used = os.time() + i end; local n = $P.trim_buffers(false); local left = 0; for _, b in ipairs(vim.api.nvim_list_bufs()) do if vim.api.nvim_buf_is_loaded(b) and vim.api.nvim_buf_get_name(b) ~= '' then left = left + 1 end end; io.stdout:write(left .. '|' .. n)")"
	t_eq "a modified buffer is never closed" "yes" "$(nvrun "vim.o.hidden = true; vim.cmd('edit $D/f1.txt'); vim.api.nvim_buf_set_lines(0, 0, -1, false, {'changed'}); local keep = vim.api.nvim_get_current_buf(); for i = 2, 6 do vim.cmd('edit $D/f' .. i .. '.txt') end; vim.notify = function() end; $P.clean(); io.stdout:write(vim.api.nvim_buf_is_loaded(keep) and 'yes' or 'no')")"
	t_eq "clean releases every hidden unmodified buffer" "1" "$(nvrun "vim.o.hidden = true; for i = 1, 5 do vim.cmd('edit $D/f' .. i .. '.txt') end; vim.notify = function() end; $P.clean(); local n = 0; for _, b in ipairs(vim.api.nvim_list_bufs()) do if vim.api.nvim_buf_is_loaded(b) and vim.api.nvim_buf_get_name(b) ~= '' then n = n + 1 end end; io.stdout:write(n)")"
	t_eq "status counts buffers, servers and terminals" "ok" "$(nvrun "vim.cmd('edit $D/f1.txt'); local s = $P.status(); io.stdout:write((s.buffers >= 1 and s.lsp_clients == 0 and s.terminals == 0) and 'ok' or vim.inspect(s))")"
	t_has "status line for the shell" "lsp_clients=0 terminals=0" "$(nvrun "io.stdout:write($P.status_line())")"
	t_eq "no language server: trimming has nothing to do" "0" "$(nvrun "io.stdout:write($P.trim_lsp(true))")"
	shell::nvim::ide::limits set perf.max_terminals 1 --profile work >/dev/null 2>&1
	t_eq "terminals beyond the cap: hidden ones are closed" "1" "$(nvrun "vim.o.hidden = true; vim.notify = function() end; $P.memory_enable(); vim.cmd('terminal'); vim.cmd('terminal'); vim.cmd('terminal'); vim.wait(400); local n = 0; for _, b in ipairs(vim.api.nvim_list_bufs()) do if vim.api.nvim_buf_is_loaded(b) and vim.bo[b].buftype == 'terminal' then n = n + 1 end end; io.stdout:write(n)")"
	shell::nvim::ide::limits reset perf.max_terminals --profile work >/dev/null 2>&1
	shell::nvim::ide::limits set perf.undo_levels 77 --profile work >/dev/null 2>&1
	t_eq "undo history is bounded" "77" "$(nvrun "vim.notify = function() end; $P.memory_enable(); io.stdout:write(vim.o.undolevels)")"
	shell::nvim::ide::limits reset perf.undo_levels --profile work >/dev/null 2>&1
	t_has "search and watchers leave node_modules out" "node_modules" "$(nvrun "vim.notify = function() end; $P.memory_enable(); io.stdout:write(vim.o.wildignore)")"
	SD="$SHELL_NVIM_IDE_SESSION_DIR/nvim-work"
	mkdir -p "$SD"
	i=1
	while [ "$i" -le 6 ]; do
		printf 'session %s\n' "$i" >"$SD/s$i.vim"
		touch -t "20260101000$i" "$SD/s$i.vim"
		i=$((i + 1))
	done
	head -c 700000 /dev/zero >"$SD/huge.vim"
	touch -t 202601020000 "$SD/huge.vim"
	shell::nvim::ide::limits set perf.session_max_files 3 --profile work >/dev/null 2>&1
	t_has "the session folder is bounded in the managed settings" "$SD" "$(cat "$RT/ide.lua")"
	t_eq "oversized and surplus sessions are removed, the newest kept" "s4.vim s5.vim s6.vim" "$(
		nvrun "$P.prune_sessions()" >/dev/null
		find "$SD" -type f -name '*.vim' | sed 's#.*/##' | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//'
	)"
fi

t_done
