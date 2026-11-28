#!/usr/bin/env bash
# @file lang/git/config/set.sh
# @brief shell::git::config::set

# @description Sets or updates a Git configuration key-value pair.
#
#   If the key already exists, its value is overwritten.
#   Defaults to the local project configuration.
#   The value is passed to git as one argument (never through `eval`), so
#   quotes, `$` and spaces are stored exactly as given; an empty value is allowed.
#   A value that starts with `-` must follow `--` (`set -- core.pager -F`).
#   A key that already has several values (such as `remote.origin.fetch`) is
#   refused instead of being collapsed to one; setting the same value again
#   changes nothing.
#
# @arg $1 string key: The configuration key (e.g., "user.email").
# @arg $2 string value: The value to set.
# @option -g | --global Optional. Set the value in the global configuration.
# @option -n | --dry-run Optional. Print the planned git command instead of executing.
# @option -h | --help Show this help message.
# @exitcode 0 Success.
# @exitcode 1 The operation failed (not in a repository for local, key with several values).
# @exitcode 2 Invalid or missing arguments.
# @example
#   shell::git::config::set "user.name" "John Doe"
#   shell::git::config::set -g "core.editor" "nvim"
#
shell::git::config::set() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Set (or update) a Git configuration key"
		shell::logger::usage "shell::git::config::set [-g] [-n] [-h] [--] <key> <value>"
		shell::logger::item "key" "e.g. user.email"
		shell::logger::item "value" "The new value (may be empty; use -- if it starts with -)"
		shell::logger::option "-g, --global" "Write to the global configuration instead of the local one"
		shell::logger::option "-n, --dry-run" "Print the git command instead of executing it"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::config::set user.name \"John Doe\""
		shell::logger::example "shell::git::config::set -g core.editor nvim"
		return "$RETURN_SUCCESS"
	fi

	local scope="local" dry_run="false" end_opts="false"
	local key="" value="" have_key="false" have_value="false"
	local count old
	while [ "$#" -gt 0 ]; do
		if [ "$end_opts" = "false" ]; then
			case "$1" in
			-g | --global)
				scope="global"
				shift
				continue
				;;
			-n | --dry-run)
				dry_run="true"
				shift
				continue
				;;
			--)
				end_opts="true"
				shift
				continue
				;;
			-*)
				shell::logger::error "Unknown option: $1 (put -- before a value that starts with -)"
				return "$RETURN_INVALID"
				;;
			esac
		fi
		if [ "$have_key" = "false" ]; then
			key="$1"
			have_key="true"
		elif [ "$have_value" = "false" ]; then
			value="$1"
			have_value="true"
		else
			shell::logger::error "Too many arguments; expected <key> <value>"
			return "$RETURN_INVALID"
		fi
		shift
	done

	if [ "$have_key" = "false" ] || [ "$have_value" = "false" ]; then
		shell::logger::error "Usage: shell::git::config::set [-g] [-n] <key> <value>"
		return "$RETURN_INVALID"
	fi
	if ! _shell::git::config::validate key "$key"; then
		shell::logger::error "Invalid key: '$key' (expected section.name, e.g. user.email)"
		return "$RETURN_INVALID"
	fi

	_shell::git::config::preflight "$scope" || return "$RETURN_FAILURE"

	count="$(_shell::git::config::count "$scope" "$key")"
	if [ "${count:-0}" -gt 1 ]; then
		shell::logger::error "'${key}' has ${count} values in the ${scope} configuration; refusing to collapse them (use git config --replace-all)"
		return "$RETURN_FAILURE"
	fi
	if [ "${count:-0}" -eq 1 ]; then
		old="$(git config "--$scope" --get -- "$key" 2>/dev/null)"
		if [ "$old" = "$value" ]; then
			shell::logger::info "'${key}' already has this value in the ${scope} configuration"
			return "$RETURN_SUCCESS"
		fi
	fi

	if [ "$dry_run" = "true" ]; then
		shell::exec::command -n git config "--$scope" -- "$key" "$value"
		return "$RETURN_SUCCESS"
	fi

	if ! shell::exec::command git config "--$scope" -- "$key" "$value"; then
		shell::logger::error "Could not set '${key}' in the ${scope} configuration"
		return "$RETURN_FAILURE"
	fi
	shell::logger::success "Set ${key} in the ${scope} configuration"
	return "$RETURN_SUCCESS"
}
