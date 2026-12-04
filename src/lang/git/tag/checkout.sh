#!/usr/bin/env bash
# @file lang/git/tag/checkout.sh
# @brief shell::git::tag::checkout

# @description Checks out a specific Git tag into a detached HEAD state. Optionally creates
#   a new branch from the tag. Supports dry-run mode.
#
#   Step 1 — Verify the tag exists locally or on origin.
#   Step 2 — If -b is provided, run: git checkout -b <branch_name> <tag>
#   Otherwise, run: git checkout <tag>
#   Step 3 — Log the result via shell::logger::assert.
#
#   Safety notes:
#   • When -b is omitted, HEAD enters detached state at the tag commit.
#   Run 'git checkout <branch>' or 'git switch -' to return to a branch.
#   • When -b is provided, the new branch is created at the tag commit and
#   checked out immediately (no detached HEAD).
#   • Tags are immutable references; checking out a tag directly is read-only.
# @option -n | --dry-run Optional. Print the command via shell::logger::command_clip instead of executing it.
# @option -h | --help Show this help message.
# @option -b | --branch Optional. Create and checkout a new branch from the tag instead of detached HEAD.
# @arg $1 string tag: Required. The tag name/version to checkout (e.g. v1.2.3).
# @exitcode 0 Success.
# @exitcode 1 The operation failed.
# @exitcode 11 The user picked the "← Back" entry (SHELL_FZF_BACK_LABEL); nothing was changed.
# @exitcode 2 Invalid or missing arguments.
# @example
#   shell::git::tag::checkout "v1.0.0"
#   shell::git::tag::checkout -b "release-1.0" "v1.0.0"
#   shell::git::tag::checkout -n "v1.0.0"
#
shell::git::tag::checkout() {
	if [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Checkout a specific Git tag (detached HEAD or new branch)"
		shell::logger::usage "shell::git::tag::checkout [-n] [-h] [-b <branch_name>] <tag>"
		shell::logger::item "tag" "Tag name/version to checkout (e.g. v1.2.3)"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::option "-n, --dry-run" "Print the command instead of executing it"
		shell::logger::option "-b, --branch <name>" "Create and checkout a new branch from the tag"
		shell::logger::example "shell::git::tag::checkout \"v1.0.0\""
		shell::logger::example "shell::git::tag::checkout -b \"release-1.0\" \"v1.0.0\""
		shell::logger::example "shell::git::tag::checkout -n \"v1.0.0\""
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

	local tag="$1"

	if [ -z "$tag" ]; then
		shell::logger::error "Tag name is required"
		return $RETURN_INVALID
	fi

	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return $RETURN_FAILURE
	fi

	# Step 1 — verify the tag exists locally or on origin.
	local tag_exists="false"
	if git rev-parse --verify --quiet "refs/tags/${tag}" >/dev/null 2>&1; then
		tag_exists="true"
	elif git ls-remote --tags origin "refs/tags/${tag}" >/dev/null 2>&1; then
		tag_exists="true"
	fi

	if [ "$tag_exists" = "false" ]; then
		shell::logger::error "Tag '${tag}' does not exist locally or on origin"
		return $RETURN_FAILURE
	fi

	# Resolve the commit hash for logging.
	local commit_hash
	commit_hash=$(git rev-list -n 1 "${tag}" 2>/dev/null)

	# Build the checkout command.
	local cmd_checkout
	if [ -n "$branch_name" ]; then
		cmd_checkout="git checkout -b \"${branch_name}\" \"${tag}\""
	else
		cmd_checkout="git checkout \"${tag}\""
	fi

	if [ "$dry_run" = "true" ]; then
		shell::logger::command_clip "$cmd_checkout"
		return $RETURN_SUCCESS
	fi

	# Execute checkout.
	if [ -n "$branch_name" ]; then
		shell::logger::assert "$cmd_checkout" "Created and checked out branch '${branch_name}' from tag ${tag} (${commit_hash:0:8})" "Tag checkout aborted" || return $?
	else
		shell::logger::assert "$cmd_checkout" "Checked out tag ${tag} (${commit_hash:0:8}) — detached HEAD" "Tag checkout aborted" || return $?
	fi

	return $RETURN_SUCCESS
}
