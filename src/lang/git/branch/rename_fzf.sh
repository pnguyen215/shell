#!/usr/bin/env bash
# @file lang/git/branch/rename_fzf.sh
# @brief shell::git::branch::rename::fzf

# @description Presents an fzf picker of all local branches, prompts for a new name via
#   stdin, then delegates to shell::git::branch::rename.
#
#   Step 1 — Collect all local branch names and present via shell::ask::option.
#   Step 2 — Prompt for the desired new branch name (loops until non-empty).
#   Step 3 — Confirm and delegate to shell::git::branch::rename.
# @option -n | --dry-run Optional. Print the commands instead of executing them.
# @option -h | --help Show this help message.
# @exitcode 0 Success.
# @exitcode 1 The operation failed.
# @exitcode 11 The user picked "← Back" in the list; nothing was changed.
# @example
#   shell::git::branch::rename::fzf
#   shell::git::branch::rename::fzf -n
#
shell::git::branch::rename::fzf() {
	if [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Select a local branch via fzf and rename it locally and on remote origin"
		shell::logger::usage "shell::git::branch::rename::fzf [-n] [-h]"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::option "-n, --dry-run" "Print the commands instead of executing them"
		shell::logger::example "shell::git::branch::rename::fzf"
		shell::logger::example "shell::git::branch::rename::fzf -n"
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

	# Step 1 — collect local branch names.
	local -a local_branches
	while IFS= read -r b; do
		local_branches+=("$b")
	done < <(git branch | sed 's|^[* ]*||')

	if [ "${#local_branches[@]}" -eq 0 ]; then
		shell::logger::warn "No local branches found — aborting"
		return $RETURN_SUCCESS
	fi

	local old_name
	local rc
	old_name=$(shell::ask::option::back "${local_branches[@]}")
	rc=$? # CHANGED: back entry
	if [ "$rc" -eq "$RETURN_BACK" ]; then
		shell::logger::info "Back — nothing was renamed"
		return $RETURN_BACK
	fi

	if [ -z "$old_name" ]; then
		shell::logger::warn "No branch selected — aborting"
		return $RETURN_SUCCESS
	fi

	# Step 2 — prompt for new name (loops until non-empty input).
	local new_name=""
	while [ -z "$new_name" ]; do
		shell::logger::info "Selected branch: ${old_name}"
		shell::logger::info "Enter new branch name:"
		read -r new_name
		if [ -z "$new_name" ]; then
			shell::logger::warn "New branch name cannot be empty — please try again"
		fi
	done

	# Step 3 — confirm and execute.
	shell::logger::info "Rename '${old_name}' → '${new_name}'"

	if shell::ask::deny "Proceed with rename?"; then
		shell::logger::info "Rename aborted"
		return $RETURN_SUCCESS
	fi

	if [ "$dry_run" = "true" ]; then
		shell::git::branch::rename -n "${old_name}" "${new_name}"
	else
		shell::git::branch::rename "${old_name}" "${new_name}"
	fi
}
