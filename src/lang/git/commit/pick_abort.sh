#!/usr/bin/env bash
# @file lang/git/commit/pick_abort.sh
# @brief shell::git::commit::pick::abort

# @description Cancels the cherry-pick in progress and restores the branch.
#   Puts HEAD back where the whole sequence started and drops what it changed,
#   including commits already made by it and any conflict resolution you did.
#   `git cherry-pick --abort`. For a version that asks first, use
#   shell::git::commit::pick::fzf::abort.
# @option -n | --dry-run Optional. Print the git command instead of executing it.
# @option -h | --help Show this help message.
# @exitcode 0 Aborted.
# @exitcode 1 Nothing in progress, or git failed.
# @exitcode 2 Invalid usage.
# @see shell::git::commit::pick::quit
# @see shell::git::commit::pick::fzf::abort
# @example
#   shell::git::commit::pick::abort
#
shell::git::commit::pick::abort() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Cancel the cherry-pick and restore the branch to where it started"
		shell::logger::usage "shell::git::commit::pick::abort [-n] [-h]"
		shell::logger::option "-n, --dry-run" "Print the git command instead of executing it"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::note "This discards the cherry-pick's changes, including your conflict resolution."
		shell::logger::example "shell::git::commit::pick::abort"
		return "$RETURN_SUCCESS"
	fi
	_shell::git::commit::pick::control abort "$@"
}
