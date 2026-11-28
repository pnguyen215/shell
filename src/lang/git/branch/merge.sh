#!/usr/bin/env bash
# @file lang/git/branch/merge.sh
# @brief shell::git::branch::merge

# @description Merges a source branch into a target branch with conflict detection and an
#   interactive push step after a successful merge.
#
#   Step 1 — Capture the currently checked-out branch so it can be restored.
#   Step 2 — Checkout <target_branch>.
#   Step 3 — Run: git merge --no-commit <source_branch>
#   (stages changes without auto-creating the merge commit).
#   Step 4 — If unmerged files are present, list them with conflict counts
#   and return $RETURN_FAILURE so the user can resolve manually.
#   Step 5 — Confirm and commit: git commit -m "Merged <source> into <target>"
#   Step 6 — Delegate push to shell::git::branch::push (interactive strategy).
#   Step 7 — Restore the original branch.
#   Step 8 — Send Telegram activity notification.
# @option -n | --dry-run Optional. Print each command via shell::logger::command_clip instead of executing it.
# @option -h | --help Show this help message.
# @arg $1 string source_branch: Branch whose changes will be merged in.
# @arg $2 string target_branch: Branch that will receive the changes.
# @exitcode 0 Success.
# @exitcode 1 The operation failed.
# @exitcode 2 Invalid or missing arguments.
# @example
#   shell::git::branch::merge "feature/my-feature" "develop"
#   shell::git::branch::merge -n "feature/my-feature" "main"
#
shell::git::branch::merge() {
	if [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Merge a source branch into a target branch with conflict detection and push"
		shell::logger::usage "shell::git::branch::merge [-n] [-h] <source_branch> <target_branch>"
		shell::logger::item "source_branch" "Branch whose changes will be merged in"
		shell::logger::item "target_branch" "Branch that will receive the changes"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::option "-n, --dry-run" "Print the commands instead of executing them"
		shell::logger::example "shell::git::branch::merge \"feature/my-feature\" \"develop\""
		shell::logger::example "shell::git::branch::merge -n \"feature/my-feature\" \"main\""
		return $RETURN_SUCCESS
	fi

	local dry_run="false"
	if [ "$1" = "-n" ] || [ "$1" = "--dry-run" ]; then
		dry_run="true"
		shift
	fi

	local source_branch="$1"
	local target_branch="$2"

	if [ -z "$source_branch" ]; then
		shell::logger::error "Source branch is required"
		return $RETURN_INVALID
	fi

	if [ -z "$target_branch" ]; then
		shell::logger::error "Target branch is required"
		return $RETURN_INVALID
	fi

	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return $RETURN_FAILURE
	fi

	# ---------------------------------------------------------------------------
	# Step 1 — Capture current branch to restore later.
	# ---------------------------------------------------------------------------
	local current_branch
	current_branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)

	# ---------------------------------------------------------------------------
	# Command variables — declared upfront for dry-run printing.
	# ---------------------------------------------------------------------------
	local cmd_checkout="git checkout \"${target_branch}\""
	local cmd_merge="git merge --no-commit --no-ff \"${source_branch}\""
	local commit_msg="Merged ${source_branch} into ${target_branch}"
	local cmd_commit="git commit -m \"${commit_msg}\""
	local cmd_restore="git checkout \"${current_branch}\""

	if [ "$dry_run" = "true" ]; then
		shell::logger::command_clip "$cmd_checkout"
		shell::logger::command_clip "$cmd_merge"
		shell::logger::command_clip "$cmd_commit"
		shell::logger::command_clip "git push --force-with-lease origin \"${target_branch}\""
		shell::logger::command_clip "$cmd_restore"
		return $RETURN_SUCCESS
	fi

	# ---------------------------------------------------------------------------
	# Step 2 — Checkout target branch.
	# ---------------------------------------------------------------------------
	shell::logger::assert "$cmd_checkout" \
		"Checked out '${target_branch}'" "Checkout of '${target_branch}' failed" || return $?

	# ---------------------------------------------------------------------------
	# Step 3 — Merge source into target (no auto-commit, force merge commit).
	# --no-ff ensures a merge commit is always created even when the merge is
	# a fast-forward, guaranteeing staged changes exist for the commit step.
	# ---------------------------------------------------------------------------
	shell::logger::info "Merging '${source_branch}' into '${target_branch}' (no-commit, no-ff) ..."
	if ! eval "$cmd_merge"; then
		# Merge command itself failed (e.g., invalid branch ref).
		shell::logger::error "Merge command failed — aborting"
		git merge --abort 2>/dev/null
		eval "$cmd_restore" 2>/dev/null
		return $RETURN_FAILURE
	fi

	# ---------------------------------------------------------------------------
	# Step 4 — Detect unmerged (conflict) files.
	# ---------------------------------------------------------------------------
	local -a unmerged_files
	while IFS= read -r f; do
		[ -n "$f" ] && unmerged_files+=("$f")
	done < <(git ls-files --unmerged 2>/dev/null | awk '{print $NF}' | sort -u)

	if [ "${#unmerged_files[@]}" -gt 0 ]; then
		shell::logger::error "Merge conflicts detected in ${#unmerged_files[@]} file(s):"
		local f conflict_count
		for f in "${unmerged_files[@]}"; do
			conflict_count=$(grep -c '<<<<<<< ' "$f" 2>/dev/null || echo 0)
			shell::logger::error "  • ${f}  (${conflict_count} conflict marker(s))"
		done
		shell::logger::info "Resolve the conflicts, then run:"
		shell::logger::info "  git add <file>..."
		shell::logger::info "  git commit -m \"${commit_msg}\""
		shell::logger::info "Or abort the merge with: git merge --abort"
		return $RETURN_FAILURE
	fi

	# ---------------------------------------------------------------------------
	# Step 5 — Confirm and commit.
	# ---------------------------------------------------------------------------
	shell::logger::info "No conflicts detected — ready to commit"
	shell::logger::info "Commit message: ${commit_msg}"

	if shell::ask::deny "Proceed with this merge commit?"; then
		shell::logger::info "Merge commit aborted — staged changes remain on '${target_branch}'"
		shell::logger::info "To discard: git merge --abort"
		return $RETURN_SUCCESS
	fi

	shell::logger::assert "$cmd_commit" \
		"Merge commit created on '${target_branch}'" "Commit failed" || return $?

	# ---------------------------------------------------------------------------
	# Step 6 — Push target branch via interactive push strategy picker.
	# ---------------------------------------------------------------------------
	shell::git::branch::push "${target_branch}"

	# ---------------------------------------------------------------------------
	# Step 7 — Restore original branch.
	# ---------------------------------------------------------------------------
	shell::logger::assert "$cmd_restore" \
		"Restored original branch '${current_branch}'" "Branch restore aborted" || return $?

	# ---------------------------------------------------------------------------
	# Step 8 — Send Telegram notification.
	# ---------------------------------------------------------------------------
	_shell::git::telegram::notify "Merge completed" Source "${source_branch}" Target "${target_branch}"

	return $RETURN_SUCCESS
}
