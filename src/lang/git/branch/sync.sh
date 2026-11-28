#!/usr/bin/env bash
# @file lang/git/branch/sync.sh
# @brief shell::git::branch::sync

# @description Syncs all remote branches to local: fetches and prunes all remotes, creates
#   local tracking branches for new remote branches, and fast-forwards local
#   branches that have no local-only commits ahead of origin.
#
#   1. git fetch --all --prune         — update all remote-tracking refs, remove stale ones
#   2. For each remote branch in origin (excluding HEAD):
#   - Not present locally  → git branch --track <branch> origin/<branch>
#   - Currently checked out → skip with info (use shell::git::branch::checkout)
#   - local_ahead == 0     → git branch -f <branch> origin/<branch>  (fast-forward)
#   - local_ahead  > 0     → warn and skip
# @option -n | --dry-run Optional. Print each command via shell::logger::command_clip instead of executing it.
# @option -h | --help Show this help message.
# @exitcode 0 Success.
# @exitcode 1 The operation failed.
# @example
#   shell::git::branch::sync
#   shell::git::branch::sync -n
#
shell::git::branch::sync() {
	if [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Sync all remote branches to local — fetch, prune, create, and fast-forward"
		shell::logger::usage "shell::git::branch::sync [-n] [-h]"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::option "-n, --dry-run" "Print the commands instead of executing them"
		shell::logger::example "shell::git::branch::sync"
		shell::logger::example "shell::git::branch::sync -n"
		return $RETURN_SUCCESS
	fi

	local dry_run="false"
	if [ "$1" = "-n" ] || [ "$1" = "--dry-run" ]; then
		dry_run="true"
		shift
	fi

	local current_branch
	current_branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)

	if [ -z "$current_branch" ]; then
		shell::logger::error "Not inside a Git repository"
		return $RETURN_FAILURE
	fi

	local cmd_fetch_prune="git fetch --all --prune"

	if [ "$dry_run" = "true" ]; then
		shell::logger::command_clip "$cmd_fetch_prune"
		shell::logger::command_clip "git branch --track <branch> origin/<branch>  # per new remote branch"
		shell::logger::command_clip "git branch -f <branch> origin/<branch>       # per clean local branch"
		return $RETURN_SUCCESS
	fi

	shell::logger::assert "$cmd_fetch_prune" \
		"All remotes fetched and stale tracking refs pruned" "Fetch all aborted" || return $?

	local remote_branch
	local branch
	local local_ahead
	local cmd_create
	local cmd_update

	while IFS= read -r remote_branch; do
		# Strip leading whitespace and "origin/" prefix.
		branch=$(echo "$remote_branch" | sed 's|^[[:space:]]*origin/||')

		if ! git rev-parse --verify --quiet "refs/heads/${branch}" >/dev/null 2>&1; then
			# Local branch does not exist — create a local tracking branch.
			cmd_create="git branch --track \"${branch}\" \"origin/${branch}\""
			shell::logger::assert "$cmd_create" \
				"Local tracking branch '${branch}' created" "Failed to create local branch '${branch}'"

		elif [ "$branch" = "$current_branch" ]; then
			# Currently checked out — divergence must be resolved by the user.
			shell::logger::info "Branch '${branch}' is currently checked out — skipping (use shell::git::branch::checkout to sync)"

		else
			# Local branch exists and is not checked out — fast-forward if clean.
			local_ahead=$(git rev-list "origin/${branch}..refs/heads/${branch}" --count 2>/dev/null || echo "0")
			if [ "${local_ahead}" -eq 0 ]; then
				cmd_update="git branch -f \"${branch}\" \"origin/${branch}\""
				shell::logger::assert "$cmd_update" \
					"Branch '${branch}' fast-forwarded to origin/${branch}" "Failed to fast-forward branch '${branch}'"
			else
				shell::logger::warn "Branch '${branch}' has ${local_ahead} local commit(s) ahead of origin — skipping"
			fi
		fi
	done < <(git branch -r | grep 'origin/' | grep -v 'HEAD')

	return $RETURN_SUCCESS
}
