#!/usr/bin/env bash
# @file lang/git/config/list.sh
# @brief shell::git::config::list

# @description Lists all Git configuration key-value pairs with their origin file.
#
#   Defaults to listing the local project configuration (.git/config).
#   Use the --global flag to list the user's global configuration (~/.gitconfig).
#   Each line is `file:<path><TAB><key>=<value>` (git's `--show-origin` format),
#   on stdout, so it can be piped to `grep`, `cut` or `column`.
#
# @option -g | --global Optional. List global configuration instead of local.
# @option -n | --dry-run Optional. Print the planned git command instead of executing.
# @option -h | --help Show this help message.
# @stdout The configuration, one entry per line, with its origin file.
# @exitcode 0 Success.
# @exitcode 1 The operation failed or not in a git repository (when listing local).
# @exitcode 2 Invalid usage.
# @example
#   shell::git::config::list
#   shell::git::config::list --global
#
shell::git::config::list() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "List Git configuration entries with their origin file"
		shell::logger::usage "shell::git::config::list [-g] [-n] [-h]"
		shell::logger::option "-g, --global" "List the global configuration instead of the local one"
		shell::logger::option "-n, --dry-run" "Print the git command instead of executing it"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::config::list"
		shell::logger::example "shell::git::config::list --global"
		return "$RETURN_SUCCESS"
	fi

	local scope="local" dry_run="false" out rc
	while [ "$#" -gt 0 ]; do
		case "$1" in
		-g | --global)
			scope="global"
			shift
			;;
		-n | --dry-run)
			dry_run="true"
			shift
			;;
		*)
			shell::logger::error "Unknown option or argument: $1"
			return "$RETURN_INVALID"
			;;
		esac
	done

	_shell::git::config::preflight "$scope" || return "$RETURN_FAILURE"

	if [ "$dry_run" = "true" ]; then
		shell::exec::command -n git config "--$scope" --list --show-origin
		return "$RETURN_SUCCESS"
	fi

	out="$(git config "--$scope" --list --show-origin 2>&1)"
	rc=$?
	if [ "$rc" -ne 0 ]; then
		case "$out" in
		*"unable to read config file"*)
			shell::logger::warn "No ${scope} Git configuration found yet"
			;;
		*)
			shell::logger::error "git config failed: ${out}"
			;;
		esac
		return "$RETURN_FAILURE"
	fi

	if [ -n "$out" ]; then
		printf '%s\n' "$out"
	fi
	return "$RETURN_SUCCESS"
}
