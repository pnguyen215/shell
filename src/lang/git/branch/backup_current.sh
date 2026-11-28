#!/usr/bin/env bash
# @file lang/git/branch/backup_current.sh
# @brief shell::git::branch::backup::current

# @description Creates a local backup branch of the currently checked-out branch without switching HEAD. Sends a Telegram activity notification on success.
#
#   1. Determine the currently checked-out branch.
#   2. Call shell::git::branch::backup with the current branch name.
# @option -n | --dry-run Optional. Print the git branch command via shell::logger::command_clip instead of executing it.
# @option -h | --help Show this help message.
# @exitcode 1 The operation failed.
# @example
#   shell::git::branch::backup::current
#
shell::git::branch::backup::current() {
	local current_branch
	current_branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)

	if [ -z "$current_branch" ]; then
		shell::logger::error "Not inside a Git repository"
		return $RETURN_FAILURE
	fi

	shell::git::branch::backup "${current_branch}"
}
