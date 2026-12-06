#!/usr/bin/env bash
# @file nvim/perf.sh
# @brief Startup time against a budget, and the memory status and cleanup of a running Neovim, for IDE mode.
# @description
#   `shell::nvim::ide::perf` runs `nvim --startuptime` several times and reports the median total startup, the time to the
#   first usable editor (the VimEnter step; lazy plugins load after it), and the slowest plugins by self time, against the
#   budgets `perf.startup_budget_ms`, `perf.first_editor_budget_ms` and `perf.plugin_budget_ms` (shell::nvim::ide::limits).
#   `shell::nvim::ide::status` and `shell::nvim::ide::clean` talk to a running Neovim (`--server`, the `$NVIM` of a
#   terminal inside Neovim, or a socket found on this machine) and use the `perf.memory` runtime: counts of buffers,
#   language servers and terminals, and the release of what is idle.

# @internal
# @description Print a run's numbers from a `--startuptime` log: `total<TAB>first_editor` in milliseconds.
# @arg $1 string Log file.
# @stdout One line.
# @exitcode 0 Printed.
# @exitcode 1 The log has no usable line.
# @example
#   _shell::nvim::perf_times "$log"
#
_shell::nvim::perf_times() {
	awk '
		/NVIM STARTED|VIM STARTED/ { total = $1 + 0 }
		/VimEnter autocommands/ && first == "" { first = $1 + 0 }
		END { if (total == "") exit 1; if (first == "") first = total; printf "%.1f\t%.1f\n", total, first }' "$1"
}

# @internal
# @description Print the plugins of a `--startuptime` log by self time: `ms<TAB>plugin`, slowest first.
# @arg $1 string Log file.
# @arg $2 string How many to print.
# @stdout Lines.
# @exitcode 0 Always.
# @example
#   _shell::nvim::perf_plugins "$log" 5
#
_shell::nvim::perf_plugins() {
	awk '
		/: sourcing / {
			self = $3 + 0
			if (match($0, /\/(lazy|start|opt)\/[^\/]+\//)) {
				name = substr($0, RSTART, RLENGTH)
				sub(/^\/(lazy|start|opt)\//, "", name)
				sub(/\/$/, "", name)
				ms[name] += self
			}
		}
		END { for (n in ms) printf "%.1f\t%s\n", ms[n], n }' "$1" | LC_ALL=C sort -t "$(printf '\t')" -k1,1nr | head -n "$2"
}

# @internal
# @description Median of the numbers on stdin (one per line).
# @stdout The median.
# @exitcode 0 Always.
# @example
#   printf '%s\n' 10 30 20 | _shell::nvim::perf_median
#
_shell::nvim::perf_median() {
	sort -n | awk '{ v[NR] = $1 } END { if (NR) printf "%.1f\n", (NR % 2) ? v[(NR + 1) / 2] : (v[NR / 2] + v[NR / 2 + 1]) / 2 }'
}

# @description Measure the startup of IDE mode against a configurable budget: the median total over several runs, the time to
#   the first usable editor, and the slowest plugins. Exit 1 when a budget is exceeded.
# @option -h | --help Show help and return.
# @option --profile Profile (default: the active one).
# @option --runs Number of runs (default 5, at most 50).
# @option --top Number of slow plugins to list (default 5).
# @option --budget Startup budget in milliseconds (default: perf.startup_budget_ms).
# @option -n | --dry-run Print the Neovim command and run nothing.
# @option -q | --quiet Print only the result line.
# @stdout The measurements.
# @exitcode 0 Within the budgets.
# @exitcode 1 A budget is exceeded, or Neovim failed to start.
# @exitcode 2 Invalid option or number.
# @exitcode 3 nvim or the profile is missing.
# @example
#   shell::nvim::ide::perf
#   shell::nvim::ide::perf --runs 10 --budget 120
#
shell::nvim::ide::perf() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Measure IDE startup against the budget"
		shell::logger::usage "shell::nvim::ide::perf [--profile P] [--runs N] [--top N] [--budget MS] [-n] [-q]"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--runs" "Number of runs (default 5)"
		shell::logger::option "--top" "Slow plugins to list (default 5)"
		shell::logger::option "--budget" "Startup budget in ms (default: perf.startup_budget_ms)"
		shell::logger::option "-n, --dry-run" "Print the command and run nothing"
		shell::logger::option "-q, --quiet" "Print only the result line"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::note "Budgets: perf.startup_budget_ms, perf.first_editor_budget_ms, perf.plugin_budget_ms (shell::nvim::ide::limits)."
		shell::logger::example "shell::nvim::ide::perf --runs 10"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" runs=5 top=5 budget="" fbudget pbudget
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--profile | --runs | --top | --budget)
			[ "$#" -ge 2 ] || {
				shell::logger::error "$1 needs a value"
				return "$RETURN_INVALID"
			}
			case "$1" in
			--profile) profile="$2" ;;
			--runs) runs="$2" ;;
			--top) top="$2" ;;
			--budget) budget="$2" ;;
			esac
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
	local v
	for v in "$runs" "$top" "$budget"; do
		case "$v" in *[!0-9]*)
			shell::logger::error "--runs, --top and --budget must be whole numbers"
			return "$RETURN_INVALID"
			;;
		esac
	done
	{ [ "$runs" -ge 1 ] && [ "$runs" -le 50 ]; } || {
		shell::logger::error "--runs must be between 1 and 50"
		return "$RETURN_INVALID"
	}
	[ -n "$budget" ] || budget="$(_shell::nvim::limit_value perf.startup_budget_ms)"
	fbudget="$(_shell::nvim::limit_value perf.first_editor_budget_ms)"
	pbudget="$(_shell::nvim::limit_value perf.plugin_budget_ms)"
	profile="$(_shell::nvim::resolve_profile "$profile")"
	_shell::nvim::appname "$profile" >/dev/null || return "$RETURN_INVALID"
	profile="$(_shell::nvim::profile_name "$profile")"
	if [ "$dry_run" = "true" ]; then
		_shell::nvim::headless "$profile" --startuptime "<log>" +qa
		return "$RETURN_SUCCESS"
	fi
	_shell::nvim::profile_exists "$profile" || {
		shell::logger::error "Profile '$profile' does not exist: shell::nvim::profile::create $profile"
		return "$RETURN_NOT_FOUND"
	}
	local dir i log t totals="" firsts="" best="" best_total=0 line
	dir="$(mktemp -d "$(shell::os::temp_dir)/shell-nvim-perf.XXXXXX")" || return "$RETURN_FAILURE"
	i=1
	while [ "$i" -le "$runs" ]; do
		log="$dir/run.$i"
		_shell::nvim::headless "$profile" --startuptime "$log" +qa >/dev/null 2>&1
		if [ "$?" -eq "$RETURN_NOT_FOUND" ]; then
			rm -rf "$dir"
			return "$RETURN_NOT_FOUND"
		fi
		line="$(_shell::nvim::perf_times "$log" 2>/dev/null)" || {
			shell::logger::error "Neovim did not write a startup log: is the profile's config valid? (shell::nvim::health::check)"
			rm -rf "$dir"
			return "$RETURN_FAILURE"
		}
		t="${line%%	*}"
		totals="$totals$t
"
		firsts="$firsts${line#*	}
"
		# keep the run closest to the median for the plugin list
		best="$best$t $log
"
		i=$((i + 1))
	done
	local med fmed
	med="$(printf '%s' "$totals" | _shell::nvim::perf_median)"
	fmed="$(printf '%s' "$firsts" | _shell::nvim::perf_median)"
	best="$(printf '%s' "$best" | awk -v m="$med" '{ d = $1 - m; if (d < 0) d = -d; if (b == "" || d < bd) { b = $2; bd = d } } END { print b }')"
	local over=0 state1="ok" state2="ok"
	awk -v a="$med" -v b="$budget" 'BEGIN { exit !(a > b) }' && {
		over=1
		state1="OVER"
	}
	awk -v a="$fmed" -v b="$fbudget" 'BEGIN { exit !(a > b) }' && {
		over=1
		state2="OVER"
	}
	printf 'IDE startup, profile %s, median of %s run(s)\n' "$profile" "$runs"
	printf '  %-22s %7s ms   budget %s ms   %s\n' "total startup" "$med" "$budget" "$state1"
	printf '  %-22s %7s ms   budget %s ms   %s\n' "first usable editor" "$fmed" "$fbudget" "$state2"
	if [ "$quiet" != "true" ] && [ "$top" -gt 0 ]; then
		printf 'Slowest plugins (self time, flagged above %s ms):\n' "$pbudget"
		_shell::nvim::perf_plugins "$best" "$top" | while IFS="$(printf '\t')" read -r ms name; do
			if awk -v a="$ms" -v b="$pbudget" 'BEGIN { exit !(a > b) }'; then
				printf '  %-28s %7s ms   SLOW\n' "$name" "$ms"
			else
				printf '  %-28s %7s ms\n' "$name" "$ms"
			fi
		done
	fi
	rm -rf "$dir"
	if [ "$over" -eq 1 ]; then
		shell::logger::warn "Over budget: lazy-load more (disable features you do not use with shell::nvim::feature::fzf), or raise the budget: shell::nvim::ide::limits set perf.startup_budget_ms <ms>."
		return "$RETURN_FAILURE"
	fi
	return "$RETURN_SUCCESS"
}

# @internal
# @description Print the addresses of running Neovim instances: `--server`, the `$NVIM` of a terminal inside Neovim, then the sockets found in
#   the temp folders and `$XDG_RUNTIME_DIR`.
# @arg $1 string Address given with --server (may be empty).
# @stdout Addresses, one per line.
# @exitcode 0 Always.
# @example
#   _shell::nvim::servers ""
#
_shell::nvim::servers() {
	{
		[ -z "${1-}" ] || printf '%s\n' "$1"
		[ -z "${NVIM-}" ] || printf '%s\n' "$NVIM"
		if [ -z "${1-}" ] && [ -z "${NVIM-}" ]; then
			find "${XDG_RUNTIME_DIR:-/nonexistent}" "${TMPDIR:-/tmp}" "/tmp" -maxdepth 3 -type s -name 'nvim.*' 2>/dev/null
		fi
	} | awk 'NF && !seen[$0]++'
}

# @internal
# @description Ask a running Neovim for a Lua expression of the perf runtime and print the answer.
# @arg $1 string Server address.
# @arg $2 string Lua call, for example `status_line()`.
# @stdout The answer.
# @exitcode 0 Answered.
# @exitcode 1 The instance did not answer or has no perf runtime.
# @example
#   _shell::nvim::remote_perf "$addr" "status_line()"
#
_shell::nvim::remote_perf() {
	local bin out
	bin="$(_shell::nvim::bin)" || {
		shell::logger::error "nvim was not found: install it with shell::nvim::install"
		return "$RETURN_NOT_FOUND"
	}
	out="$("$bin" --server "$1" --remote-expr "luaeval('require(\"shell_managed.ide_perf\").$2')" 2>&1 </dev/null)" || {
		shell::logger::warn "$1 did not answer (is it a Neovim with the IDE runtime? shell::nvim::feature::enable nav.goto perf.memory)."
		return "$RETURN_FAILURE"
	}
	printf '%s\n' "$out"
}

# @description Show how many buffers, language servers and terminals a running Neovim holds, next to the configured limits.
#   Finds the instance with `--server`, the `$NVIM` of a terminal inside Neovim, or a socket on this machine (start Neovim
#   with `--listen <address>` to be sure). Without a running Neovim it shows the limits only.
# @option -h | --help Show help and return.
# @option --server Address of the Neovim to ask.
# @option -n | --dry-run Print the command and run nothing.
# @stdout The counts and the limits.
# @exitcode 0 Shown.
# @exitcode 2 Invalid option.
# @example
#   shell::nvim::ide::status
#   shell::nvim::ide::status --server /tmp/nvim.sock
#
shell::nvim::ide::status() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Show the buffers, language servers and terminals of a running Neovim, and the limits"
		shell::logger::usage "shell::nvim::ide::status [--server ADDRESS] [-n]"
		shell::logger::option "--server" "Address of the running Neovim (default: \$NVIM, or a socket found here)"
		shell::logger::option "-n, --dry-run" "Print the command and run nothing"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::note "Inside Neovim: :ShellStatus. Needs perf.memory (or any nav feature) for the runtime."
		shell::logger::example "shell::nvim::ide::status"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" server="" addr found=0 key line
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--server)
			[ "$#" -ge 2 ] || {
				shell::logger::error "--server needs an address"
				return "$RETURN_INVALID"
			}
			server="$2"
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
	while IFS= read -r addr; do
		[ -n "$addr" ] || continue
		if [ "$dry_run" = "true" ]; then
			printf '[dry-run] nvim --server %s --remote-expr status_line()\n' "$addr"
			found=1
			continue
		fi
		if line="$(_shell::nvim::remote_perf "$addr" "status_line()" 2>/dev/null)"; then
			printf '%s: %s\n' "$addr" "$line"
			found=1
		fi
	done <<EOF
$(_shell::nvim::servers "$server")
EOF
	[ "$found" -eq 1 ] || shell::logger::info "No running Neovim answered (start one with: nvim --listen /tmp/nvim.sock, or pass --server)."
	printf 'Limits: '
	for key in perf.max_terminals perf.max_hidden_buffers perf.idle_buffer_minutes perf.lsp_idle_minutes perf.undo_levels; do
		printf '%s=%s ' "${key#perf.}" "$(_shell::nvim::limit_value "$key")"
	done
	printf '\n'
	return "$RETURN_SUCCESS"
}

# @description Release what a running Neovim does not need now: hidden unmodified buffers, language servers without a visible
#   buffer (they restart when you return to a buffer) and hidden terminals. Modified buffers are never closed.
# @option -h | --help Show help and return.
# @option --server Address of the Neovim to clean.
# @option -n | --dry-run Print the command and run nothing.
# @option -y | --yes Do not ask for confirmation.
# @exitcode 0 Done, or nothing running.
# @exitcode 2 Invalid option.
# @exitcode 9 Cancelled.
# @example
#   shell::nvim::ide::clean --yes
#
shell::nvim::ide::clean() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Release idle buffers, language servers and hidden terminals of a running Neovim"
		shell::logger::usage "shell::nvim::ide::clean [--server ADDRESS] [-n] [-y]"
		shell::logger::option "--server" "Address of the running Neovim (default: \$NVIM, or a socket found here)"
		shell::logger::option "-n, --dry-run" "Print the command and run nothing"
		shell::logger::option "-y, --yes" "Do not ask for confirmation"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::note "Modified buffers are never closed. Inside Neovim: :ShellClean."
		shell::logger::example "shell::nvim::ide::clean --yes"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" server="" addr found=0
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--server)
			[ "$#" -ge 2 ] || {
				shell::logger::error "--server needs an address"
				return "$RETURN_INVALID"
			}
			server="$2"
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
	_shell::nvim::confirm "Close hidden buffers, stop idle language servers and close hidden terminals in the running Neovim?" || return $?
	while IFS= read -r addr; do
		[ -n "$addr" ] || continue
		if [ "$dry_run" = "true" ]; then
			printf '[dry-run] nvim --server %s --remote-expr clean()\n' "$addr"
			found=1
			continue
		fi
		if _shell::nvim::remote_perf "$addr" "clean()" >/dev/null 2>&1; then
			_shell::nvim::ok "Released idle resources in $addr."
			found=1
		fi
	done <<EOF
$(_shell::nvim::servers "$server")
EOF
	[ "$found" -eq 1 ] || shell::logger::info "No running Neovim answered, nothing to clean."
	return "$RETURN_SUCCESS"
}
