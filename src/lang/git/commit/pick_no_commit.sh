#!/usr/bin/env bash
# @file lang/git/commit/pick_no_commit.sh
# @brief shell::git::commit::pick::no_commit

# @description Cherry-picks commits without committing them.
#   Applies the changes to the index and working tree and stops, so several
#   commits can be squashed into one commit of your own, or edited first.
#   `git cherry-pick --no-commit`; see shell::git::commit::pick::apply for the
#   other options.
# @option -n | --dry-run Optional. Print the git command instead of executing it.
# @option -h | --help Show this help message.
# @arg $@ string revision: One or more commits.
# @exitcode 0 Success.
# @exitcode 1 The operation failed.
# @exitcode 11 The user picked the "← Back" entry (SHELL_FZF_BACK_LABEL); nothing was changed.
# @exitcode 2 Invalid usage.
# @see shell::git::commit::pick::apply
# @example
#   shell::git::commit::pick::no_commit a1b2c3d e4f5a6b
#
shell::git::commit::pick::no_commit() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Apply commits to the index and working tree without committing"
		shell::logger::usage "shell::git::commit::pick::no_commit [-n] [-h] <revision>..."
		shell::logger::option "-n, --dry-run" "Print the git command instead of executing it"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::commit::pick::no_commit a1b2c3d e4f5a6b"
		return "$RETURN_SUCCESS"
	fi
	shell::git::commit::pick::apply --no-commit "$@"
}
