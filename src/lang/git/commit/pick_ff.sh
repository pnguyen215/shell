#!/usr/bin/env bash
# @file lang/git/commit/pick_ff.sh
# @brief shell::git::commit::pick::ff

# @description Cherry-picks commits, fast-forwarding when git can.
#   When HEAD is exactly the parent of the commit, the branch is moved to the
#   commit itself (same hash, linear history); otherwise git cherry-picks as
#   usual. `git cherry-pick --ff`; git refuses it together with -x, -s or --no-commit.
# @option -n | --dry-run Optional. Print the git command instead of executing it.
# @option -h | --help Show this help message.
# @arg $@ string revision: One or more commits.
# @exitcode 0 Success.
# @exitcode 1 The operation failed.
# @exitcode 11 The user picked the "← Back" entry (SHELL_FZF_BACK_LABEL); nothing was changed.
# @exitcode 2 Invalid usage.
# @see shell::git::commit::pick::apply
# @example
#   shell::git::commit::pick::ff a1b2c3d
#
shell::git::commit::pick::ff() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Cherry-pick, fast-forwarding when HEAD is the commit's parent"
		shell::logger::usage "shell::git::commit::pick::ff [-n] [-h] <revision>..."
		shell::logger::option "-n, --dry-run" "Print the git command instead of executing it"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::commit::pick::ff a1b2c3d"
		return "$RETURN_SUCCESS"
	fi
	shell::git::commit::pick::apply --ff "$@"
}
