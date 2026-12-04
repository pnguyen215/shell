#!/usr/bin/env bash
# @file lang/git/config/get.sh
# @brief shell::git::config::get

# @description Retrieves the value of a specific Git configuration key.
#
#   Without `--global` the effective value is returned, the one git itself would
#   use (local, then global, then system), and it works outside a repository too.
#   With `--global` only the user's global configuration is read. The value is
#   printed alone on stdout, exactly as stored, so `$(shell::git::config::get k)`
#   is safe to use. A key with several values returns the last one.
#
# @arg $1 string key: The configuration key to retrieve (e.g., "user.email", "core.autocrlf").
# @option -g | --global Optional. Get the value from the global configuration.
# @option -h | --help Show this help message.
# @stdout The value.
# @exitcode 0 Success (key found and value printed).
# @exitcode 1 Key not found or operation failed.
# @exitcode 2 Missing or invalid key, or invalid usage.
# @example
#   shell::git::config::get "user.name"
#   shell::git::config::get -g "init.defaultBranch"
#
shell::git::config::get() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Print the value of a Git configuration key"
		shell::logger::usage "shell::git::config::get [-g] [-h] <key>"
		shell::logger::item "key" "e.g. user.email, core.autocrlf"
		shell::logger::option "-g, --global" "Read only the global configuration"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::config::get user.name"
		shell::logger::example "shell::git::config::get -g init.defaultBranch"
		return "$RETURN_SUCCESS"
	fi

	local global="false" end_opts="false" key="" have_key="false" rc
	while [ "$#" -gt 0 ]; do
		if [ "$end_opts" = "false" ]; then
			case "$1" in
			-g | --global)
				global="true"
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
		shell::logger::error "A key is required, e.g. user.email"
		return "$RETURN_INVALID"
	fi
	if ! _shell::git::config::validate key "$key"; then
		shell::logger::error "Invalid key: '$key' (expected section.name, e.g. user.email)"
		return "$RETURN_INVALID"
	fi
	if ! command -v git >/dev/null 2>&1; then
		shell::logger::error "git is not installed"
		return "$RETURN_FAILURE"
	fi

	if [ "$global" = "true" ]; then
		git config --global --get -- "$key"
	else
		git config --get -- "$key"
	fi
	rc=$?

	if [ "$rc" -ne 0 ]; then
		shell::logger::warn "Key not found: ${key}"
		return "$RETURN_FAILURE"
	fi
	return "$RETURN_SUCCESS"
}
