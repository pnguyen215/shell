#!/usr/bin/env bash
# @file lang/git/commit/pick_skip.sh
# @brief shell::git::commit::pick::skip

# @description Skips the commit git is stopped on and goes on with the sequence.
#   Drops the pick that conflicted (its changes are discarded) and carries on
#   with the commits after it. `git cherry-pick --skip`.
# @option -n | --dry-run Optional. Print the git command instead of executing it.
# @option -h | --help Show this help message.
# @exitcode 0 The sequence completed.
# @exitcode 1 Nothing in progress, or it stopped again.
# @exitcode 2 Invalid usage.
# @see shell::git::commit::pick::status
# @example
#   shell::git::commit::pick::skip
#
shell::git::commit::pick::skip() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Skip the commit that stopped the cherry-pick and carry on"
		shell::logger::usage "shell::git::commit::pick::skip [-n] [-h]"
		shell::logger::option "-n, --dry-run" "Print the git command instead of executing it"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::commit::pick::skip"
		return "$RETURN_SUCCESS"
	fi
	_shell::git::commit::pick::control skip "$@"
}
