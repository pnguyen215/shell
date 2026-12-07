#!/usr/bin/env bash
# @file nvim/doctor.sh
# @brief Read-only diagnostics for Neovim IDE mode: one copy-pasteable report, a start with features switched off, and a list of the terminal keys.
# @description
#   Three small helpers for finding out why something misbehaves on one machine, especially on macOS where terminals, shells and
#   the PATH differ from Linux. None of them changes a saved flag, a profile or a config file, and none prints a secret: the report
#   shows only an allow-list of environment variables (TERM, TERM_PROGRAM, SHELL, LANG, PATH), never the whole environment.
#   - `shell::nvim::ide::doctor`: system, shell, terminal, Neovim, profile, keymap profile, features, PATH, tools, startup messages, health.
#   - `shell::nvim::ide::bisect`: start Neovim with chosen features off (or every IDE feature off with `--safe`) from a throw-away copy
#     of the profile's config, so the saved flags and the real config stay as they are.
#   - `shell::nvim::ide::termkeys`: the keymaps active in Terminal mode and the autocmds on terminal events, with the keys a shell needs flagged.

# @internal
# @description Print one section title of the report.
# @arg $1 string Title.
# @stdout The title line.
# @exitcode 0 Always.
# @example
#   _shell::nvim::doctor_title "System"
#
_shell::nvim::doctor_title() {
	printf '\n== %s ==\n' "$1"
}

# @internal
# @description Print `name: value` for the report.
# @arg $1 string Name.
# @arg $2 string Value.
# @stdout One line.
# @exitcode 0 Always.
# @example
#   _shell::nvim::doctor_kv "shell" "$SHELL"
#
_shell::nvim::doctor_kv() {
	printf '%-18s %s\n' "$1:" "$2"
}

# @internal
# @description Describe the operating system on one line: macOS version, Linux distribution, or WSL.
# @stdout The description.
# @exitcode 0 Always.
# @example
#   _shell::nvim::doctor_os
#
_shell::nvim::doctor_os() {
	local name ver
	case "$(uname -s 2>/dev/null)" in
	Darwin)
		ver="$(sw_vers -productVersion 2>/dev/null)"
		printf 'macOS %s (Darwin %s)\n' "${ver:-unknown}" "$(uname -r)"
		;;
	Linux)
		name="$(sed -n 's/^PRETTY_NAME="\{0,1\}\([^"]*\)"\{0,1\}$/\1/p' /etc/os-release 2>/dev/null | sed -n '1p')"
		if grep -qi microsoft /proc/version 2>/dev/null; then
			printf '%s (WSL, kernel %s)\n' "${name:-Linux}" "$(uname -r)"
		else
			printf '%s (kernel %s)\n' "${name:-Linux}" "$(uname -r)"
		fi
		;;
	*) uname -sr ;;
	esac
}

# @internal
# @description Print the first line of `<shell> --version` for a shell found on PATH, or `-`.
# @arg $1 string Shell program name.
# @stdout The version line.
# @exitcode 0 Always.
# @example
#   _shell::nvim::doctor_shell_version zsh
#
_shell::nvim::doctor_shell_version() {
	command -v "$1" >/dev/null 2>&1 || {
		printf -- '-\n'
		return 0
	}
	"$1" --version 2>/dev/null | sed -n '1p'
}

# @internal
# @description Print the Neovim keymaps and autocmds of Terminal mode as Lua source, to be run in a headless Neovim.
# @stdout The Lua code.
# @exitcode 0 Always.
# @example
#   _shell::nvim::termkeys_lua
#
_shell::nvim::termkeys_lua() {
	cat <<'LUA'
local out = {}
local function add(s) out[#out + 1] = s end
vim.wait(400)
local shell_keys = {
  ["<Esc>"] = "vi-mode and readline", ["<C-C>"] = "interrupt", ["<C-D>"] = "end of input", ["<C-R>"] = "history search",
  ["<C-L>"] = "clear screen", ["<C-Z>"] = "suspend", ["<C-A>"] = "line start", ["<C-E>"] = "line end", ["<C-W>"] = "delete word",
  ["<C-U>"] = "delete line", ["<C-K>"] = "kill to end", ["<Tab>"] = "completion", ["<Up>"] = "history", ["<Down>"] = "history",
  ["<Left>"] = "cursor", ["<Right>"] = "cursor", ["<C-B>"] = "cursor back", ["<C-F>"] = "cursor forward", ["<C-P>"] = "history",
  ["<C-N>"] = "history", ["<C-H>"] = "backspace", ["<C-J>"] = "enter", ["<C-M>"] = "enter",
}
local function line(m, where)
  local what = m.desc or (m.callback and "<lua function>") or m.rhs or ""
  local flag = shell_keys[m.lhs:gsub("^<c%-", "<C-"):gsub("^<(.)>", "<%1>") ] or shell_keys[m.lhs]
  add(("  %-16s %-8s %s%s"):format(m.lhs, where, what, flag and ("   [!] the shell uses this key: " .. flag) or ""))
end
add("Keymaps in Terminal mode (global):")
local g = vim.api.nvim_get_keymap("t")
table.sort(g, function(a, b) return a.lhs < b.lhs end)
for _, m in ipairs(g) do line(m, "global") end
if #g == 0 then add("  (none)") end
vim.cmd("silent! terminal")
local buf = vim.api.nvim_get_current_buf()
add("Keymaps in Terminal mode (buffer-local, in a fresh :terminal):")
local b = vim.api.nvim_buf_get_keymap(buf, "t")
table.sort(b, function(a, c) return a.lhs < c.lhs end)
for _, m in ipairs(b) do line(m, "buffer") end
if #b == 0 then add("  (none)") end
add("Autocmds on terminal events:")
local n = 0
for _, ev in ipairs({ "TermOpen", "TermEnter", "TermLeave", "TermClose", "TermRequest", "TermResponse" }) do
  for _, a in ipairs(vim.api.nvim_get_autocmds({ event = ev })) do
    n = n + 1
    add(("  %-11s group=%-22s pattern=%-6s %s"):format(ev, a.group_name or "-", a.pattern or "*", a.desc or (a.callback and "<lua function>") or a.command or ""))
  end
end
if n == 0 then add("  (none)") end
local job = vim.b[buf].terminal_job_id
if job then vim.fn.jobstop(job) end
io.stdout:write(table.concat(out, "\n") .. "\n")
LUA
}

# @description Print the keymaps that are active in Terminal mode (global, and those a fresh terminal buffer gets) and the autocmds on
#   terminal events, so a key that the shell needs and a feature has taken is visible. Keys a shell uses (Esc, Ctrl+C, Ctrl+D, Ctrl+R,
#   Ctrl+L, Ctrl+Z, readline keys, Tab, arrows) are marked `[!]` when something maps them. Read-only: it starts the profile in a
#   headless Neovim, opens one terminal, prints and quits.
# @option -h | --help Show help and return.
# @option --profile Profile (default: the active one).
# @option -n | --dry-run Print the command and run nothing.
# @stdout The lists.
# @exitcode 0 Printed.
# @exitcode 1 Neovim produced nothing.
# @exitcode 2 Invalid option.
# @exitcode 3 nvim or the profile is missing.
# @example
#   shell::nvim::ide::termkeys --profile work
#
shell::nvim::ide::termkeys() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "List the keymaps active in Terminal mode and the autocmds on terminal events"
		shell::logger::usage "shell::nvim::ide::termkeys [--profile P] [-n]"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "-n, --dry-run" "Print the command and run nothing"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::note "Keys a shell needs (Esc, Ctrl+C/D/R/L/Z, readline keys, Tab, arrows) are marked [!] when something maps them. Way back to Normal mode: <C-\\><C-n>, or <Esc><Esc>."
		shell::logger::example "shell::nvim::ide::termkeys"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" lua out rc
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile)
			[ "$#" -ge 2 ] || {
				shell::logger::error "--profile needs a value"
				return "$RETURN_INVALID"
			}
			profile="$2"
			shift
			;;
		*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		esac
		shift
	done
	profile="$(_shell::nvim::resolve_profile "$profile")"
	_shell::nvim::appname "$profile" >/dev/null || return "$RETURN_INVALID"
	_shell::nvim::profile_exists "$profile" || {
		shell::logger::error "Profile '$profile' does not exist."
		return "$RETURN_NOT_FOUND"
	}
	lua="$(mktemp "$(shell::os::temp_dir)/shell-nvim-termkeys.XXXXXX")" || return "$RETURN_FAILURE"
	_shell::nvim::termkeys_lua >"$lua"
	if [ "$dry_run" = "true" ]; then
		_shell::nvim::headless "$profile" "+luafile $lua" +qa
		rm -f "$lua"
		return "$RETURN_SUCCESS"
	fi
	out="$(_shell::nvim::headless "$profile" "+luafile $lua" +qa 2>&1)"
	rc=$?
	rm -f "$lua"
	if [ "$rc" -eq 3 ] && ! _shell::nvim::bin >/dev/null 2>&1; then
		shell::logger::error "nvim was not found: install it with shell::nvim::install"
		return "$RETURN_NOT_FOUND"
	fi
	if [ -z "$out" ]; then
		shell::logger::error "Neovim printed nothing (exit $rc): does the profile start? Try: NVIM_APPNAME=$(_shell::nvim::appname "$profile") nvim"
		return "$RETURN_FAILURE"
	fi
	printf '%s\n' "$out" | tr -d '\r'
	return "$RETURN_SUCCESS"
}

# @description Print one copy-pasteable report about this machine and the profile: operating system and version, architecture, shell
#   and version, terminal and `$TERM`, Neovim version and path, the active profile and keymap profile, enabled and disabled features,
#   the PATH of this shell and the PATH Neovim sees, which tools exist, the messages of a headless startup, and a `:checkhealth`
#   summary. Read-only, and it never prints the environment: only an allow-list of variables, so no key or token can appear.
# @option -h | --help Show help and return.
# @option --profile Profile (default: the active one).
# @option --no-nvim Skip everything that starts Neovim (startup messages, PATH seen by Neovim, health).
# @option -n | --dry-run Print the commands that would run and run nothing.
# @stdout The report.
# @exitcode 0 Printed.
# @exitcode 2 Invalid option.
# @example
#   shell::nvim::ide::doctor
#   shell::nvim::ide::doctor --profile work > doctor.txt
#
shell::nvim::ide::doctor() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Print one report for bug reports: system, shell, terminal, Neovim, features, PATH, tools, startup, health"
		shell::logger::usage "shell::nvim::ide::doctor [--profile P] [--no-nvim] [-n]"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--no-nvim" "Do not start Neovim (skips startup messages, the PATH it sees and health)"
		shell::logger::option "-n, --dry-run" "Print the Neovim commands and run nothing"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::note "Read-only. Only an allow-list of environment variables is shown; no key or token is ever printed."
		shell::logger::example "shell::nvim::ide::doctor > doctor.txt"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" nonvim="false" bin ver app cfg tool keymap on off key st line msgs nvpath out lua dry
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile)
			[ "$#" -ge 2 ] || {
				shell::logger::error "--profile needs a value"
				return "$RETURN_INVALID"
			}
			profile="$2"
			shift
			;;
		--no-nvim) nonvim="true" ;;
		*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		esac
		shift
	done
	profile="$(_shell::nvim::resolve_profile "$profile")"
	app="$(_shell::nvim::appname "$profile")" || return "$RETURN_INVALID"
	cfg="$(_shell::nvim::profile_dir "$profile" config)"

	printf 'shell::nvim::ide::doctor report, %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
	_shell::nvim::doctor_title "System"
	_shell::nvim::doctor_kv "os" "$(_shell::nvim::doctor_os)"
	_shell::nvim::doctor_kv "architecture" "$(uname -m)"
	_shell::nvim::doctor_kv "locale" "${LC_ALL:-${LANG:-unset}}"

	_shell::nvim::doctor_title "Shell and terminal"
	_shell::nvim::doctor_kv "running shell" "${BASH_VERSION:+bash $BASH_VERSION}${ZSH_VERSION:+zsh $ZSH_VERSION}"
	_shell::nvim::doctor_kv "login shell" "${SHELL:-unset}"
	_shell::nvim::doctor_kv "bash on PATH" "$(command -v bash 2>/dev/null) ($(_shell::nvim::doctor_shell_version bash))"
	_shell::nvim::doctor_kv "zsh on PATH" "$(command -v zsh 2>/dev/null) ($(_shell::nvim::doctor_shell_version zsh))"
	_shell::nvim::doctor_kv "TERM" "${TERM:-unset}"
	_shell::nvim::doctor_kv "TERM_PROGRAM" "${TERM_PROGRAM:-unset}${TERM_PROGRAM_VERSION:+ $TERM_PROGRAM_VERSION}"
	_shell::nvim::doctor_kv "COLORTERM" "${COLORTERM:-unset}"
	_shell::nvim::doctor_kv "tmux / ssh" "${TMUX:+tmux }${SSH_CONNECTION:+ssh }$([ -n "${TMUX-}${SSH_CONNECTION-}" ] || printf no)"

	_shell::nvim::doctor_title "Neovim"
	if bin="$(_shell::nvim::bin 2>/dev/null)"; then
		ver="$("$bin" --version 2>/dev/null | sed -n '1p')"
		_shell::nvim::doctor_kv "path" "$bin"
		_shell::nvim::doctor_kv "version" "${ver:-unknown}"
	else
		_shell::nvim::doctor_kv "path" "not found (shell::nvim::install)"
	fi
	_shell::nvim::doctor_kv "profile" "$profile (NVIM_APPNAME=$app)"
	_shell::nvim::doctor_kv "config dir" "$cfg$([ -d "$cfg" ] || printf ' (missing)')"
	keymap="$(_shell::nvim::keymap_active "$profile" 2>/dev/null)"
	_shell::nvim::doctor_kv "keymap profile" "${keymap:-default}"

	_shell::nvim::doctor_title "Features"
	on=""
	off=""
	while IFS= read -r line; do
		key="${line%%=*}"
		st="${line#*=}"
		if [ "$st" = "on" ]; then on="$on $key"; else off="$off $key"; fi
	done <<EOF
$(shell::nvim::feature::status --profile "$profile" --format keys 2>/dev/null)
EOF
	_shell::nvim::doctor_kv "enabled" "${on:- none}"
	_shell::nvim::doctor_kv "disabled" "${off:- none}"
	_shell::nvim::doctor_kv "this run only" "${SHELL_NVIM_FLAGS_OFF:+off: $SHELL_NVIM_FLAGS_OFF}${SHELL_NVIM_FLAGS_OFF:-none}"

	_shell::nvim::doctor_title "PATH"
	_shell::nvim::doctor_kv "this shell" "$PATH"
	if [ "$nonvim" = "true" ] || [ -z "${bin-}" ]; then
		_shell::nvim::doctor_kv "seen by Neovim" "(skipped)"
	elif [ "$dry_run" = "true" ]; then
		_shell::nvim::doctor_kv "seen by Neovim" "[dry-run] nvim --headless -c 'lua io.write(vim.env.PATH)' -c qa"
	else
		nvpath="$(NVIM_APPNAME="$app" _shell::nvim::with_timeout 30 "$bin" --headless -u NONE -i NONE -c 'lua io.write(vim.env.PATH or "")' -c qa </dev/null 2>/dev/null | tr -d '\r')"
		_shell::nvim::doctor_kv "seen by Neovim" "${nvpath:-unknown}"
		[ "$nvpath" = "$PATH" ] || _shell::nvim::doctor_kv "note" "differs from this shell: a Neovim started from the Dock, Spotlight or a GUI app gets a shorter PATH"
	fi

	_shell::nvim::doctor_title "Tools"
	for tool in git curl tar fzf rg fd node python3 make cc timeout gtimeout pbcopy xclip wl-copy; do
		if command -v "$tool" >/dev/null 2>&1; then
			_shell::nvim::doctor_kv "$tool" "$(command -v "$tool")"
		else
			_shell::nvim::doctor_kv "$tool" "missing"
		fi
	done

	_shell::nvim::doctor_title "Startup messages (headless)"
	if [ "$nonvim" = "true" ] || [ -z "${bin-}" ]; then
		printf '(skipped)\n'
	elif [ "$dry_run" = "true" ]; then
		printf '[dry-run] NVIM_APPNAME=%s nvim --headless -c "lua vim.wait(500)" -c "messages" -c qa\n' "$app"
	else
		lua='+lua vim.wait(800); io.stdout:write(vim.api.nvim_exec2("messages", { output = true }).output .. "\n")'
		msgs="$(_shell::nvim::headless "$profile" "$lua" +qa 2>&1 | tr -d '\r' | sed '/^$/d' | head -40)"
		if [ -n "$msgs" ]; then printf '%s\n' "$msgs"; else printf 'no messages: the profile starts cleanly\n'; fi
	fi

	_shell::nvim::doctor_title "Health"
	if [ "$nonvim" = "true" ] || [ -z "${bin-}" ]; then
		printf '(skipped)\n'
	else
		dry=""
		[ "$dry_run" != "true" ] || dry="-n"
		out="$(shell::nvim::health::check --profile "$profile" $dry 2>&1 | head -40)"
		printf '%s\n' "$out"
	fi
	printf '\n(end of report)\n'
	return "$RETURN_SUCCESS"
}

# @internal
# @description Tell whether a name is a feature key or a feature group of the registry.
# @arg $1 string Name.
# @exitcode 0 It is one.
# @exitcode 1 It is not.
# @example
#   _shell::nvim::feature_or_group ide.terminal
#
_shell::nvim::feature_or_group() {
	_shell::nvim::registry feature | awk -F'\t' -v k="${1-}" '$2 == k || $3 == k { f = 1 } END { exit f ? 0 : 1 }'
}

# @description Start Neovim with some features switched off, to find which one breaks something. The saved flags and the real config are
#   not touched: the profile's config is copied to a throw-away folder, the managed files are regenerated there with the features off, and
#   Neovim runs from that copy (same data directory, so installed plugins are found). Features can be named by key or by group
#   (ide, nav, keymap, gitview, perf, search, ai ...); `--safe` switches off every IDE feature. A feature that requires an
#   off feature goes off with it. Everything after `--` goes to Neovim.
# @option -h | --help Show help and return.
# @option --off Comma separated feature keys or groups to switch off for this run.
# @option --safe Switch off every IDE feature (ide, nav, keymap, gitview, perf).
# @option --profile Profile (default: the active one).
# @option -n | --dry-run Print what would be switched off and the command, and start nothing.
# @arg $@ string Arguments for Neovim, after `--`.
# @exitcode 0 Neovim exited 0 (or dry-run).
# @exitcode 2 Invalid option, or an unknown feature or group.
# @exitcode 3 nvim or the profile is missing.
# @exitcode N Exit status of Neovim.
# @example
#   shell::nvim::ide::bisect --safe
#   shell::nvim::ide::bisect --off ide.terminal,perf
#
shell::nvim::ide::bisect() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Start Neovim with chosen features off, without changing the saved flags"
		shell::logger::usage "shell::nvim::ide::bisect [--off key,group,...] [--safe] [--profile P] [-n] [-- nvim args]"
		shell::logger::option "--off" "Feature keys or groups to switch off for this run (ide.terminal,perf,...)"
		shell::logger::option "--safe" "Switch off every IDE feature (ide, nav, keymap, gitview, perf)"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "-n, --dry-run" "Print what would be switched off and start nothing"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::note "Runs from a throw-away copy of the config: the saved flags (feature::status) and your files stay as they are."
		shell::logger::example "shell::nvim::ide::bisect --safe"
		shell::logger::example "shell::nvim::ide::bisect --off ide.terminal"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" off="" safe="false" t app cfg bin tmp rc
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile | --off)
			[ "$#" -ge 2 ] || {
				shell::logger::error "$1 needs a value"
				return "$RETURN_INVALID"
			}
			case "$1" in
			--profile) profile="$2" ;;
			--off) off="$off${off:+,}$2" ;;
			esac
			shift
			;;
		--safe) safe="true" ;;
		--)
			shift
			break
			;;
		*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		esac
		shift
	done
	[ "$safe" != "true" ] || off="$off${off:+,}ide,nav,keymap,gitview,perf"
	if [ -z "$off" ]; then
		shell::logger::error "Nothing to switch off: give --off key,group or --safe."
		return "$RETURN_INVALID"
	fi
	for t in $(printf '%s' "$off" | tr ',' ' '); do
		_shell::nvim::feature_or_group "$t" || {
			shell::logger::error "'$t' is neither a feature key nor a group (shell::nvim::feature::status lists them)."
			return "$RETURN_INVALID"
		}
	done
	profile="$(_shell::nvim::resolve_profile "$profile")"
	app="$(_shell::nvim::appname "$profile")" || return "$RETURN_INVALID"
	_shell::nvim::profile_exists "$profile" || {
		shell::logger::error "Profile '$profile' does not exist."
		return "$RETURN_NOT_FOUND"
	}
	cfg="$(_shell::nvim::profile_dir "$profile" config)"
	bin="$(_shell::nvim::bin)" || {
		if [ "$dry_run" = "true" ]; then
			bin="nvim"
		else
			shell::logger::error "nvim was not found: install it with shell::nvim::install"
			return "$RETURN_NOT_FOUND"
		fi
	}
	_shell::nvim::info "Off for this run only: $off (saved flags unchanged)"
	if [ "$dry_run" = "true" ]; then
		_shell::nvim::info "[dry-run] would copy $cfg to a temporary folder, regenerate the managed files there with these off, and run: XDG_CONFIG_HOME=<temp> NVIM_APPNAME=$app $bin $*"
		return "$RETURN_SUCCESS"
	fi
	tmp="$(mktemp -d "$(shell::os::temp_dir)/shell-nvim-bisect.XXXXXX")" || return "$RETURN_FAILURE"
	cp -R "$cfg" "$tmp/$app" || {
		rm -rf "$tmp"
		shell::logger::error "Could not copy $cfg."
		return "$RETURN_FAILURE"
	}
	(
		XDG_DATA_HOME="$(_shell::nvim::xdg data)"
		XDG_STATE_HOME="$(_shell::nvim::xdg state)"
		XDG_CACHE_HOME="$(_shell::nvim::xdg cache)"
		XDG_CONFIG_HOME="$tmp"
		SHELL_NVIM_FLAGS_OFF="$off"
		export XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME XDG_CONFIG_HOME SHELL_NVIM_FLAGS_OFF
		_shell::nvim::managed_write "$profile" >/dev/null
	) || {
		rm -rf "$tmp"
		shell::logger::error "Could not regenerate the managed files for this run."
		return "$RETURN_FAILURE"
	}
	(
		XDG_DATA_HOME="$(_shell::nvim::xdg data)"
		XDG_STATE_HOME="$(_shell::nvim::xdg state)"
		XDG_CACHE_HOME="$(_shell::nvim::xdg cache)"
		XDG_CONFIG_HOME="$tmp"
		export XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME XDG_CONFIG_HOME
		NVIM_APPNAME="$app" "$bin" "$@"
	)
	rc=$?
	rm -rf "$tmp"
	return "$rc"
}
