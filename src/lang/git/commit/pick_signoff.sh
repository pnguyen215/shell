#!/usr/bin/env bash
# @file lang/git/commit/pick_signoff.sh
# @brief shell::git::commit::pick::signoff

# @description Cherry-picks commits with a Signed-off-by trailer.
#   For projects that require the Developer Certificate of Origin. Uses your
#   `user.name` and `user.email`. `git cherry-pick -s`.
# @option -n | --dry-run Optional. Print the git command instead of executing it.
# @option -h | --help Show this help message.
# @arg $@ string revision: One or more commits.
# @exitcode 0 Success.
# @exitcode 1 The operation failed.
# @exitcode 11 The user picked the "← Back" entry (SHELL_FZF_BACK_LABEL); nothing was changed.
# @exitcode 2 Invalid usage.
# @see shell::git::commit::pick::apply
# @example
#   shell::git::commit::pick::signoff a1b2c3d
#
shell::git::commit::pick::signoff() {
	if [ "${1-}" = "-h" ] || [ "${1-}" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Cherry-pick and add a Signed-off-by trailer"
		shell::logger::usage "shell::git::commit::pick::signoff [-n] [-h] <revision>..."
		shell::logger::option "-n, --dry-run" "Print the git command instead of executing it"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::commit::pick::signoff a1b2c3d"
		return "$RETURN_SUCCESS"
	fi
	shell::git::commit::pick::apply -s "$@"
}
