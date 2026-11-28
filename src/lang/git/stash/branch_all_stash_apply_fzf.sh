#!/usr/bin/env bash
# @file lang/git/stash/branch_all_stash_apply_fzf.sh
# @brief shell::git::branch::all::stash::apply::fzf

# @description Presents an fzf multi-select picker of the stashes of ALL branches, each line
#   showing the stash's branch and that branch's state (synced, ahead/behind, no-remote,
#   remote-only, deleted), then applies each selected stash. Continues on individual failures.
#   Stashes are applied, not dropped, so the stash list is left intact.
# @option -n | --dry-run Optional. Print the commands via shell::logger::command_clip instead of executing them.
# @option -h | --help Show this help message.
# @exitcode 0 Success.
# @exitcode 1 The operation failed.
# @exitcode 11 The user picked the "← Back" entry (SHELL_FZF_BACK_LABEL); nothing was applied.
# @example
#   shell::git::branch::all::stash::apply::fzf
#   shell::git::branch::all::stash::apply::fzf -n
#
shell::git::branch::all::stash::apply::fzf() {
	if [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Multi-select stashes of all branches (with branch state) and apply them to the current branch"
		shell::logger::usage "shell::git::branch::all::stash::apply::fzf [-n] [-h]"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::option "-n, --dry-run" "Print the commands instead of executing them"
		shell::logger::note "Pick '$SHELL_FZF_BACK_LABEL' in the list to leave without changes (returns ${RETURN_BACK})."
		shell::logger::example "shell::git::branch::all::stash::apply::fzf"
		shell::logger::example "shell::git::branch::all::stash::apply::fzf -n"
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

	local current_branch
	current_branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)

	local -a stash_lines
	while IFS= read -r line; do
		[ -n "$line" ] && stash_lines+=("$line")
	done < <(_shell::git::branch::all::stash::lines)

	if [ "${#stash_lines[@]}" -eq 0 ]; then
		shell::logger::warn "No stashes found — aborting"
		return $RETURN_SUCCESS
	fi

	shell::logger::info "Found ${#stash_lines[@]} stash(es) across all branches (current: '${current_branch}')"

	# Multi-select with a trailing "← Back" entry; marking it (or Enter on it) steps back.
	local selected_output rc
	selected_output=$(printf '%s\n' "${stash_lines[@]}" "$SHELL_FZF_BACK_LABEL" | shell::fzf::select --multi \
		--prompt="Select stashes to apply (Tab to select, Enter to confirm): ")
	rc=$?

	if [ "$rc" -ne 0 ] || [ -z "$selected_output" ]; then
		shell::logger::warn "No stashes selected — aborting"
		return $RETURN_SUCCESS
	fi

	if printf '%s\n' "$selected_output" | grep -qxF "$SHELL_FZF_BACK_LABEL"; then
		shell::logger::info "Back — nothing was applied"
		return $RETURN_BACK
	fi

	# Anchor on "stash@{N} : [" so a message mentioning another stash ref is ignored.
	local -a stash_refs
	while IFS= read -r ref; do
		[ -n "$ref" ] && stash_refs+=("$ref")
	done < <(printf '%s' "$selected_output" | grep -oE 'stash@\{[0-9]+\} : \[' | grep -oE 'stash@\{[0-9]+\}')

	if [ "${#stash_refs[@]}" -eq 0 ]; then
		shell::logger::warn "Could not extract stash references from selection — aborting"
		return $RETURN_SUCCESS
	fi

	shell::logger::info "Selected ${#stash_refs[@]} stash(es) to apply onto '${current_branch}'"

	local success_count=0 failure_count=0 ref cmd_apply
	for ref in "${stash_refs[@]}"; do
		cmd_apply="git stash apply \"${ref}\""

		if [ "$dry_run" = "true" ]; then
			shell::logger::command_clip "$cmd_apply"
			continue
		fi

		if shell::logger::assert "$cmd_apply" \
			"Applied ${ref} successfully" \
			"Failed to apply ${ref} — continuing with remaining stashes"; then
			success_count=$((success_count + 1))
		else
			failure_count=$((failure_count + 1))
		fi
	done

	if [ "$dry_run" = "false" ]; then
		shell::logger::info "Apply complete: ${success_count} succeeded, ${failure_count} failed"
		if [ "${failure_count}" -gt 0 ]; then
			shell::logger::warn "Resolve conflicts for failed applies, then run 'git stash drop <ref>' manually"
		fi
	fi

	return $RETURN_SUCCESS
}
