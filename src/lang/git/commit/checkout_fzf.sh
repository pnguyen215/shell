#!/usr/bin/env bash
# @file lang/git/commit/checkout_fzf.sh
# @brief shell::git::commit::checkout::fzf

# @description Presents a multi-select picker of all commits across all refs via fzf,
#   then checks out the first selected commit via shell::git::commit::checkout.
#   Optionally creates a new branch from the selected commit.
#
#   Step 1 — Verify the git repository.
#   Step 2 — Build a coloured commit list via git log --all covering all local
#   branches, remote-tracking branches, and tags.
#   Step 3 — Present a multi-select picker (TAB to mark multiple entries).
#   Step 4 — Extract the first 40-char hex hash from the selection.
#   Step 5 — Forward to shell::git::commit::checkout with the extracted hash.
#   If -b was provided, the branch name is forwarded as well.
# @option -n | --dry-run Optional. After selection, print the checkout command via shell::logger::command_clip instead of executing it.
# @option -h | --help Show this help message.
# @option -b | --branch Optional. Create and checkout a new branch from the selected commit instead of detached HEAD.
# @exitcode 0 Success.
# @exitcode 1 The operation failed.
# @exitcode 11 The user picked the "← Back" entry (SHELL_FZF_BACK_LABEL); nothing was changed.
# @example
#   shell::git::commit::checkout::fzf
#   shell::git::commit::checkout::fzf -b "legacy-fix"
#   shell::git::commit::checkout::fzf -n
#
shell::git::commit::checkout::fzf() {
	if [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Select a commit via fzf and check it out"
		shell::logger::usage "shell::git::commit::checkout::fzf [-n] [-h] [-b <branch_name>]"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::option "-n, --dry-run" "Print the checkout command instead of executing it"
		shell::logger::option "-b, --branch <name>" "Create and checkout a new branch from the selected commit"
		shell::logger::example "shell::git::commit::checkout::fzf"
		shell::logger::example "shell::git::commit::checkout::fzf -b \"legacy-fix\""
		shell::logger::example "shell::git::commit::checkout::fzf -n"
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

	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return $RETURN_FAILURE
	fi

	# ---------------------------------------------------------------------------
	# Log format — coloured: full hash, short hash, relative time, author, refs, subject.
	# Matches the format used by all other shell::git::commit::* functions.
	# ---------------------------------------------------------------------------
	local log_format="%C(bold blue)%H (%h)%C(reset) - %C(bold green)(%ar)%C(reset) %C(white)%an%C(reset)%C(bold yellow)%d%C(reset) %C(dim white)- %s%C(reset)"

	# Build per-line array — one element per commit — for shell::ask::options.
	local -a commit_lines
	while IFS= read -r line; do
		commit_lines+=("$line")
	done < <(git log --format=format:"${log_format}" --all --color=always 2>/dev/null)

	if [ "${#commit_lines[@]}" -eq 0 ]; then
		shell::logger::warn "No commits found in repository — aborting"
		return $RETURN_SUCCESS
	fi

	# Present multi-select picker via codebase helper (TAB to select multiple).
	local selected_output
	local rc
	selected_output=$(shell::ask::options::back "${commit_lines[@]}")
	rc=$? # CHANGED: back entry
	if [ "$rc" -eq "$RETURN_BACK" ]; then
		shell::logger::info "Back — nothing was checked out"
		return $RETURN_BACK
	fi

	if [ -z "$selected_output" ]; then
		shell::logger::warn "No commit selected — aborting"
		return $RETURN_SUCCESS
	fi

	# Extract the first 40-char hex hash from the (ANSI-coded, space-joined) output.
	# grep -oE is robust against ANSI escape sequences and works on GNU + BSD grep.
	local commit_hash
	commit_hash=$(printf '%s' "$selected_output" | grep -oE '[0-9a-f]{40}' | head -1)

	if [ -z "$commit_hash" ]; then
		shell::logger::warn "Could not extract commit hash from selection — aborting"
		return $RETURN_SUCCESS
	fi

	# Retrieve subject for logging.
	local commit_subject
	commit_subject=$(git log -1 --format='%s' "$commit_hash" 2>/dev/null)

	shell::logger::info "Selected commit: ${commit_hash:0:8}  ${commit_subject}"

	# Forward to shell::git::commit::checkout with the extracted hash.
	if [ "$dry_run" = "true" ]; then
		if [ -n "$branch_name" ]; then
			shell::git::commit::checkout -n -b "$branch_name" "$commit_hash"
		else
			shell::git::commit::checkout -n "$commit_hash"
		fi
	else
		if [ -n "$branch_name" ]; then
			shell::git::commit::checkout -b "$branch_name" "$commit_hash"
		else
			shell::git::commit::checkout "$commit_hash"
		fi
	fi

	return $RETURN_SUCCESS
}
