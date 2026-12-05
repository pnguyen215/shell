#!/usr/bin/env bash
# @file nvim/limits.sh
# @brief The configurable limits of IDE mode (navigation caps, git history size, large-file and memory limits).
# @description
#   Every limit has a default and is read from `~/.shell-config/nvim/ide/limits.conf` (`key=value` lines; edit it by hand
#   or with `shell::nvim::ide::limits set`). The environment variable `SHELL_NVIM_LIMIT_<KEY>` (dots become underscores,
#   upper case) overrides the file for one run. A value that is not valid is ignored with a warning and the default is
#   used, so a typo can never break the generated Lua. The values are written into `lua/shell_managed/ide.lua` at sync.

# @internal
# @description Print the limit definitions: `key<TAB>default<TAB>kind<TAB>description` (kind: int or list).
# @stdout One line per limit.
# @exitcode 0 Always.
# @example
#   _shell::nvim::limit_defs | cut -f1
#
_shell::nvim::limit_defs() {
	cat <<'EOF'
nav.hover_delay	350	int	ms of pause before the mouse hover documentation appears
nav.max_items	200	int	most entries shown in a call hierarchy or references list
nav.hover_max_lines	60	int	most lines of a hover window
nav.hover_max_width	100	int	widest hover window (columns)
nav.hover_max_height	30	int	tallest hover window (lines)
git.max_commits	300	int	most commits loaded by a history or graph view
perf.bigfile_mb	2	int	files larger than this (MB) open with the heavy features off
perf.bigfile_line_len	3000	int	files with a longer line open with the heavy features off
perf.max_terminals	3	int	most terminals open at once
perf.max_hidden_buffers	15	int	most hidden buffers kept (the oldest are closed)
perf.idle_buffer_minutes	30	int	close hidden buffers idle for this long (0: never)
perf.lsp_idle_minutes	20	int	stop language servers idle for this long (0: never; they restart on demand)
perf.undo_levels	1000	int	undo history per buffer
perf.session_max_files	30	int	saved sessions kept (the oldest are removed)
perf.session_max_kb	512	int	largest saved session file in KB (bigger ones are removed)
perf.watcher_max_files	20000	int	above this many files in a project, file watchers are switched off
perf.startup_budget_ms	150	int	total startup budget for shell::nvim::ide::perf
perf.first_editor_budget_ms	120	int	time-to-first-usable-editor budget for shell::nvim::ide::perf
perf.plugin_budget_ms	30	int	a plugin slower than this is flagged by shell::nvim::ide::perf
perf.excludes	node_modules,.git,vendor,dist,build,target,.cache,.next,__pycache__	list	folders left out of file watchers and search
EOF
}

# @internal
# @description Tell whether a value is valid for a kind: `int` is 0 to 999999999, `list` is comma separated names.
# @arg $1 string Kind.
# @arg $2 string Value.
# @exitcode 0 Valid.
# @exitcode 1 Not valid.
# @example
#   _shell::nvim::limit_valid int 300
#
_shell::nvim::limit_valid() {
	case "$1" in
	int)
		case "$2" in "" | *[!0-9]*) return 1 ;; esac
		[ "${#2}" -le 9 ]
		;;
	list)
		case "$2" in "" | *[!A-Za-z0-9._*,-]* | ,* | *,, | *,,*) return 1 ;; esac
		return 0
		;;
	*) return 1 ;;
	esac
}

# @internal
# @description The value of a limit: the environment override, else the file, else the default. An invalid value falls back to
#   the default with a warning.
# @arg $1 string Limit key (for example perf.max_terminals).
# @stdout The value.
# @exitcode 0 Printed.
# @exitcode 3 No such limit.
# @example
#   cap="$(_shell::nvim::limit_value git.max_commits)"
#
_shell::nvim::limit_value() {
	local def kind dflt v envname
	def="$(_shell::nvim::limit_defs | awk -F'\t' -v k="$1" '$1 == k { print; exit }')"
	[ -n "$def" ] || return "$RETURN_NOT_FOUND"
	dflt="$(printf '%s' "$def" | cut -f2)"
	kind="$(printf '%s' "$def" | cut -f3)"
	envname="SHELL_NVIM_LIMIT_$(printf '%s' "$1" | tr 'a-z.' 'A-Z_')"
	eval "v=\"\${$envname-}\""
	if [ -z "$v" ] && [ -f "$SHELL_NVIM_IDE_LIMITS_FILE" ]; then
		v="$(sed -n "s/^[[:space:]]*$(printf '%s' "$1" | sed 's/\./\\./g')[[:space:]]*=[[:space:]]*//p" "$SHELL_NVIM_IDE_LIMITS_FILE" | tail -n 1 | sed 's/[[:space:]]*$//')"
	fi
	if [ -n "$v" ] && ! _shell::nvim::limit_valid "$kind" "$v"; then
		shell::logger::warn "Limit $1: '$v' is not valid (${kind}); using the default $dflt."
		v=""
	fi
	printf '%s\n' "${v:-$dflt}"
}

# @internal
# @description Print the Lua settings of the limits: `nav = {...}`, `git = {...}`, `perf = {...}` (a list becomes a table of strings).
# @stdout Lua table entries (indented two spaces).
# @exitcode 0 Always.
# @example
#   _shell::nvim::limits_lua
#
_shell::nvim::limits_lua() {
	local section key line kind v items i last=""
	while IFS= read -r line; do
		key="$(printf '%s' "$line" | cut -f1)"
		kind="$(printf '%s' "$line" | cut -f3)"
		section="${key%%.*}"
		if [ "$section" != "$last" ]; then
			[ -z "$last" ] || printf '  },\n'
			printf '  %s = {\n' "$section"
			last="$section"
		fi
		v="$(_shell::nvim::limit_value "$key")"
		if [ "$kind" = "list" ]; then
			items=""
			for i in $(printf '%s' "$v" | tr ',' ' '); do items="$items\"$i\", "; done
			printf '    %s = { %s },\n' "${key#*.}" "${items%, }"
		else
			printf '    %s = %s,\n' "${key#*.}" "$v"
		fi
	done <<EOF
$(_shell::nvim::limit_defs)
EOF
	[ -z "$last" ] || printf '  },\n'
}

# @description Show and change the limits of IDE mode: navigation caps, the size of git history views, large-file thresholds and
#   the memory limits (terminals, hidden buffers, idle timeouts, undo, sessions, file watchers). Stored in
#   `~/.shell-config/nvim/ide/limits.conf`; a change is synced into the profile's managed Lua.
# @option -h | --help Show help and return.
# @option --profile Profile to sync after a change (default: the active one).
# @option -n | --dry-run Print what would change and write nothing.
# @option -y | --yes Do not ask for confirmation (`reset` of everything).
# @option -q | --quiet Print only warnings and errors.
# @arg $1 string Subcommand: list (default), get, set, reset.
# @arg $2 string Limit key (get, set, reset).
# @arg $3 string Value (set).
# @exitcode 0 Done.
# @exitcode 2 Invalid option, subcommand or value.
# @exitcode 3 No such limit.
# @exitcode 9 Cancelled.
# @example
#   shell::nvim::ide::limits set perf.max_terminals 5
#   shell::nvim::ide::limits list
#
shell::nvim::ide::limits() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Show and change the limits of IDE mode"
		shell::logger::usage "shell::nvim::ide::limits [list | get <key> | set <key> <value> | reset [key]] [--profile P] [-n] [-y] [-q]"
		shell::logger::option "list" "Every limit with its value, default and meaning"
		shell::logger::option "get <key>" "Print one value"
		shell::logger::option "set <key> <value>" "Change one limit (a list uses commas)"
		shell::logger::option "reset [key]" "Back to the default (every limit without a key)"
		shell::logger::option "--profile" "Profile to sync after a change (default: the active one)"
		shell::logger::option "-n, --dry-run" "Print what would change and write nothing"
		shell::logger::option "-y, --yes" "Do not ask for confirmation"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::note "File: $SHELL_NVIM_IDE_LIMITS_FILE (key=value lines, yours to edit). SHELL_NVIM_LIMIT_<KEY> overrides it for one run."
		shell::logger::example "shell::nvim::ide::limits set perf.max_terminals 5"
		return "$RETURN_SUCCESS"
	fi
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" sub="" key="" val="" have_val="false" line kind dflt desc v tab lk ld
	tab="$(printf '\t')"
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
		-*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		*)
			if [ -z "$sub" ]; then
				sub="$1"
			elif [ -z "$key" ]; then
				key="$1"
			elif [ "$have_val" = "false" ]; then
				val="$1"
				have_val="true"
			else
				shell::logger::error "Too many arguments: $1"
				return "$RETURN_INVALID"
			fi
			;;
		esac
		shift
	done
	[ -n "$sub" ] || sub="list"
	if [ -n "$key" ]; then
		line="$(_shell::nvim::limit_defs | awk -F'\t' -v k="$key" '$1 == k { print; exit }')"
		[ -n "$line" ] || {
			shell::logger::error "Unknown limit '$key'. See: shell::nvim::ide::limits list"
			return "$RETURN_NOT_FOUND"
		}
		dflt="$(printf '%s' "$line" | cut -f2)"
		kind="$(printf '%s' "$line" | cut -f3)"
	fi
	case "$sub" in
	list)
		printf '%-26s %-10s %-10s %s\n' "LIMIT" "VALUE" "DEFAULT" "MEANING"
		_shell::nvim::limit_defs | while IFS="$tab" read -r lk ld _ desc; do
			v="$(_shell::nvim::limit_value "$lk")"
			printf '%-26s %-10s %-10s %s\n' "$lk" "$(printf '%.10s' "$v")" "$(printf '%.10s' "$ld")" "$desc"
		done
		return "$RETURN_SUCCESS"
		;;
	get)
		[ -n "$key" ] || {
			shell::logger::error "Name a limit."
			return "$RETURN_INVALID"
		}
		_shell::nvim::limit_value "$key"
		return $?
		;;
	set)
		{ [ -n "$key" ] && [ "$have_val" = "true" ]; } || {
			shell::logger::error "Usage: shell::nvim::ide::limits set <key> <value>"
			return "$RETURN_INVALID"
		}
		_shell::nvim::limit_valid "$kind" "$val" || {
			shell::logger::error "'$val' is not a valid value for $key ($kind: $([ "$kind" = int ] && echo 'digits only' || echo 'names separated by commas'))."
			return "$RETURN_INVALID"
		}
		_shell::nvim::limit_store "$key" "$val" || return $?
		[ "$dry_run" = "true" ] || _shell::nvim::ok "$key = $val"
		;;
	reset)
		if [ -z "$key" ]; then
			_shell::nvim::confirm "Reset every IDE limit to its default?" || return $?
			_shell::nvim::limit_store "" "" || return $?
		else
			_shell::nvim::limit_store "$key" "" || return $?
		fi
		[ "$dry_run" = "true" ] || _shell::nvim::ok "Limits reset."
		;;
	*)
		shell::logger::error "Unknown subcommand '$sub'. Use: list, get, set, reset."
		return "$RETURN_INVALID"
		;;
	esac
	if [ "$dry_run" != "true" ]; then
		profile="$(_shell::nvim::resolve_profile "$profile")"
		shell::nvim::feature::sync --profile "$profile" -q >/dev/null 2>&1 || true
	fi
	return "$RETURN_SUCCESS"
}

# @internal
# @description Change one `key=value` line of the limits file (a value of "" removes the line; a key of "" removes every line),
#   keeping every other line, and write it atomically. Uses the caller's dry_run.
# @arg $1 string Limit key, or "" for all.
# @arg $2 string Value, or "" to remove.
# @exitcode 0 Written, unchanged or dry-run.
# @exitcode 1 The file is not writable.
# @example
#   _shell::nvim::limit_store perf.max_terminals 5
#
_shell::nvim::limit_store() {
	local file="$SHELL_NVIM_IDE_LIMITS_FILE" tmp body
	if [ "$dry_run" = "true" ]; then
		_shell::nvim::info "[dry-run] would write $file"
		return 0
	fi
	mkdir -p "${file%/*}" 2>/dev/null || {
		shell::logger::error "${file%/*} cannot be created."
		return "$RETURN_FAILURE"
	}
	if [ -e "$file" ] && [ ! -w "$file" ]; then
		shell::logger::error "$file is not writable: change its permissions, then retry."
		return "$RETURN_FAILURE"
	fi
	if [ -f "$file" ]; then body="$(cat "$file")"; else body="# Limits of IDE mode (shell::nvim::ide::limits). key=value, one per line; remove a line for the default."; fi
	body="$(printf '%s\n' "$body" | K="$1" V="$2" awk '
		BEGIN { k = ENVIRON["K"]; v = ENVIRON["V"]; done = 0 }
		{
			line = $0
			sub(/^[ \t]+/, "", line)
			split(line, kv, /[ \t]*=[ \t]*/)
			if (k == "" && line !~ /^#/ && line ~ /=/) next
			if (k != "" && kv[1] == k && line !~ /^#/) { if (v != "" && !done) { print k "=" v; done = 1 } next }
			print $0
		}
		END { if (k != "" && v != "" && !done) print k "=" v }')"
	tmp="$(mktemp "${file%/*}/.limits.XXXXXX")" || {
		shell::logger::error "${file%/*} is not writable."
		return "$RETURN_FAILURE"
	}
	if printf '%s\n' "$body" >"$tmp" && mv -f "$tmp" "$file"; then
		return 0
	fi
	rm -f "$tmp"
	return "$RETURN_FAILURE"
}
