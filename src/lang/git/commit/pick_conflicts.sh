#!/usr/bin/env bash
# @file lang/git/commit/pick_conflicts.sh
# @brief shell::git::commit::pick::conflicts

# @description Lists the files that are still in conflict.
#   One path per line on stdout, so it can be piped (`... | xargs`). Works for
#   any unresolved merge state, not only a cherry-pick. Exit status 0 means at
#   least one file is listed and 1 that there is no conflict.
# @option -h | --help Show this help message.
# @stdout The conflicted paths.
# @exitcode 0 At least one file is in conflict.
# @exitcode 1 No conflicts, or not in a repository.
# @exitcode 2 Invalid usage.
# @see shell::git::commit::pick::resolve
# @example
#   shell::git::commit::pick::conflicts
#   shell::git::commit::pick::conflicts | xargs "${EDITOR:-vi}"
#
shell::git::commit::pick::conflicts() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "List the files that are still in conflict"
		shell::logger::usage "shell::git::commit::pick::conflicts [-h]"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::commit::pick::conflicts"
		return "$RETURN_SUCCESS"
	fi
	if [ "$#" -gt 0 ]; then
		shell::logger::error "Unknown option or argument: $1"
		return "$RETURN_INVALID"
	fi
	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return "$RETURN_FAILURE"
	fi

	local files
	files="$(_shell::git::commit::pick::conflict_files)"
	if [ -z "$files" ]; then
		shell::logger::info "No conflicted files" >&2
		return "$RETURN_FAILURE"
	fi
	printf '%s\n' "$files"
}
