#!/usr/bin/env bash
# @file lang/git/branch/push_current.sh
# @brief shell::git::branch::push::current

# @description Convenience wrapper around shell::git::branch::push that automatically detects
#   the currently checked-out branch and invokes the push command for it.
# @option -n | --dry-run Optional. Print the command via shell::logger::command_clip instead of executing it.
# @option -h | --help Show this help message.
# @exitcode 1 The operation failed.
# @example
#   shell::git::branch::push::current
#   shell::git::branch::push::current -n
#
shell::git::branch::push::current() {
	local current_branch
	current_branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)

	if [ -z "$current_branch" ]; then
		shell::logger::error "Not inside a Git repository"
		return $RETURN_FAILURE
	fi

	shell::git::branch::push "$current_branch"
}
