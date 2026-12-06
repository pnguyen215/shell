#!/usr/bin/env bash
# Git history views from Neovim (gitview.* features, the Lua wrappers around the shell library's git functions) and the IDE
# limits (shell::nvim::ide::limits): registry, toggles, generated settings, context passed to the library (file, line range,
# repository root), the cap on loaded commits, and graceful messages outside a repository. A real headless Neovim runs the
# Lua with a captured terminal; no terminal, network or package manager is used.
. "${SHELL_TEST_ROOT:?run tests through test/run_tests.sh (make test), never directly}/test/lib.sh"
t_setup
. "$SHELL_TEST_ROOT/test/support/nvim_toolkit.sh"
unset NVIM_APPNAME XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME SHELL_NVIM_LIMIT_GIT_MAX_COMMITS
REAL_NVIM="$(command -v nvim 2>/dev/null || true)"
nv_fake_fzf
nv_fake_nvim

shell::nvim::plugin::sync() { return 0; }
C="$HOME/.config/nvim-work"
M="$C/lua/plugins/zz_managed.lua"
RT="$C/lua/shell_managed"
LF="$SHELL_NVIM_IDE_LIMITS_FILE"
state() { shell::nvim::feature::status --profile work --format keys | sed -n "s/^$1=//p"; }
shell::nvim::profile::create work --preset standard >/dev/null 2>&1
REG="$SHELL_NVIM_REGISTRY_DIR"

# --- registry and toggles ------------------------------------------------------------------------------------------------------
for k in gitview.history gitview.blame gitview.graph gitview.diff; do
	rec="$(_shell::nvim::feature_record "$k")"
	t_eq "$k: group gitview" "gitview" "$(_shell::nvim::rec_field "$rec" 3)"
	t_eq "$k: default off" "off" "$(_shell::nvim::rec_field "$rec" 5)"
	t_has "$k: plain-language description" " " "$(_shell::nvim::rec_field "$rec" 4)"
	t_eq "$k: spec exists" "yes" "$([ -f "$REG/$(_shell::nvim::rec_field "$rec" 9)" ] && echo yes || echo no)"
	t_eq "$k: needs git" "git" "$(_shell::nvim::rec_field "$rec" 14)"
done
t_has "diff uses a maintained plugin" "sindrets/diffview.nvim" "$(_shell::nvim::rec_field "$(_shell::nvim::feature_record gitview.diff)" 8)"
t_has "blame uses gitsigns" "lewis6991/gitsigns.nvim" "$(_shell::nvim::rec_field "$(_shell::nvim::feature_record gitview.blame)" 8)"
shell::nvim::feature::sync --profile work >/dev/null 2>&1
t_has "the plugin is off while the feature is off" "sindrets/diffview.nvim\", enabled = false" "$(cat "$M")"
t_rc "enable all four" 0 shell::nvim::feature::enable --profile work -y gitview.history gitview.blame gitview.graph gitview.diff
t_has "diffview spec injected" "sindrets/diffview.nvim" "$(grep -v enabled "$M")"
t_has "history spec injected" "shell-gitview-history" "$(cat "$M")"
t_eq "runtime git module written" "yes" "$([ -f "$RT/ide_git.lua" ] && echo yes || echo no)"
t_has "settings carry the library path" "lib = \"$SHELL_SRC_DIR/shell.sh\"" "$(cat "$RT/ide.lua")"
t_has "settings carry the commit cap" "max_commits = 300" "$(cat "$RT/ide.lua")"
t_has "settings carry the excludes as a Lua list" 'excludes = { "node_modules"' "$(cat "$RT/ide.lua")"
for prof in default vscode intellij; do
	shell::nvim::feature::enable --profile work -y nav.goto nav.calls nav.hover ide.tree ide.terminal ide.buffers >/dev/null 2>&1
	t_rc "conflicts: $prof with every new feature on" 0 shell::nvim::ide::keymap conflicts "$prof" -q --profile work
done

# --- limits ------------------------------------------------------------------------------------------------------------------------
t_rc "limits list" 0 shell::nvim::ide::limits list
t_has "list: a limit with its default" "git.max_commits" "$T_OUT"
t_has "list: the memory limits" "perf.max_terminals" "$T_OUT"
t_eq "get: the default" "300" "$(shell::nvim::ide::limits get git.max_commits)"
t_rc "get: unknown limit" 3 shell::nvim::ide::limits get git.nothing
t_rc "set: unknown limit" 3 shell::nvim::ide::limits set git.nothing 5
t_rc "set: not a number" 2 shell::nvim::ide::limits set git.max_commits many
t_rc "set: negative" 2 shell::nvim::ide::limits set git.max_commits -5
t_rc "set: too large" 2 shell::nvim::ide::limits set git.max_commits 12345678901
t_rc "set: empty list" 2 shell::nvim::ide::limits set perf.excludes ""
t_rc "set: list with a bad name" 2 shell::nvim::ide::limits set perf.excludes 'a b,c;d'
t_rc "set: missing value" 2 shell::nvim::ide::limits set git.max_commits
t_rc "set -n writes nothing" 0 shell::nvim::ide::limits set -n git.max_commits 50 --profile work
t_eq "dry-run: no file" "no" "$([ -e "$LF" ] && echo yes || echo no)"
t_rc "set" 0 shell::nvim::ide::limits set git.max_commits 50 --profile work
t_eq "get after set" "50" "$(shell::nvim::ide::limits get git.max_commits)"
t_has "the managed Lua follows" "max_commits = 50" "$(cat "$RT/ide.lua")"
t_has "the file is key=value" "git.max_commits=50" "$(cat "$LF")"
t_rc "set a list" 0 shell::nvim::ide::limits set perf.excludes node_modules,.git,target --profile work
t_has "list in Lua" 'excludes = { "node_modules", ".git", "target" }' "$(cat "$RT/ide.lua")"
printf '# my note\n' >>"$LF"
shell::nvim::ide::limits set perf.max_terminals 5 --profile work >/dev/null 2>&1
t_has "other lines are kept" "# my note" "$(cat "$LF")"
shell::nvim::ide::limits set git.max_commits 70 --profile work >/dev/null 2>&1
t_eq "a key is not duplicated" "1" "$(grep -c '^git.max_commits=' "$LF" | tr -d ' ')"
t_eq "an environment override wins for one run" "9" "$(SHELL_NVIM_LIMIT_GIT_MAX_COMMITS=9 shell::nvim::ide::limits get git.max_commits)"
printf 'git.max_commits=lots\n' >>"$LF"
t_eq "an invalid value in the file falls back to the default" "300" "$(shell::nvim::ide::limits get git.max_commits 2>/dev/null)"
t_has "and warns" "not valid" "$(shell::nvim::ide::limits get git.max_commits 2>&1)"
t_rc "reset one" 0 shell::nvim::ide::limits reset git.max_commits --profile work
t_eq "back to the default" "300" "$(shell::nvim::ide::limits get git.max_commits)"
t_has "the rest stays" "perf.max_terminals=5" "$(cat "$LF")"
t_rc "reset all needs confirmation without a terminal" 2 shell::nvim::ide::limits reset --profile work
t_rc "reset all" 0 shell::nvim::ide::limits reset -y --profile work
t_eq "no limit line left" "0" "$(grep -c '^[a-z]*\.[a-z_]*=' "$LF" | tr -d ' ')"
chmod a-w "$LF"
t_rc "read-only limits file" 1 shell::nvim::ide::limits set git.max_commits 5
t_has "names the file" "$LF" "$T_OUT"
chmod u+w "$LF"
t_rc "bad subcommand" 2 shell::nvim::ide::limits dance
t_rc "bad option" 2 shell::nvim::ide::limits --bogus

# --- the Lua wrappers under a real Neovim ------------------------------------------------------------------------------------------
if [ -n "$REAL_NVIM" ]; then
	REPO="$HOME/repo"
	mkdir -p "$REPO/src" "$HOME/plain"
	git -C "$REPO" init -q
	printf 'one\ntwo\nthree\nfour\nfive\n' >"$REPO/src/a.txt"
	git -C "$REPO" add . && git -C "$REPO" -c user.name=t -c user.email=t@t commit -q -m first
	printf 'x\n' >"$HOME/plain/b.txt"
	nvrun() { # lua code -> printed result. float_term is captured instead of opened.
		"$REAL_NVIM" --headless -u NONE -i NONE --cmd "set rtp^=$C" -c "lua local U = require('shell_managed.ide_util'); CAP = {}; U.float_term = function(cmd, o) CAP = { cmd = table.concat(cmd, ' '), cwd = o.cwd, keep = o.keep, title = o.title } end; $1" -c "qa!" 2>&1 | tr -d '\r'
	}
	G="require('shell_managed.ide_git')"
	out="$(nvrun "vim.cmd('edit $REPO/src/a.txt'); $G.history_file(); io.stdout:write(CAP.cmd .. '|' .. CAP.cwd)")"
	t_has "file history: the library function" "shell::git::history::fzf -m 300 src/a.txt" "$out"
	t_has "file history: the repository root as the working directory" "|$(cd "$REPO" && pwd -P)" "$out"
	t_has "repo history: capped" "shell::git::history::fzf -m 300" "$(nvrun "vim.cmd('edit $REPO/src/a.txt'); $G.history_repo(); io.stdout:write(CAP.cmd)")"
	t_has "line history: the line range" "-L 3,3 src/a.txt" "$(nvrun "vim.cmd('edit $REPO/src/a.txt'); vim.fn.cursor(3, 1); $G.history_lines(); io.stdout:write(CAP.cmd)")"
	t_has "selection history: the selected range" "-L 2,4 src/a.txt" "$(nvrun "vim.cmd('edit $REPO/src/a.txt'); vim.cmd('normal! 2GVjj'); $G.history_lines(); io.stdout:write(CAP.cmd)")"
	t_has "graph: all branches, capped, output kept" "shell::git::log::graph --all -m 300|true" "$(nvrun "vim.cmd('edit $REPO/src/a.txt'); $G.graph(); io.stdout:write(CAP.cmd .. '|' .. tostring(CAP.keep))")"
	t_has "commit details: the library diff browser" "shell::git::diff::fzf abc1234" "$(nvrun "vim.cmd('edit $REPO/src/a.txt'); $G.commit_detail('abc1234'); io.stdout:write(CAP.cmd)")"
	t_has "commit details: an unsafe name is refused" "not a commit name" "$(nvrun "local m; vim.notify = function(x) m = x end; vim.cmd('edit $REPO/src/a.txt'); $G.commit_detail('a;rm -rf'); io.stdout:write(m or 'none')")"
	hash="$(git -C "$REPO" rev-parse HEAD)"
	t_has "blame browse: the commit of the line" "shell::git::diff::fzf $hash" "$(nvrun "vim.cmd('edit $REPO/src/a.txt'); vim.fn.cursor(2, 1); $G.blame_browse(); io.stdout:write(CAP.cmd)")"
	t_has "blame line without gitsigns: the library blames that line" "shell::git::log::blame src/a.txt -L 2,2" "$(nvrun "vim.cmd('edit $REPO/src/a.txt'); vim.fn.cursor(2, 1); $G.blame_line(); io.stdout:write(CAP.cmd)")"
	t_has "full-file blame without gitsigns" "shell::git::log::blame src/a.txt|" "$(nvrun "vim.cmd('edit $REPO/src/a.txt'); $G.blame_toggle(); io.stdout:write(CAP.cmd .. '|')")"
	t_has "diff without diffview or gitsigns falls back to the library" "shell::git::diff::fzf HEAD" "$(nvrun "vim.cmd('edit $REPO/src/a.txt'); $G.diff_head(); io.stdout:write(CAP.cmd)")"
	t_has "outside a repository: a clear message" "Not inside a git repository" "$(nvrun "local m; vim.notify = function(x) m = x end; vim.cmd('edit $HOME/plain/b.txt'); $G.history_file(); io.stdout:write(m or 'none')")"
	t_has "a buffer without a file: says so" "not a file on disk" "$(nvrun "local m; vim.notify = function(x) m = x end; $G.history_file(); io.stdout:write(m or 'none')")"
	t_has "an uncommitted line is explained" "not committed yet" "$(
		printf 'six\n' >>"$REPO/src/a.txt"
		nvrun "local m; vim.notify = function(x) m = x end; vim.cmd('edit $REPO/src/a.txt'); vim.fn.cursor(6, 1); $G.blame_browse(); io.stdout:write(m or 'none')"
	)"
	t_has "a file whose name has a space" "history::fzf -m 300 sp ace.txt" "$(
		printf 'q\n' >"$REPO/sp ace.txt"
		git -C "$REPO" add . && git -C "$REPO" -c user.name=t -c user.email=t@t commit -q -m two
		nvrun "vim.cmd('edit ' .. vim.fn.fnameescape('$REPO/sp ace.txt')); $G.history_file(); io.stdout:write(CAP.cmd)"
	)"
	shell::nvim::ide::limits set git.max_commits 25 --profile work >/dev/null 2>&1
	t_has "the cap follows the limits file" "history::fzf -m 25" "$(nvrun "vim.cmd('edit $REPO/src/a.txt'); $G.history_repo(); io.stdout:write(CAP.cmd)")"
	t_has "the keymap actions reach the git module" "ok" "$(nvrun "local K = require('shell_managed.ide_keymaps'); K.use('default'); vim.cmd('edit $REPO/src/a.txt'); K.actions.git_graph(); io.stdout:write(CAP.cmd and 'ok' or 'none')")"
fi

t_done
