#!/usr/bin/env bash
# @file lang/git/branch/checkout.sh
# @brief shell::git::branch::checkout

# @description Fetches a specific remote branch, checks it out, and syncs local state to the
#   remote tip. Detects uncommitted changes and unpushed local commits, then shows
#   an fzf strategy picker only when the local state requires a decision.
#
#   Step 1 — Targeted fetch (creates/updates refs/remotes/origin/<branch>; never touches
#   the local branch, so it cannot be rejected as non-fast-forward when local and remote diverged):
#   git fetch origin +refs/heads/<branch>:refs/remotes/origin/<branch>
#   Step 2 — Switch to the target branch (skipped when already on it):
#   git checkout <branch>                           (local branch exists)
#   git checkout -b <branch> --track origin/<branch> (local branch missing)
#   Step 3 — Sync all remotes and tags:
#   git fetch --all --tags
#   Step 4 — Detect local state and act:
#   clean (no uncommitted, no local commits) → auto git reset --hard origin/<branch>
#   local commits only                       → fzf: rebase (recommended) | reset --hard
#   uncommitted changes only                 → fzf: stash+reset+pop (recommended) | reset --hard
#   both uncommitted + local commits         → fzf: stash+rebase+pop (recommended) | reset --hard
# @option -n | --dry-run Optional. Print each command via shell::logger::command_clip instead of executing it.
# @option -h | --help Show this help message.
# @arg $1 string branch: Name of the remote branch to fetch and check out.
# @exitcode 0 Success.
# @exitcode 1 The operation failed.
# @exitcode 2 Invalid or missing arguments.
# @example
#   shell::git::branch::checkout "feature/my-branch"
#   shell::git::branch::checkout -n "feature/my-branch"
#
shell::git::branch::checkout() {
	if [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
		shell::logger::reset_options
		shell::logger::info "Fetch a remote branch, check it out, then sync to remote tip"
		shell::logger::usage "shell::git::branch::checkout [-n] [-h] <branch>"
		shell::logger::item "branch" "Name of the remote branch to fetch and check out"
		shell::logger::option "-h, --help" "Show this help message"
		shell::logger::option "-n, --dry-run" "Print the commands instead of executing them"
		shell::logger::example "shell::git::branch::checkout \"feature/my-branch\""
		shell::logger::example "shell::git::branch::checkout -n \"feature/my-branch\""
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

	# ---------------------------------------------------------------------------
	# Command variables — all git commands declared upfront for easy review.
	# ---------------------------------------------------------------------------
	local remote_ref="origin/${branch}"

	local cmd_checkout="git checkout \"${branch}\""
	local cmd_checkout_new="git checkout -b \"${branch}\" --track \"${remote_ref}\""
	# Explicit refspec — forces refs/remotes/origin/<branch> to update even when
	# the remote has no default fetch refspec configured. Without this, a plain
	# 'git fetch origin <branch>' only writes FETCH_HEAD, leaving origin/<branch>
	# stale or missing, which breaks 'git reset --hard origin/<branch>'.
	local cmd_fetch_targeted="git fetch origin \"+refs/heads/${branch}:refs/remotes/origin/${branch}\""
	local cmd_fetch_all="git fetch --all --tags"
	local cmd_reset="git reset --hard \"${remote_ref}\""
	local cmd_rebase="git rebase \"${remote_ref}\""
	local cmd_stash="git stash"
	local cmd_stash_pop="git stash pop"

	if [ "$dry_run" = "true" ]; then
		shell::logger::command_clip "$cmd_fetch_targeted"
		shell::logger::command_clip "$cmd_checkout"
		shell::logger::command_clip "$cmd_fetch_all"
		shell::logger::command_clip "$cmd_reset"
		shell::logger::command_clip "$cmd_stash && $cmd_reset && $cmd_stash_pop"
		shell::logger::command_clip "$cmd_rebase"
		shell::logger::command_clip "$cmd_stash && $cmd_rebase && $cmd_stash_pop"
		return $RETURN_SUCCESS
	fi

	# Step 1 — targeted fetch: guarantees refs/remotes/origin/<branch> is created/updated.
	# Only the remote-tracking ref is written, so this works whether or not the local branch
	# exists, is checked out, or has diverged from the remote (a 'fetch origin <b>:<b>' would be
	# rejected as non-fast-forward in that last case). Divergence is resolved in Step 4.
	shell::logger::assert "$cmd_fetch_targeted" \
		"Remote tracking ref for '${branch}' updated" "Targeted fetch aborted" || return $?

	# Verify the tracking ref now exists; bail out with a clear message if not.
	# Without this guard, 'git rev-list origin/<b>..HEAD --count 2>/dev/null || echo 0'
	# would silently return 0, falsely classifying the branch as clean and
	# triggering an immediate 'git reset --hard origin/<b>' that fails with
	# 'fatal: ambiguous argument'.
	if ! git rev-parse --verify --quiet "refs/remotes/${remote_ref}" >/dev/null; then
		shell::logger::error "Remote tracking ref 'refs/remotes/${remote_ref}' is missing after fetch — cannot continue"
		return $RETURN_FAILURE
	fi

	# Step 2 — switch to the target branch (nothing to do when already on it).
	local current_branch
	current_branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)
	if [ "$current_branch" = "$branch" ]; then
		shell::logger::info "Already on branch '${branch}' — skipping checkout"
	elif git show-ref --verify --quiet "refs/heads/${branch}"; then
		shell::logger::assert "$cmd_checkout" \
			"Checked out branch '${branch}'" "Branch checkout aborted" || return $?
	else
		shell::logger::assert "$cmd_checkout_new" \
			"Created and checked out '${branch}' tracking ${remote_ref}" "Branch checkout aborted" || return $?
	fi

	# Step 3 — sync all remotes and tags.
	shell::logger::assert "$cmd_fetch_all" \
		"All remotes and tags fetched" "Fetch all aborted" || return $?

	# Step 4 — detect local state and choose sync strategy.
	local has_uncommitted="false"
	if [ -n "$(git status --porcelain 2>/dev/null)" ]; then
		has_uncommitted="true"
	fi

	local local_ahead=0
	local remote_ahead=0
	local_ahead=$(git rev-list "${remote_ref}..HEAD" --count 2>/dev/null || echo "0")
	remote_ahead=$(git rev-list "HEAD..${remote_ref}" --count 2>/dev/null || echo "0")

	shell::logger::info "Local state — uncommitted: ${has_uncommitted}, local commits ahead: ${local_ahead}, remote commits ahead: ${remote_ahead}"

	# Case 1: clean — auto-reset, no prompt needed.
	if [ "$has_uncommitted" = "false" ] && [ "${local_ahead}" -eq 0 ]; then
		shell::logger::info "Local branch is clean — auto-resetting to '${remote_ref}'"
		shell::logger::assert "$cmd_reset" \
			"Branch reset to ${remote_ref}" "Hard reset aborted" || return $?
		return $RETURN_SUCCESS
	fi

	# ---------------------------------------------------------------------------
	# fzf option labels — no colons inside labels (used as delimiter by select_key).
	# ---------------------------------------------------------------------------
	local opt_rebase="git rebase ${remote_ref}  (preserve ${local_ahead} local commit(s), replay onto remote) (recommended):rebase"
	local opt_reset="git reset --hard ${remote_ref}  (discard local commits and changes, match remote exactly):reset"
	local opt_stash_reset="stash + reset + stash pop  (save uncommitted changes, sync to remote, then restore) (recommended):stash_reset"
	local opt_stash_rebase="stash + rebase + stash pop  (save changes, replay ${local_ahead} local commit(s) onto remote, restore) (recommended):stash_rebase"

	# Cases -4: local changes detected — prompt via fzf.
	local strategy

	if [ "$has_uncommitted" = "false" ] && [ "${local_ahead}" -gt 0 ]; then
		# Case 2: local commits only, working tree clean.
		strategy=$(shell::ask::option::value \
			"$opt_rebase" \
			"$opt_reset")

	elif [ "$has_uncommitted" = "true" ] && [ "${local_ahead}" -eq 0 ]; then
		# Case 3: uncommitted changes only, no local commits.
		strategy=$(shell::ask::option::value \
			"$opt_stash_reset" \
			"$opt_reset")

	else
		# Case 4: both uncommitted changes and local commits.
		strategy=$(shell::ask::option::value \
			"$opt_stash_rebase" \
			"$opt_reset")
	fi

	case "$strategy" in
	rebase)
		shell::logger::assert "$cmd_rebase" \
			"Branch rebased onto ${remote_ref}" "Rebase aborted" || return $?
		;;
	reset)
		shell::logger::assert "$cmd_reset" \
			"Branch reset to ${remote_ref}" "Hard reset aborted" || return $?
		;;
	stash_reset)
		shell::logger::assert "$cmd_stash" \
			"Uncommitted changes stashed" "Stash failed" || return $?
		shell::logger::assert "$cmd_reset" \
			"Branch reset to ${remote_ref}" "Hard reset aborted" || return $?
		shell::logger::assert "$cmd_stash_pop" \
			"Stashed changes restored" "Stash pop failed — run 'git stash pop' manually"
		;;
	stash_rebase)
		shell::logger::assert "$cmd_stash" \
			"Uncommitted changes stashed" "Stash failed" || return $?
		shell::logger::assert "$cmd_rebase" \
			"Branch rebased onto ${remote_ref}" "Rebase aborted" || return $?
		shell::logger::assert "$cmd_stash_pop" \
			"Stashed changes restored" "Stash pop failed — run 'git stash pop' manually"
		;;
	esac

	return $RETURN_SUCCESS
}
