#!/usr/bin/env bash
# @file nvim/search.sh
# @brief Search and replace presets: fuzzy file and text search, project-wide replace, motion jumps, quickfix helpers.
# @description
#   Each preset is a registry feature (`search.telescope`, `search.fzflua`, `search.grugfar`, `search.spectre`,
#   `search.flash`, `search.quickfix`) with its own flag, description, default Vim-style keys and spec. The two
#   pickers are an exclusive pair, and so are the two replace tools. Every preset needs ripgrep; file search also
#   wants fd. `apply` reports missing tools and, after changing flags, any keymap that two enabled features claim
#   (language, search, AI and core keys alike; see `shell::nvim::keymap::conflicts`).

# @description List the search and replace presets with their state, the executables missing here and a description.
# @option -h | --help Show help and return.
# @option --profile Profile (default: the active one).
# @option --enabled Only the enabled presets.
# @exitcode 0 Printed.
# @exitcode 2 Invalid option.
# @example
#   shell::nvim::search::list
#
shell::nvim::search::list() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "List the search and replace presets"
		shell::logger::usage "shell::nvim::search::list [--profile P] [--enabled]"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--enabled" "Only the enabled presets"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::search::list --enabled"
		return "$RETURN_SUCCESS"
	fi
	local profile="" only="all"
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
		--enabled) only="enabled" ;;
		*)
			shell::logger::error "Unknown option: $1"
			return "$RETURN_INVALID"
			;;
		esac
		shift
	done
	profile="$(_shell::nvim::preset_profile "$profile")" || return $?
	_shell::nvim::preset_table "$profile" search "$only"
	return "$RETURN_SUCCESS"
}

# @description Enable search and replace presets. A preset that shares an exclusive group with an enabled one
#   replaces it (Telescope or fzf-lua, grug-far or spectre). Missing ripgrep or fd is reported with an install
#   hint, and keymap conflicts between enabled features are listed afterwards.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print what would change and write nothing.
# @option -y | --yes Do not ask for confirmation.
# @option -q | --quiet Print only warnings and errors.
# @option --profile Profile (default: the active one).
# @option --sync Also run the headless plugin sync.
# @arg $@ string Presets: telescope fzflua grugfar spectre flash quickfix.
# @exitcode 0 Applied (missing tools and conflicts are warnings).
# @exitcode 2 Invalid option, or no preset given.
# @exitcode 3 Unknown preset.
# @exitcode 9 Declined.
# @example
#   shell::nvim::search::apply telescope grugfar flash
#   shell::nvim::search::apply quickfix -n
#
shell::nvim::search::apply() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Enable search and replace presets"
		shell::logger::usage "shell::nvim::search::apply [-n] [-y] [--profile P] [--sync] <preset>..."
		shell::logger::option "-n, --dry-run" "Print what would change and write nothing"
		shell::logger::option "-y, --yes" "Do not ask for confirmation"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--sync" "Also run the headless plugin sync"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::note "Presets: telescope fzflua grugfar spectre flash quickfix"
		shell::logger::example "shell::nvim::search::apply telescope grugfar flash"
		return "$RETURN_SUCCESS"
	fi
	_shell::nvim::search_change enable "$@"
}

# @description Turn search and replace presets off. Nothing else is touched; the plugins are cleaned at the next sync.
# @option -h | --help Show help and return.
# @option -n | --dry-run Print what would change and write nothing.
# @option -y | --yes Do not ask for confirmation.
# @option -q | --quiet Print only warnings and errors.
# @option --profile Profile (default: the active one).
# @option --sync Also run the headless plugin sync.
# @arg $@ string Presets, or `all`.
# @exitcode 0 Removed.
# @exitcode 2 Invalid option, or no preset given.
# @exitcode 3 Unknown preset.
# @exitcode 9 Declined.
# @example
#   shell::nvim::search::remove flash
#   shell::nvim::search::remove all -y
#
shell::nvim::search::remove() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Turn search and replace presets off"
		shell::logger::usage "shell::nvim::search::remove [-n] [-y] [--profile P] [--sync] <preset>..."
		shell::logger::option "-n, --dry-run" "Print what would change and write nothing"
		shell::logger::option "-y, --yes" "Do not ask for confirmation"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--sync" "Also run the headless plugin sync"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::search::remove flash"
		return "$RETURN_SUCCESS"
	fi
	_shell::nvim::search_change disable "$@"
}

# @internal
# @description Shared body of `apply` and `remove`: parse, resolve to feature keys, change the flags, report.
# @arg $1 string `enable` or `disable`.
# @arg $@ string Options and presets.
# @exitcode 0 Done.
# @exitcode 2 Invalid option.
# @exitcode 3 Unknown preset.
# @example
#   _shell::nvim::search_change enable telescope
#
_shell::nvim::search_change() {
	local action="$1"
	shift
	local dry_run="false" yes="false" verbose="false" quiet="false" profile="" names="" sync="false"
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
		--sync) sync="true" ;;
		-*)
			_shell::nvim::flag "$1" || {
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
			}
			;;
		*) names="$names $1" ;;
		esac
		shift
	done
	[ -n "$(printf '%s' "$names" | tr -d ' ')" ] || {
		shell::logger::error "Name a preset: $(_shell::nvim::preset_keys search | sed 's/^search\.//' | tr '\n' ' ')"
		return "$RETURN_INVALID"
	}
	if [ "$action" = "enable" ]; then
		case " $names " in
		*" all "*)
			shell::logger::error "'all' is only for remove: pick one fuzzy finder (telescope or fzflua) and one replace tool (grugfar or spectre)."
			return "$RETURN_INVALID"
			;;
		esac
	fi
	profile="$(_shell::nvim::preset_profile "$profile")" || return $?
	local keys line
	keys="$(_shell::nvim::preset_resolve search "$names")" || return $?
	local -a flags=(--profile "$profile") karr=()
	[ "$dry_run" = "true" ] && flags+=(-n)
	[ "$yes" = "true" ] && flags+=(-y)
	[ "$quiet" = "true" ] && flags+=(-q)
	[ "$sync" = "true" ] && flags+=(--sync)
	while IFS= read -r line; do [ -n "$line" ] && karr+=("$line"); done <<EOF
$keys
EOF
	if [ "$action" = "enable" ]; then
		shell::nvim::feature::enable "${flags[@]}" "${karr[@]}" || return $?
		_shell::nvim::preset_report "$profile" search "${karr[@]}" || shell::logger::warn "The presets are enabled; install the missing tools (shell::nvim::search::deps shows how)."
		_shell::nvim::preset_conflict_note "$profile"
	else
		shell::nvim::feature::disable "${flags[@]}" "${karr[@]}" || return $?
	fi
	return "$RETURN_SUCCESS"
}

# @description Check ripgrep and fd, the two programs the search presets call, and say how to install a missing one.
# @option -h | --help Show help and return.
# @exitcode 0 Both are installed.
# @exitcode 2 Invalid option.
# @exitcode 3 One of them is missing.
# @example
#   shell::nvim::search::deps
#
shell::nvim::search::deps() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Check ripgrep and fd"
		shell::logger::usage "shell::nvim::search::deps"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::search::deps"
		return "$RETURN_SUCCESS"
	fi
	[ "$#" -eq 0 ] || {
		shell::logger::error "Unknown option: $1"
		return "$RETURN_INVALID"
	}
	local rc=0
	if _shell::nvim::have_bin rg; then
		shell::logger::success "ripgrep (rg) is installed."
	else
		shell::logger::warn "ripgrep (rg) is missing: text search and project replace need it (brew install ripgrep, or apt install ripgrep)."
		rc="$RETURN_NOT_FOUND"
	fi
	if _shell::nvim::have_bin 'fd|fdfind'; then
		shell::logger::success "fd is installed."
	else
		shell::logger::warn "fd is missing: file search falls back to a slower finder (brew install fd, or apt install fd-find)."
		rc="$RETURN_NOT_FOUND"
	fi
	return "$rc"
}

# @description Pick search and replace presets with fzf (Tab marks several; the preview shows the keys and the tools
#   needed) and flip them. A thin wrapper over `shell::nvim::feature::fzf --group search`.
# @option -h | --help Show help and return.
# @option -n | --dry-run Choose, but only print what would change.
# @option -y | --yes Do not ask for confirmation.
# @option --profile Profile (default: the active one).
# @option --sync Run the headless plugin sync after each change.
# @exitcode 0 Left the picker.
# @exitcode 2 Invalid option.
# @exitcode 3 fzf is missing and could not be installed.
# @example
#   shell::nvim::search::fzf
#
shell::nvim::search::fzf() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Pick search and replace presets and turn them on or off"
		shell::logger::usage "shell::nvim::search::fzf [-n] [-y] [--profile P] [--sync]"
		shell::logger::option "-n, --dry-run" "Choose, but only print what would change"
		shell::logger::option "-y, --yes" "Do not ask for confirmation"
		shell::logger::option "--profile" "Profile (default: the active one)"
		shell::logger::option "--sync" "Run the headless plugin sync after each change"
		shell::logger::option "-h, --help" "Display this help message"
		shell::logger::example "shell::nvim::search::fzf"
		return "$RETURN_SUCCESS"
	fi
	shell::nvim::feature::fzf --group search "$@"
}
