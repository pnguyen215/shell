#!/usr/bin/env bash
# @file lang/git/commit/pick_quit.sh
# @brief shell::git::commit::pick::quit

# @description Stops the cherry-pick but keeps everything as it is now.
#   Forgets the sequence (so a new cherry-pick can start) without touching HEAD,
#   the index or the working tree: whatever was applied stays, conflict markers
#   included. `git cherry-pick --quit`.
# @option -n | --dry-run Optional. Print the git command instead of executing it.
# @option -h | --help Show this help message.
# @exitcode 0 The state was cleared.
# @exitcode 1 Nothing in progress, or git failed.
# @exitcode 2 Invalid usage.
# @see shell::git::commit::pick::abort
# @example
#   shell::git::commit::pick::quit
#
shell::git::commit::pick::quit() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Forget the cherry-pick state but keep the index and working tree"
		shell::logger::usage "shell::git::commit::pick::quit [-n] [-h]"
		shell::logger::option "-n, --dry-run" "Print the git command instead of executing it"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::commit::pick::quit"
		return "$RETURN_SUCCESS"
	fi
	_shell::git::commit::pick::control quit "$@"
}
