#!/usr/bin/env bash
# @file lang/git/branch/push.sh
# @brief shell::git::branch::push

# @description Presents an interactive fzf picker of git push strategies for a given branch,
#   confirms with the user, then executes the selected command.
#
#   Builds a set of labelled push strategies (label:command pairs), presents
#   them via shell::fzf::select (fzf), prompts for confirmation, then
#   runs the selected git command via shell::logger::assert.
#   While navigating the list, the git command of the focused item is shown
#   dimmed in a preview pane on the right of the item label.
#   The last entry is "← Back" (SHELL_FZF_BACK_LABEL): picking it leaves the list
#   without pushing and returns RETURN_BACK, so a caller can step back one screen
#   (ESC still aborts with exit code 0).
#   Available strategies:
#   - Set upstream tracking        git push -u origin <branch>
#   - Push all branches            git push --all origin
#   - Push all tags                git push --tags origin
#   - Force-push (unsafe)          git push --force origin <branch>
#   - Force-push with lease (safe) git push --force-with-lease origin <branch>
#   - Delete branch from remote    git push --delete origin <branch>
#   - Mirror local repo            git push --mirror origin
#   - Simulate push (dry-run)      git push --dry-run origin <branch>
#   - Push with CI skip            git push -o ci.skip origin <branch>
#   - Prune deleted remote refs    git push --prune origin
#   - Push with GPG signing        git push --signed origin <branch>
#   - Simple push                  git push
# @option -n | --dry-run Optional. After selection and confirmation, print the selected command via shell::logger::command_clip instead of executing it.
# @option -h | --help Show this help message.
# @arg $1 string branch: Branch name to substitute into push commands.
# @exitcode 0 Success, or the picker was cancelled (ESC) / the push was declined.
# @exitcode 1 The operation failed.
# @exitcode 2 Invalid or missing arguments.
# @exitcode 11 "Back" was picked in the options list.
# @see shell::ask::option::back
# @example
#   shell::git::branch::push "main"
#   shell::git::branch::push -n "feature/my-branch"
#
shell::git::branch::push() {
	if [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Interactively select and execute a git push command for a branch"
		shell::logger::usage "shell::git::branch::push [-n] [-h] <branch>"
		shell::logger::item "branch" "Branch name to use in push commands"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::option "-n, --dry-run" "Print the selected command instead of executing it"
		shell::logger::note "Pick '$SHELL_FZF_BACK_LABEL' in the list to leave without pushing (returns ${RETURN_BACK})."
		shell::logger::example "shell::git::branch::push \"main\""
		shell::logger::example "shell::git::branch::push -n \"feature/my-branch\""
		return $RETURN_SUCCESS
	fi

	local dry_run="false"
	if [ "$1" = "-n" ] || [ "$1" = "--dry-run" ]; then
		dry_run="true"
		shift
	fi

	local branch="$1"

	if [ -z "$branch" ]; then
		shell::logger::error "Branch name is required"
		return $RETURN_INVALID
	fi

	if ! git rev-parse --git-dir >/dev/null 2>&1; then
		shell::logger::error "Not inside a Git repository"
		return $RETURN_FAILURE
	fi

	# ---------------------------------------------------------------------------
	# Push command options — Label:command pairs for shell::ask::option::value.
	# Labels are human-readable (no colons); keys are the git commands to run.
	# ---------------------------------------------------------------------------
	local -a push_options=(
		"Push and set upstream tracking:git push -u origin \"${branch}\""
		"Push all branches to remote:git push --all origin"
		"Push all tags to remote:git push --tags origin"
		"Force-push the branch (unsafe):git push --force origin \"${branch}\""
		"Force-push with lease (safe):git push --force-with-lease origin \"${branch}\""
		"Delete branch from remote:git push --delete origin \"${branch}\""
		"Mirror local repo to remote:git push --mirror origin"
		"Simulate push without changes:git push --dry-run origin \"${branch}\""
		"Push with CI skip option:git push -o ci.skip origin \"${branch}\""
		"Prune deleted remote branches:git push --prune origin"
		"Push with GPG signing:git push --signed origin \"${branch}\""
		"Simple push to remote:git push"
	)

	# ---------------------------------------------------------------------------
	# Picker — fzf shows only the label; the git command of the focused item is
	# rendered dimmed (ANSI faint) in a preview pane on the right.
	#   Row format fed to fzf : <label><TAB><command>
	#   --with-nth=1          : display the label column only
	#   --preview             : {2} is the (shell-quoted) command column
	# ---------------------------------------------------------------------------
	local entry
	local rows=""
	for entry in "${push_options[@]}"; do
		rows+="${entry%%:*}"$'\t'"${entry#*:}"$'\n'
	done
	# Back entry — always last so Enter never lands on it by accident. Its
	# preview text is a hint, not a git command.
	rows+="${SHELL_FZF_BACK_LABEL}"$'\t'"Go back without pushing"$'\n'

	local picked
	picked=$(printf '%s' "$rows" | shell::fzf::select \
		--prompt="Select push option: " \
		--delimiter=$'\t' \
		--with-nth=1 \
		--preview="printf '\033[2m%s\033[0m\n' {2}" \
		--preview-window="right:60%:wrap")

	# Back is not a cancel: report it with RETURN_BACK so callers can step back.
	if [ "${picked%%$'\t'*}" = "$SHELL_FZF_BACK_LABEL" ]; then
		shell::logger::info "Back — nothing was pushed"
		return $RETURN_BACK
	fi

	# Keep only the command column (everything after the first TAB).
	local selected_cmd=""
	if [ -n "$picked" ]; then
		selected_cmd="${picked#*$'\t'}"
	fi

	if [ -z "$selected_cmd" ]; then
		shell::logger::warn "No push command selected — aborting"
		return $RETURN_SUCCESS
	fi

	shell::logger::info "Selected command: ${selected_cmd}"

	if shell::ask::deny "Execute this push command?"; then
		shell::logger::info "Push aborted"
		return $RETURN_SUCCESS
	fi

	if [ "$dry_run" = "true" ]; then
		shell::logger::command_clip "$selected_cmd"
		return $RETURN_SUCCESS
	fi

	shell::logger::assert "$selected_cmd" \
		"Push executed successfully" "Push failed" || return $?

	return $RETURN_SUCCESS
}
