#!/usr/bin/env bash
# @file lang/git/branch/rename_current.sh
# @brief shell::git::branch::rename::current

# @description Renames the currently checked-out branch to a new name, both locally and on
#   the remote origin. Delegates entirely to shell::git::branch::rename.
# @option -n | --dry-run Optional. Print the commands instead of executing them.
# @option -h | --help Show this help message.
# @arg $1 string new_name: Desired new branch name.
# @exitcode 0 Success.
# @exitcode 1 The operation failed.
# @exitcode 2 Invalid or missing arguments.
# @example
#   shell::git::branch::rename::current "feature/new-name"
#   shell::git::branch::rename::current -n "feature/new-name"
#
shell::git::branch::rename::current() {
	if [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Rename the currently checked-out branch locally and on remote origin"
		shell::logger::usage "shell::git::branch::rename::current [-n] [-h] <new_name>"
		shell::logger::item "new_name" "Desired new branch name"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::option "-n, --dry-run" "Print the commands instead of executing them"
		shell::logger::example "shell::git::branch::rename::current \"feature/new-name\""
		shell::logger::example "shell::git::branch::rename::current -n \"feature/new-name\""
		return $RETURN_SUCCESS
	fi

	local dry_run="false"
	if [ "$1" = "-n" ] || [ "$1" = "--dry-run" ]; then
		dry_run="true"
		shift
	fi

	local new_name="$1"

	if [ -z "$new_name" ]; then
		shell::logger::error "New branch name is required"
		return $RETURN_INVALID
	fi

	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return $RETURN_FAILURE
	fi

	local current_branch
	current_branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)

	if [ -z "$current_branch" ]; then
		shell::logger::error "Could not determine current branch"
		return $RETURN_FAILURE
	fi

	if [ "$dry_run" = "true" ]; then
		shell::git::branch::rename -n "${current_branch}" "${new_name}"
	else
		shell::git::branch::rename "${current_branch}" "${new_name}"
	fi
}
