#!/usr/bin/env bash
# @file lang/git/commit/checkout.sh
# @brief shell::git::commit::checkout

# @description Checks out a specific commit hash (detached HEAD). Optionally creates a new
#   branch from that commit. Supports dry-run mode.
#
#   Step 1 — Verify the commit hash exists in the repository.
#   Step 2 — If -b is provided, run: git checkout -b <branch_name> <commit_hash>
#   Otherwise, run: git checkout <commit_hash>
#   Step 3 — Log the result via shell::logger::assert.
#
#   Safety notes:
#   • When -b is omitted, HEAD enters detached state. Run 'git checkout <branch>'
#   or 'git switch -' to return to a branch.
#   • When -b is provided, the new branch is created at the commit and checked
#   out immediately (no detached HEAD).
# @option -n | --dry-run Optional. Print the command via shell::logger::command_clip instead of executing it.
# @option -h | --help Show this help message.
# @option -b | --branch Optional. Create and checkout a new branch from the commit instead of detached HEAD.
# @arg $1 string commit_hash: Required. Full or short commit hash to checkout.
# @exitcode 0 Success.
# @exitcode 1 The operation failed.
# @exitcode 11 The user picked the "← Back" entry (SHELL_FZF_BACK_LABEL); nothing was changed.
# @exitcode 2 Invalid or missing arguments.
# @example
#   shell::git::commit::checkout "abc1234"
#   shell::git::commit::checkout -b "hotfix-legacy" "abc1234"
#   shell::git::commit::checkout -n "abc1234"
#
shell::git::commit::checkout() {
	if [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Checkout a specific commit hash (detached HEAD or new branch)"
		shell::logger::usage "shell::git::commit::checkout [-n] [-h] [-b <branch_name>] <commit_hash>"
		shell::logger::item "commit_hash" "Full or short commit hash to checkout"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::option "-n, --dry-run" "Print the command instead of executing it"
		shell::logger::option "-b, --branch <name>" "Create and checkout a new branch from the commit"
		shell::logger::example "shell::git::commit::checkout \"abc1234\""
		shell::logger::example "shell::git::commit::checkout -b \"hotfix-legacy\" \"abc1234\""
		shell::logger::example "shell::git::commit::checkout -n \"abc1234\""
		return $RETURN_SUCCESS
	fi

	local dry_run="false"
	if [ "$1" = "-n" ] || [ "$1" = "--dry-run" ]; then
		dry_run="true"
		shift
	fi

	local branch_name=""
	if [ "$1" = "-b" ] || [ "$1" = "--branch" ]; then
		branch_name="$2"
		shift 2
	fi

	local commit_hash="$1"

	if [ -z "$commit_hash" ]; then
		shell::logger::error "Commit hash is required"
		return $RETURN_INVALID
	fi

	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return $RETURN_FAILURE
	fi

	# Verify the commit hash exists.
	if ! git rev-parse --verify --quiet "${commit_hash}" >/dev/null 2>&1; then
		shell::logger::error "Commit '${commit_hash}' does not exist in this repository"
		return $RETURN_FAILURE
	fi

	# Resolve the full hash for logging.
	local full_hash
	full_hash=$(git rev-parse "${commit_hash}" 2>/dev/null)

	# Build the checkout command.
	local cmd_checkout
	if [ -n "$branch_name" ]; then
		cmd_checkout="git checkout -b \"${branch_name}\" \"${commit_hash}\""
	else
		cmd_checkout="git checkout \"${commit_hash}\""
	fi

	if [ "$dry_run" = "true" ]; then
		shell::logger::command_clip "$cmd_checkout"
		return $RETURN_SUCCESS
	fi

	# Execute checkout.
	if [ -n "$branch_name" ]; then
		shell::logger::assert "$cmd_checkout" \
			"Created and checked out branch '${branch_name}' from commit ${full_hash:0:8}" \
			"Checkout aborted" || return $?
	else
		shell::logger::assert "$cmd_checkout" \
			"Checked out commit ${full_hash:0:8} (detached HEAD)" \
			"Checkout aborted" || return $?
	fi

	return $RETURN_SUCCESS
}
