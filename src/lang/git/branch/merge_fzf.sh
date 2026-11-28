#!/usr/bin/env bash
# @file lang/git/branch/merge_fzf.sh
# @brief shell::git::branch::merge::fzf

# @description Interactively selects source and target branches via fzf, then delegates to
#   shell::git::branch::merge to perform the merge.
#
#   Step 1 — Collect all local branch names.
#   Step 2 — Present source branch picker via shell::ask::option (fzf).
#   Step 3 — Present target branch picker via shell::ask::option (fzf),
#   excluding the source branch from the list.
#   Step 4 — Confirm the merge plan with the user.
#   Step 5 — Delegate to shell::git::branch::merge [-n] <source> <target>.
# @option -n | --dry-run Optional. Forward dry-run flag to shell::git::branch::merge.
# @option -h | --help Show this help message.
# @exitcode 0 Success.
# @exitcode 1 The operation failed.
# @exitcode 11 The user picked "← Back" in the list; nothing was changed.
# @example
#   shell::git::branch::merge::fzf
#   shell::git::branch::merge::fzf -n
#
shell::git::branch::merge::fzf() {
	if [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Interactively select source and target branches for a merge via fzf"
		shell::logger::usage "shell::git::branch::merge::fzf [-n] [-h]"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::option "-n, --dry-run" "Print the commands instead of executing them"
		shell::logger::example "shell::git::branch::merge::fzf"
		shell::logger::example "shell::git::branch::merge::fzf -n"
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

	# ---------------------------------------------------------------------------
	# Step 1 — Collect all local branch names.
	# ---------------------------------------------------------------------------
	local -a all_branches
	while IFS= read -r b; do
		[ -n "$b" ] && all_branches+=("$b")
	done < <(git branch 2>/dev/null | sed 's|^[* ]*||')

	if [ "${#all_branches[@]}" -lt 2 ]; then
		shell::logger::error "At least 2 local branches are required for a merge"
		return $RETURN_FAILURE
	fi

	# ---------------------------------------------------------------------------
	# Step 2 — Pick source branch.
	# ---------------------------------------------------------------------------
	shell::logger::info "Select SOURCE branch (the branch to merge FROM):"
	local source_branch
	local rc
	source_branch=$(shell::ask::option::back "${all_branches[@]}")
	rc=$? # CHANGED: back entry
	if [ "$rc" -eq "$RETURN_BACK" ]; then
		shell::logger::info "Back — nothing was merged"
		return $RETURN_BACK
	fi

	if [ -z "$source_branch" ]; then
		shell::logger::warn "No source branch selected — aborting"
		return $RETURN_SUCCESS
	fi

	# ---------------------------------------------------------------------------
	# Step 3 — Pick target branch (source excluded).
	# ---------------------------------------------------------------------------
	local -a target_candidates
	local b
	for b in "${all_branches[@]}"; do
		[ "$b" != "$source_branch" ] && target_candidates+=("$b")
	done

	shell::logger::info "Select TARGET branch (the branch to merge INTO):"
	local target_branch
	local rc
	target_branch=$(shell::ask::option::back "${target_candidates[@]}")
	rc=$? # CHANGED: back entry
	if [ "$rc" -eq "$RETURN_BACK" ]; then
		shell::logger::info "Back — nothing was merged"
		return $RETURN_BACK
	fi

	if [ -z "$target_branch" ]; then
		shell::logger::warn "No target branch selected — aborting"
		return $RETURN_SUCCESS
	fi

	# ---------------------------------------------------------------------------
	# Step 4 — Confirm.
	# ---------------------------------------------------------------------------
	shell::logger::info "Merge plan:"
	shell::logger::info "  Source : ${source_branch}"
	shell::logger::info "  Target : ${target_branch}"

	if shell::ask::deny "Proceed with merging '${source_branch}' into '${target_branch}'?"; then
		shell::logger::info "Merge aborted"
		return $RETURN_SUCCESS
	fi

	# ---------------------------------------------------------------------------
	# Step 5 — Delegate to shell::git::branch::merge.
	# ---------------------------------------------------------------------------
	if [ "$dry_run" = "true" ]; then
		shell::git::branch::merge -n "${source_branch}" "${target_branch}"
	else
		shell::git::branch::merge "${source_branch}" "${target_branch}"
	fi
}
