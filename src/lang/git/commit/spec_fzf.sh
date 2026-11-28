#!/usr/bin/env bash
# @file lang/git/commit/spec_fzf.sh
# @brief shell::git::commit::spec::fzf

# @description Interactively selects a branch via fzf, then displays its commit history.
#
#   Collects all local and remote branches from the current repository,
#   deduplicates them, and presents them in an fzf picker. The selected branch
#   is forwarded to shell::git::commit::spec to display its commit graph.
# @option -n | --dry-run Optional. After branch selection, print the git log command via shell::logger::command_clip instead of executing it.
# @option -h | --help Show this help message.
# @exitcode 0 Success.
# @exitcode 1 The operation failed.
# @exitcode 11 The user picked the "← Back" entry (SHELL_FZF_BACK_LABEL); nothing was changed.
# @example
#   shell::git::commit::spec::fzf
#   shell::git::commit::spec::fzf -n
#
shell::git::commit::spec::fzf() {
	if [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Select a branch via fzf and display its commit history"
		shell::logger::usage "shell::git::commit::spec::fzf [-n] [-h]"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::option "-n, --dry-run" "Print the git log command instead of executing it"
		shell::logger::example "shell::git::commit::spec::fzf"
		shell::logger::example "shell::git::commit::spec::fzf -n"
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

	# Collect all local and remote branch names, strip prefixes, deduplicate.
	local -a branch_list
	while IFS= read -r _b; do
		branch_list+=("$_b")
	done < <(
		{
			git branch | sed 's|^[* ]*||'
			git branch -r | grep 'origin/' | grep -v 'HEAD' | sed 's|^[[:space:]]*origin/||'
		} | sort -u
	)

	if [ "${#branch_list[@]}" -eq 0 ]; then
		shell::logger::warn "No branches found — aborting"
		return $RETURN_FAILURE
	fi

	local selected_branch
	local rc
	selected_branch=$(shell::ask::option::back "${branch_list[@]}")
	rc=$? # CHANGED: back entry
	if [ "$rc" -eq "$RETURN_BACK" ]; then
		shell::logger::info "Back — nothing was shown"
		return $RETURN_BACK
	fi

	if [ -z "$selected_branch" ]; then
		shell::logger::warn "No branch selected — aborting"
		return $RETURN_FAILURE
	fi

	if [ "$dry_run" = "true" ]; then
		shell::git::commit::spec -n "$selected_branch"
	else
		shell::git::commit::spec "$selected_branch"
	fi
}
