#!/usr/bin/env bash
# @file lang/git/commit/pick_empty.sh
# @brief shell::git::commit::pick::empty

# @description Cherry-picks commits, keeping the ones that were empty.
#   A commit with no changes is normally skipped (git would stop on it); this
#   keeps it, which preserves its message and metadata. `git cherry-pick --allow-empty`.
# @option -n | --dry-run Optional. Print the git command instead of executing it.
# @option -h | --help Show this help message.
# @arg $@ string revision: One or more commits.
# @exitcode 0 Success.
# @exitcode 1 The operation failed.
# @exitcode 11 The user picked the "← Back" entry (SHELL_FZF_BACK_LABEL); nothing was changed.
# @exitcode 2 Invalid usage.
# @see shell::git::commit::pick::apply
# @example
#   shell::git::commit::pick::empty a1b2c3d
#
shell::git::commit::pick::empty() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Cherry-pick commits, keeping those that were empty"
		shell::logger::usage "shell::git::commit::pick::empty [-n] [-h] <revision>..."
		shell::logger::option "-n, --dry-run" "Print the git command instead of executing it"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::commit::pick::empty a1b2c3d"
		return "$RETURN_SUCCESS"
	fi
	shell::git::commit::pick::apply --allow-empty "$@"
}
