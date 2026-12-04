#!/usr/bin/env bash
# @file lang/git/branch/push_current_force.sh
# @brief shell::git::branch::push::current::force

# @description Convenience wrapper around shell::git::branch::push that automatically detects
#   the currently checked-out branch and invokes a force-push command for it.
#   This is a specialized function for the common case of needing to force-push the
#   current branch to origin. It prompts for confirmation before executing the force-push.
# @option -h | --help Show this help message.
# @exitcode 0 Success.
# @exitcode 1 The operation failed.
# @example
#   shell::git::branch::push::current::force
#
shell::git::branch::push::current::force() {
	if [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Force-push the currently active Git branch to origin"
		shell::logger::usage "shell::git::branch::push::current::force [-h]"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::example "shell::git::branch::push::current::force"
		return $RETURN_SUCCESS
	fi

	local current_branch
	current_branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)

	if [ -z "$current_branch" ]; then
		shell::logger::error "Not inside a Git repository"
		return $RETURN_FAILURE
	fi

	local force_cmd="git push --force origin \"${current_branch}\""

	if shell::ask::deny "Force-push the current branch '${current_branch}' to origin?"; then
		shell::logger::info "Force-push aborted"
		return $RETURN_SUCCESS
	fi

	shell::logger::assert "$force_cmd" \
		"Force-push executed successfully" "Force-push failed" || return $?

	return $RETURN_SUCCESS
}
