#!/usr/bin/env bash
# @file lang/git/commit/pick_with_reference.sh
# @brief shell::git::commit::pick::with_reference

# @description Cherry-picks commits and records where they came from.
#   Appends a line `(cherry picked from commit <hash>)` to each message, so a
#   backport can be traced to its source. `git cherry-pick -x`.
# @option -n | --dry-run Optional. Print the git command instead of executing it.
# @option -h | --help Show this help message.
# @arg $@ string revision: One or more commits.
# @exitcode 0 Success.
# @exitcode 1 The operation failed.
# @exitcode 11 The user picked the "← Back" entry (SHELL_FZF_BACK_LABEL); nothing was changed.
# @exitcode 2 Invalid usage.
# @see shell::git::commit::pick::apply
# @example
#   shell::git::commit::pick::with_reference a1b2c3d
#
shell::git::commit::pick::with_reference() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Cherry-pick and add a '(cherry picked from commit ...)' line"
		shell::logger::usage "shell::git::commit::pick::with_reference [-n] [-h] <revision>..."
		shell::logger::option "-n, --dry-run" "Print the git command instead of executing it"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::commit::pick::with_reference a1b2c3d"
		return "$RETURN_SUCCESS"
	fi
	shell::git::commit::pick::apply -x "$@"
}
