#!/usr/bin/env bash
# @file lang/git/stash/branch_stash_remove_fzf.sh
# @brief shell::git::branch::stash::remove::fzf

# @description Presents an fzf picker of stashes for the current branch, then removes the
#   selected stash after confirmation.
#
#   Step 1 — Verify the git repository and capture the current branch.
#   Step 2 — Build a list of stashes filtered to the current branch.
#   Step 3 — Present a single-select picker via shell::ask::option.
#   Step 4 — Extract the stash reference (stash@{N}) from the selection.
#   Step 5 — Confirm removal with the user.
#   Step 6 — Execute: git stash drop <stash_ref>
# @option -n | --dry-run Optional. Print the command via shell::logger::command_clip instead of executing it.
# @option -h | --help Show this help message.
# @exitcode 0 Success.
# @exitcode 1 The operation failed.
# @exitcode 11 The user picked "← Back" in the list; nothing was changed.
# @example
#   shell::git::branch::stash::remove::fzf
#   shell::git::branch::stash::remove::fzf -n
#
shell::git::branch::stash::remove::fzf() {
	if [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Select a stash via fzf and remove it"
		shell::logger::usage "shell::git::branch::stash::remove::fzf [-n] [-h]"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::option "-n, --dry-run" "Print the command instead of executing it"
		shell::logger::example "shell::git::branch::stash::remove::fzf"
		shell::logger::example "shell::git::branch::stash::remove::fzf -n"
		return $RETURN_SUCCESS
	fi

	local dry_run="false"
	if [ "$1" = "-n" ] || [ "$1" = "--dry-run" ]; then
		dry_run="true"
		shift
	fi

	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return $RETURN_FAILURE
	fi

	# Step 1 — capture current branch for filtering.
	local current_branch
	current_branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)

	# Step 2 — build stash list filtered to current branch.
	# Stash list format: stash@{N}: WIP on <branch>: <message>
	local -a stash_lines
	while IFS= read -r line; do
		[ -n "$line" ] && stash_lines+=("$line")
	done < <(git stash list 2>/dev/null | grep "WIP on ${current_branch}:")

	if [ "${#stash_lines[@]}" -eq 0 ]; then
		shell::logger::warn "No stashes found for branch '${current_branch}' — aborting"
		return $RETURN_SUCCESS
	fi

	shell::logger::info "Found ${#stash_lines[@]} stash(es) for branch '${current_branch}'"

	# Step 3 — present single-select picker.
	local selected_output
	local rc
	selected_output=$(shell::ask::option::back "${stash_lines[@]}")
	rc=$? # CHANGED: back entry
	if [ "$rc" -eq "$RETURN_BACK" ]; then
		shell::logger::info "Back — nothing was removed"
		return $RETURN_BACK
	fi

	if [ -z "$selected_output" ]; then
		shell::logger::warn "No stash selected — aborting"
		return $RETURN_SUCCESS
	fi

	# Step 4 — extract stash reference: stash@{N}
	local stash_ref
	stash_ref=$(printf '%s' "$selected_output" | grep -oE 'stash@\{[0-9]+\}')

	if [ -z "$stash_ref" ]; then
		shell::logger::warn "Could not extract stash reference from selection — aborting"
		return $RETURN_SUCCESS
	fi

	shell::logger::info "Selected: ${stash_ref}"

	# Step 5 — confirm removal.
	if shell::ask::deny "Remove ${stash_ref}?"; then
		shell::logger::info "Stash removal aborted"
		return $RETURN_SUCCESS
	fi

	# Step 6 — execute removal.
	local cmd_drop="git stash drop \"${stash_ref}\""

	if [ "$dry_run" = "true" ]; then
		shell::logger::command_clip "$cmd_drop"
		return $RETURN_SUCCESS
	fi

	shell::logger::assert "$cmd_drop" \
		"${stash_ref} removed successfully" \
		"Failed to remove ${stash_ref}" || return $?

	return $RETURN_SUCCESS
}
