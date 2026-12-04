#!/usr/bin/env bash
# @file lang/git/stash/branch_all_stash_remove_fzf.sh
# @brief shell::git::branch::all::stash::remove::fzf

# @description Presents an fzf picker of the stashes of ALL branches, each line showing the
#   stash's branch and that branch's state (synced, ahead/behind, no-remote, remote-only,
#   deleted), then removes the selected stash after confirmation.
# @option -n | --dry-run Optional. Print the command via shell::logger::command_clip instead of executing it.
# @option -h | --help Show this help message.
# @exitcode 0 Success.
# @exitcode 1 The operation failed.
# @exitcode 11 The user picked the "← Back" entry (SHELL_FZF_BACK_LABEL); nothing was changed.
# @example
#   shell::git::branch::all::stash::remove::fzf
#   shell::git::branch::all::stash::remove::fzf -n
#
shell::git::branch::all::stash::remove::fzf() {
	if [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Select a stash of any branch (with branch state) via fzf and remove it"
		shell::logger::usage "shell::git::branch::all::stash::remove::fzf [-n] [-h]"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::option "-n, --dry-run" "Print the command instead of executing it"
		shell::logger::note "Pick '$SHELL_FZF_BACK_LABEL' in the list to leave without changes (returns ${RETURN_BACK})."
		shell::logger::example "shell::git::branch::all::stash::remove::fzf"
		shell::logger::example "shell::git::branch::all::stash::remove::fzf -n"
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

	local -a stash_lines
	while IFS= read -r line; do
		[ -n "$line" ] && stash_lines+=("$line")
	done < <(_shell::git::branch::all::stash::lines)

	if [ "${#stash_lines[@]}" -eq 0 ]; then
		shell::logger::warn "No stashes found — aborting"
		return $RETURN_SUCCESS
	fi

	shell::logger::info "Found ${#stash_lines[@]} stash(es) across all branches"

	local selected_output rc
	selected_output=$(shell::ask::option::back --prompt "Select a stash: " "${stash_lines[@]}")
	rc=$?

	if [ "$rc" -eq "$RETURN_BACK" ]; then
		shell::logger::info "Back — nothing was removed"
		return $RETURN_BACK
	fi

	if [ "$rc" -ne 0 ] || [ -z "$selected_output" ]; then
		shell::logger::warn "No stash selected — aborting"
		return $RETURN_SUCCESS
	fi

	local stash_ref
	stash_ref=$(printf '%s' "$selected_output" | grep -oE 'stash@\{[0-9]+\} : \[' | head -n 1 | grep -oE 'stash@\{[0-9]+\}')

	if [ -z "$stash_ref" ]; then
		shell::logger::warn "Could not extract stash reference from selection — aborting"
		return $RETURN_SUCCESS
	fi

	shell::logger::info "Selected: ${stash_ref}"

	if shell::ask::deny "Remove ${stash_ref}?"; then
		shell::logger::info "Stash removal aborted"
		return $RETURN_SUCCESS
	fi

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
