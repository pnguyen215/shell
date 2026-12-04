#!/usr/bin/env bash
# @file lang/git/config/unset.sh
# @brief shell::git::config::unset

# @description Removes a specific key from the Git configuration.
#
#   Only the chosen scope is touched: removing a local key leaves the global
#   value in place (and the other way round). A key with several values is
#   refused instead of being wiped.
#
# @arg $1 string key: The configuration key to remove.
# @option -g | --global Optional. Remove the key from the global configuration.
# @option -n | --dry-run Optional. Print the planned git command instead of executing.
# @option -h | --help Show this help message.
# @exitcode 0 Success.
# @exitcode 1 Key not found or operation failed.
# @exitcode 2 Missing or invalid key, or invalid usage.
# @example
#   shell::git::config::unset "user.signingkey"
#   shell::git::config::unset -g "credential.helper"
#
shell::git::config::unset() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Remove a key from the Git configuration"
		shell::logger::usage "shell::git::config::unset [-g] [-n] [-h] <key>"
		shell::logger::item "key" "e.g. user.signingkey"
		shell::logger::option "-g, --global" "Remove from the global configuration instead of the local one"
		shell::logger::option "-n, --dry-run" "Print the git command instead of executing it"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::config::unset user.signingkey"
		shell::logger::example "shell::git::config::unset -g credential.helper"
		return "$RETURN_SUCCESS"
	fi

	local scope="local" dry_run="false" end_opts="false" key="" have_key="false" count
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
				shell::logger::error "Unknown option: $1"
				return "$RETURN_INVALID"
				;;
			esac
		fi
		if [ "$have_key" = "true" ]; then
			shell::logger::error "Only one key is accepted (got '$key' and '$1')"
			return "$RETURN_INVALID"
		fi
		key="$1"
		have_key="true"
		shift
	done

	if [ "$have_key" = "false" ]; then
		shell::logger::error "A key is required, e.g. user.signingkey"
		return "$RETURN_INVALID"
	fi
	if ! _shell::git::config::validate key "$key"; then
		shell::logger::error "Invalid key: '$key' (expected section.name, e.g. user.signingkey)"
		return "$RETURN_INVALID"
	fi

	_shell::git::config::preflight "$scope" || return "$RETURN_FAILURE"

	count="$(_shell::git::config::count "$scope" "$key")"
	if [ "${count:-0}" -eq 0 ]; then
		shell::logger::warn "Key not found in the ${scope} configuration: ${key}"
		return "$RETURN_FAILURE"
	fi
	if [ "${count:-0}" -gt 1 ]; then
		shell::logger::error "'${key}' has ${count} values in the ${scope} configuration; refusing to remove them all (use git config --unset-all)"
		return "$RETURN_FAILURE"
	fi

	if [ "$dry_run" = "true" ]; then
		shell::exec::command -n git config "--$scope" --unset -- "$key"
		return "$RETURN_SUCCESS"
	fi

	if ! shell::exec::command git config "--$scope" --unset -- "$key"; then
		shell::logger::error "Could not remove '${key}' from the ${scope} configuration"
		return "$RETURN_FAILURE"
	fi
	shell::logger::success "Removed ${key} from the ${scope} configuration"
	return "$RETURN_SUCCESS"
}
