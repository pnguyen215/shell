#!/usr/bin/env bash
# @file lang/git/branch/rename.sh
# @brief shell::git::branch::rename

# @description Renames a local Git branch both locally and on the remote origin, then
#   restores the originally checked-out branch and sends a Telegram notification.
#
#   Step 1 — git branch -m <old_name> <new_name>      — rename locally
#   Step 2 — git push -u origin <new_name>            — push new name with upstream tracking
#   Step 3 — git push origin --delete <old_name>      — remove old name from origin
#   (failure is logged and warned but does not abort — the old name
#   may not exist on origin if it was never pushed)
#   Step 4 — git checkout <original_branch>           — restore originally checked-out branch
#   Step 5 — shell::git::telegram::send_activity      — Telegram notification
# @option -n | --dry-run Optional. Print each command via shell::logger::command_clip instead of executing it.
# @option -h | --help Show this help message.
# @arg $1 string old_name: Current branch name.
# @arg $2 string new_name: Desired new branch name.
# @exitcode 0 Success.
# @exitcode 1 The operation failed.
# @exitcode 2 Invalid or missing arguments.
# @example
#   shell::git::branch::rename "feature/old-name" "feature/new-name"
#   shell::git::branch::rename -n "main" "mainline"
#
shell::git::branch::rename() {
	if [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Rename a Git branch locally and on remote origin, then restore current branch"
		shell::logger::usage "shell::git::branch::rename [-n] [-h] <old_name> <new_name>"
		shell::logger::item "old_name" "Current branch name"
		shell::logger::item "new_name" "Desired new branch name"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::option "-n, --dry-run" "Print the commands instead of executing them"
		shell::logger::example "shell::git::branch::rename \"feature/old-name\" \"feature/new-name\""
		shell::logger::example "shell::git::branch::rename -n \"main\" \"mainline\""
		return $RETURN_SUCCESS
	fi

	local dry_run="false"
	if [ "$1" = "-n" ] || [ "$1" = "--dry-run" ]; then
		dry_run="true"
		shift
	fi

	local old_name="$1"
	local new_name="$2"

	if [ -z "$old_name" ]; then
		shell::logger::error "Old branch name is required"
		return $RETURN_INVALID
	fi

	if [ -z "$new_name" ]; then
		shell::logger::error "New branch name is required"
		return $RETURN_INVALID
	fi

	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return $RETURN_FAILURE
	fi

	# Capture current branch so we can restore it after renaming.
	local current_branch
	current_branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)

	# ---------------------------------------------------------------------------
	# Commands — declared upfront for dry-run printing and execution.
	# ---------------------------------------------------------------------------
	local cmd_rename="git branch -m \"${old_name}\" \"${new_name}\""
	local cmd_push_new="git push -u origin \"${new_name}\""
	local cmd_delete_old="git push origin --delete \"${old_name}\""
	local cmd_restore="git checkout \"${current_branch}\""

	shell::logger::info "Renaming branch  : '${old_name}' → '${new_name}'"

	if [ "$dry_run" = "true" ]; then
		shell::logger::command_clip "$cmd_rename"
		shell::logger::command_clip "$cmd_push_new"
		shell::logger::command_clip "$cmd_delete_old"
		shell::logger::command_clip "$cmd_restore"
		return $RETURN_SUCCESS
	fi

	# Step 1 — rename locally.
	shell::logger::assert "$cmd_rename" \
		"Branch '${old_name}' renamed to '${new_name}' locally" \
		"Local branch rename aborted" || return $?

	# Step 2 — push new name to origin with upstream tracking.
	shell::logger::assert "$cmd_push_new" \
		"Branch '${new_name}' pushed to origin with upstream tracking" \
		"Push of renamed branch aborted" || return $?

	# Step 3 — delete old name on origin.
	# Non-fatal: the old name may never have been pushed to origin.
	if ! shell::logger::assert "$cmd_delete_old" \
		"Old branch '${old_name}' deleted on origin" \
		"Failed to delete '${old_name}' on origin — it may not exist remotely; continuing"; then
		shell::logger::warn "Run 'git push origin --delete ${old_name}' manually if the old remote branch still exists"
	fi

	# Step 4 — restore originally checked-out branch.
	# When the renamed branch was checked out, git branch -m already moved HEAD
	# to the new name, so we only need to restore if we were on a different branch.
	if [ "$current_branch" != "$old_name" ]; then
		shell::logger::assert "$cmd_restore" \
			"Restored original branch '${current_branch}'" \
			"Branch restore aborted" || return $?
	fi

	# Step 5 — Telegram notification.
	_shell::git::telegram::notify "Branch renamed" Old "${old_name}" New "${new_name}"

	return $RETURN_SUCCESS
}
